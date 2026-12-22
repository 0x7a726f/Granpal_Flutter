import 'package:sqflite/sqflite.dart';

import '../models/medication_day.dart';
import '../models/models.dart';
import '../seed/granpal_seed_data.dart';
import 'granpal_database.dart';

/// The single on-device database shared by both roles on Android.
class SqfliteGranPalDatabase implements GranPalDatabase {
  SqfliteGranPalDatabase({
    this.path = 'granpal.db',
    this.factory,
    this.singleInstance = true,
    this.busyLimit = const Duration(seconds: 10),
  });

  /// File name, or `inMemoryDatabasePath` in tests.
  final String path;

  /// SQLite engine; `null` uses the Android one. Tests pass the desktop one
  /// from `sqflite_common_ffi`.
  final DatabaseFactory? factory;

  /// Set to `false` in background isolates so each isolate keeps its own
  /// native SQLite connection and transaction lock instead of rolling back
  /// in-flight transactions on the main UI isolate.
  final bool singleInstance;

  /// How long a read or write waits for the other isolate before it fails.
  final Duration busyLimit;

  static const _busyPause = Duration(milliseconds: 50);

  Database? _openedDb;
  Database get _db => _openedDb!;

  /// Runs [action], again and again while the other isolate (the app or the
  /// fall service) is saving. We wait here in Dart and never inside SQLite:
  /// on Android all connections share one thread, so a statement waiting there
  /// would stop the other isolate from ever finishing its save.
  ///
  /// Repeating is safe: a transaction that could not start or commit has
  /// changed nothing.
  Future<T> _whenFree<T>(Future<T> Function() action) async {
    final waited = Stopwatch()..start();
    while (true) {
      try {
        return await action();
      } on DatabaseException catch (error) {
        if (!_isBusy(error) || waited.elapsed >= busyLimit) rethrow;
      }
      await Future<void>.delayed(_busyPause);
    }
  }

  static bool _isBusy(DatabaseException error) {
    // The last byte is the main SQLite code: 5 is busy, 6 is locked.
    final code = error.getResultCode();
    if (code != null) return code & 0xff == 5 || code & 0xff == 6;
    // Android may report a failed open without a code. "Change locale" is the
    // step of its open that writes to the file.
    final message = error.toString();
    return message.contains('locked') ||
        message.contains('Failed to change locale');
  }

  /// Version 1: Stages 0–8. Version 2: medications.added_day (Weekly day).
  /// Version 3: medications.suggestion_decision_day (F14 answer day).
  static const int schemaVersion = 3;

  /// Brings an installed database up to [schemaVersion] without losing data.
  /// A Weekly medication saved before version 2 repeats from the upgrade day.
  static Future<void> upgradeSchema(
    DatabaseExecutor db,
    int oldVersion,
    DateTime now,
  ) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE medications ADD COLUMN added_day INTEGER');
      await db.update('medications', {'added_day': medicationDayKey(now)});
    }
    if (oldVersion < 3) {
      // An answer given before version 3 counts as given today, so its note
      // and the late doses behind it stop counting from tomorrow.
      await db.execute(
        'ALTER TABLE medications ADD COLUMN suggestion_decision_day INTEGER',
      );
      await db.update(
        'medications',
        {'suggestion_decision_day': medicationDayKey(now)},
        where: 'suggestion_decision != ?',
        whereArgs: [ReminderSuggestionDecision.none.storageKey],
      );
    }
  }

  @override
  Future<void> initialize({DateTime? referenceTime}) async {
    final now = referenceTime ?? DateTime.now();
    if (_openedDb == null || !_openedDb!.isOpen) {
      final options = OpenDatabaseOptions(
        version: schemaVersion,
        singleInstance: singleInstance,
        onConfigure: (db) async {
          // Fail at once when the file is busy; [_whenFree] does the waiting.
          await db.execute('PRAGMA busy_timeout = 0');
        },
        onCreate: (db, _) async {
          for (final statement in _schema) {
            await db.execute(statement);
          }
          await _seed(db, now);
        },
        onUpgrade: (db, oldVersion, _) => upgradeSchema(db, oldVersion, now),
      );
      // A failed open closes its connection, so each try starts clean.
      _openedDb = await _whenFree(
        () => (factory ?? databaseFactory).openDatabase(path, options: options),
      );
    }

    await _transaction((transaction) async {
      final settings = await transaction.query(
        'app_settings',
        columns: ['medication_day'],
        where: 'id = 1',
      );
      final today = medicationDayKey(now);
      final lastDay = settings.single['medication_day']! as int;
      if (today <= lastDay) return;

      final medications = await transaction.query('medications');
      final batch = transaction.batch();
      for (final row in medications) {
        final previous = Medication.fromMap(row);
        for (final missed in missedDoseConfirmationsForRange(
          previous,
          lastDay,
          today,
        )) {
          batch.insert(
            'dose_confirmations',
            _confirmationRow(missed),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        final medication = rollMedicationToDay(previous, now);
        batch.update(
          'medications',
          medication.toMap(),
          where: 'id = ?',
          whereArgs: [medication.id],
        );
      }
      batch.update('app_settings', {'medication_day': today}, where: 'id = 1');
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<void> resetToSeedData({DateTime? referenceTime}) async {
    final now = referenceTime ?? DateTime.now();
    await _transaction((transaction) async {
      for (final table in const [
        'dose_confirmations',
        'alerts',
        'medications',
        'caregivers',
        'people',
        'app_settings',
      ]) {
        await transaction.delete(table);
      }
      await _seed(transaction, now);
    });
  }

  Future<void> _seed(DatabaseExecutor db, DateTime now) async {
    final demo = GranPalSeedData.build(referenceTime: now);
    final batch = db.batch();
    for (final person in demo.people) {
      batch.insert('people', person.toMap());
    }
    for (final caregiver in demo.caregivers) {
      batch.insert('caregivers', caregiver.toMap());
    }
    for (final medication in demo.medications) {
      batch.insert('medications', medication.toMap());
    }
    for (final confirmation in demo.doseConfirmations) {
      batch.insert('dose_confirmations', _confirmationRow(confirmation));
    }
    for (final alert in demo.alerts) {
      batch.insert('alerts', _alertRow(alert));
    }
    batch.insert('app_settings', {
      'id': 1,
      'medication_day': medicationDayKey(now),
      ...demo.settings.toMap(),
    });
    await batch.commit(noResult: true);
  }

  Future<T> _transaction<T>(Future<T> Function(Transaction) action) =>
      _whenFree(() => _db.transaction(action));

  Future<List<T>> _read<T>(
    String table,
    T Function(Map<String, Object?>) fromMap, {
    String? elderId,
    String orderBy = 'rowid',
  }) async {
    final rows = await _whenFree(
      () => _db.query(
        table,
        where: elderId == null ? null : 'elder_id = ?',
        whereArgs: elderId == null ? null : [elderId],
        orderBy: orderBy,
      ),
    );
    return List.unmodifiable(rows.map(fromMap));
  }

  Future<void> _upsert(
    DatabaseExecutor db,
    String table,
    Map<String, Object?> row,
  ) async {
    final updated = await db.update(
      table,
      row,
      where: 'id = ?',
      whereArgs: [row['id']],
    );
    if (updated == 0) await db.insert(table, row);
  }

  Future<void> _write(String table, Map<String, Object?> row) =>
      _transaction((transaction) => _upsert(transaction, table, row));

  @override
  Future<List<Person>> getPeople() => _read('people', Person.fromMap);

  @override
  Future<void> upsertPerson(Person person) =>
      _write('people', {..._emptyLocation, ...person.toMap()});

  @override
  Future<List<Caregiver>> getCaregivers({String? elderId}) =>
      _read('caregivers', Caregiver.fromMap, elderId: elderId);

  @override
  Future<void> upsertCaregiver(Caregiver caregiver) =>
      _write('caregivers', caregiver.toMap());

  @override
  Future<List<Medication>> getMedications({String? elderId}) => _read(
    'medications',
    Medication.fromMap,
    elderId: elderId,
    orderBy: 'scheduled_hour, scheduled_minute, rowid',
  );

  @override
  Future<void> upsertMedication(Medication medication) =>
      _write('medications', medication.toMap());

  @override
  Future<void> deleteMedication(String id) async {
    await _whenFree(
      () => _db.delete('medications', where: 'id = ?', whereArgs: [id]),
    );
  }

  @override
  Future<List<DoseConfirmation>> getDoseConfirmations({String? elderId}) =>
      _read(
        'dose_confirmations',
        DoseConfirmation.fromMap,
        elderId: elderId,
        orderBy: 'recorded_at_epoch DESC, rowid',
      );

  @override
  Future<void> insertDoseConfirmation(
    DoseConfirmation confirmation, {
    Medication? updatedMedication,
  }) => _transaction((transaction) async {
    final rowId = await transaction.insert(
      'dose_confirmations',
      _confirmationRow(confirmation),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    if (rowId > 0 && updatedMedication != null) {
      await _upsert(transaction, 'medications', updatedMedication.toMap());
    }
  });

  @override
  Future<List<AlertEvent>> getAlerts({String? elderId}) => _read(
    'alerts',
    AlertEvent.fromMap,
    elderId: elderId,
    orderBy: 'timestamp_epoch DESC, rowid',
  );

  @override
  Future<void> upsertAlert(AlertEvent alert) =>
      _write('alerts', _alertRow(alert));

  @override
  Future<AppSettings> getSettings() async {
    final rows = await _whenFree(
      () => _db.query('app_settings', where: 'id = 1'),
    );
    return AppSettings.fromMap(rows.single);
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    await _whenFree(
      () => _db.update('app_settings', settings.toMap(), where: 'id = 1'),
    );
  }

  // Keep the model's wall-clock fields and sort histories by absolute time.
  Map<String, Object?> _confirmationRow(DoseConfirmation confirmation) => {
    ...confirmation.toMap(),
    'recorded_at_epoch': confirmation.recordedAt.microsecondsSinceEpoch,
  };

  Map<String, Object?> _alertRow(AlertEvent alert) => {
    ..._emptyLocation,
    ...alert.toMap(),
    'timestamp_epoch': alert.timestamp.microsecondsSinceEpoch,
  };

  static const _emptyLocation = <String, Object?>{
    'location_label': null,
    'latitude': null,
    'longitude': null,
    'location_updated_at': null,
  };

  static const _schema = [
    '''
    CREATE TABLE people (
      id TEXT PRIMARY KEY NOT NULL,
      name TEXT NOT NULL,
      relationship TEXT NOT NULL,
      phone_number TEXT,
      is_available INTEGER NOT NULL,
      availability_note TEXT,
      is_location_sharing_enabled INTEGER NOT NULL,
      invitation_link TEXT,
      location_label TEXT,
      latitude REAL,
      longitude REAL,
      location_updated_at TEXT
    )
    ''',
    '''
    CREATE TABLE caregivers (
      id TEXT PRIMARY KEY NOT NULL,
      elder_id TEXT NOT NULL,
      name TEXT NOT NULL,
      relationship TEXT NOT NULL,
      role_label TEXT NOT NULL,
      phone_number TEXT,
      is_current_user INTEGER NOT NULL,
      is_pending_invitation INTEGER NOT NULL,
      invitation_link TEXT
    )
    ''',
    '''
    CREATE TABLE medications (
      id TEXT PRIMARY KEY NOT NULL,
      elder_id TEXT NOT NULL,
      name TEXT NOT NULL,
      dosage TEXT NOT NULL,
      scheduled_hour INTEGER NOT NULL,
      scheduled_minute INTEGER NOT NULL,
      frequency TEXT NOT NULL,
      today_status TEXT NOT NULL,
      today_confirmed_at TEXT,
      next_day_scheduled_hour INTEGER,
      next_day_scheduled_minute INTEGER,
      next_day_schedule_effective_day INTEGER,
      suggestion_decision TEXT NOT NULL,
      suggestion_decision_day INTEGER,
      snoozed_until TEXT,
      added_day INTEGER
    )
    ''',
    '''
    CREATE TABLE dose_confirmations (
      id TEXT PRIMARY KEY NOT NULL,
      medication_id TEXT NOT NULL,
      elder_id TEXT NOT NULL,
      scheduled_hour INTEGER NOT NULL,
      scheduled_minute INTEGER NOT NULL,
      recorded_at TEXT NOT NULL,
      recorded_at_epoch INTEGER NOT NULL,
      was_missed INTEGER NOT NULL
    )
    ''',
    '''
    CREATE TABLE alerts (
      id TEXT PRIMARY KEY NOT NULL,
      elder_id TEXT NOT NULL,
      type TEXT NOT NULL,
      tone TEXT NOT NULL,
      title TEXT NOT NULL,
      subtitle TEXT NOT NULL,
      detail_text TEXT,
      timestamp TEXT NOT NULL,
      timestamp_epoch INTEGER NOT NULL,
      is_active INTEGER NOT NULL,
      deliveries_json TEXT NOT NULL,
      location_label TEXT,
      latitude REAL,
      longitude REAL,
      location_updated_at TEXT
    )
    ''',
    '''
    CREATE TABLE app_settings (
      id INTEGER PRIMARY KEY CHECK (id = 1),
      medication_day INTEGER NOT NULL,
      selected_role TEXT,
      selected_elder_id TEXT NOT NULL,
      voice_prompts_enabled INTEGER NOT NULL,
      vibration_enabled INTEGER NOT NULL,
      missed_medication_alerts_enabled INTEGER NOT NULL,
      reminder_suggestions_enabled INTEGER NOT NULL
    )
    ''',
  ];

  /// Closes this database connection (used by background isolates on teardown).
  /// Anything still waiting in [_whenFree] then fails with an exception.
  Future<void> close() async {
    if (_openedDb case final db? when db.isOpen) await db.close();
  }
}
