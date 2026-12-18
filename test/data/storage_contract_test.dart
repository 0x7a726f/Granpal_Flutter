import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/data/models/medication_day.dart';
import 'package:granpal/data/repositories/sqflite_granpal_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The same storage checks run on the in-memory copy (tests, web preview)
/// and on the real SQLite code used on Android, through the desktop SQLite
/// engine from `sqflite_common_ffi`.
abstract class _Storage {
  GranPalDatabase open();

  /// Simulates closing and reopening the app.
  Future<GranPalDatabase> reopen();
  Future<void> dispose();
}

class _InMemoryStorage implements _Storage {
  final _database = InMemoryGranPalDatabase();

  @override
  GranPalDatabase open() => _database;

  @override
  Future<GranPalDatabase> reopen() async => _database;

  @override
  Future<void> dispose() async {}
}

class _SqliteStorage implements _Storage {
  _SqliteStorage(this.path);

  final String path;

  @override
  GranPalDatabase open() =>
      SqfliteGranPalDatabase(path: path, factory: databaseFactoryFfi);

  @override
  Future<GranPalDatabase> reopen() async {
    await (await databaseFactoryFfi.openDatabase(path)).close();
    return open();
  }

  @override
  Future<void> dispose() => databaseFactoryFfi.deleteDatabase(path);
}

// Thursday 10 Dec 2026, 13:00.
final _thursday = DateTime(2026, 12, 10, 13);

Future<GranPalRepository> _repo(GranPalDatabase database, DateTime now) async {
  final repository = GranPalRepository(database, clock: () => now);
  await repository.initialize();
  return repository;
}

void main() {
  sqfliteFfiInit();
  late Directory folder;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('granpal_storage_');
  });
  tearDown(() => folder.delete(recursive: true));

  final makers = <_Storage Function()>[
    _InMemoryStorage.new,
    () => _SqliteStorage('${folder.path}/granpal.db'),
  ];

  for (final (index, make) in makers.indexed) {
    final label = index == 0 ? 'in-memory' : 'real SQLite';
    group('Storage on $label', () {
      late _Storage storage;
      setUp(() => storage = make());
      tearDown(() => storage.dispose());

      test('a saved medication is still there after reopening', () async {
        var repository = await _repo(storage.open(), _thursday);
        final saved = await repository.addMedication(
          name: 'Calcium',
          dosage: '2 tablets',
          scheduledHour: 19,
          scheduledMinute: 45,
          frequency: MedicationFrequency.weekly,
        );

        repository = await _repo(await storage.reopen(), _thursday);
        final reloaded = repository.activeMedications.singleWhere(
          (medication) => medication.id == saved.id,
        );
        expect(reloaded, saved);
        expect(reloaded.addedDay, 20261210);
        expect(reloaded.dosageAndFrequency, '2 tablets · Weekly on Thursday');
      });

      test('medications sort by time and alerts newest first', () async {
        final repository = await _repo(storage.open(), _thursday);
        await repository.addMedication(
          name: 'Calcium',
          dosage: '1 tablet',
          scheduledHour: 11,
          scheduledMinute: 30,
        );
        expect(repository.activeMedications.map((m) => m.formattedTime), [
          '08:00',
          '11:30',
          '14:00',
          '20:00',
        ]);
        final times = repository.activeElderAlerts.map((a) => a.timestamp);
        expect(times.toList(), [...times]..sort((a, b) => b.compareTo(a)));
      });

      test('reset brings back the demo data and S0', () async {
        final repository = await _repo(storage.open(), _thursday);
        await repository.selectRole(AppRole.caregiver);
        await repository.addMedication(
          name: 'Calcium',
          dosage: '1 tablet',
          scheduledHour: 11,
          scheduledMinute: 30,
        );
        await repository.resetDemoData();
        expect(repository.activeMedications.map((m) => m.name), [
          'Morning medication',
          'Vitamin D',
          'Evening medication',
        ]);
        expect(repository.settings.selectedRole, isNull);
        expect(repository.activeMedications.map((m) => m.addedDay).toSet(), {
          GranPalDemoConstants.seedMedicationAddedDay,
        });
      });

      test('a new day clears today’s confirmations and records unconfirmed doses as missed', () async {
        final database = storage.open();
        var repository = await _repo(database, DateTime(2026, 12, 10, 14, 5));
        final vitaminD = repository.activeMedications[1];
        await repository.confirmDose(vitaminD.id);
        final history = repository.doseConfirmations.length;

        repository = await _repo(database, DateTime(2026, 12, 11, 8, 30));
        final nextDay = repository.activeMedications[1];
        expect(nextDay.todayStatus, MedicationStatus.upcoming);
        expect(nextDay.todayConfirmedAt, isNull);
        // Evening medication was never confirmed on 10 Dec, so midnight
        // rollover saves it in history as missed.
        expect(repository.doseConfirmations.length, history + 1);
        final missedEvening = repository.doseConfirmations.singleWhere(
          (dose) => dose.id == 'conf_med_evening_20261210',
        );
        expect(missedEvening.wasMissed, isTrue);
        expect(missedEvening.recordedAt, DateTime(2026, 12, 10, 20));
      });

      test('an Upcoming dose reads as Pending at dose time and Missed after 60 minutes', () async {
        final database = storage.open();
        var repository = await _repo(database, DateTime(2026, 12, 10, 13));
        expect(
          repository.activeMedications[1].todayStatus,
          MedicationStatus.upcoming,
        );
        // Same day, within the 60-minute window: Pending.
        repository = await _repo(database, DateTime(2026, 12, 10, 14, 30));
        expect(
          repository.activeMedications[1].todayStatus,
          MedicationStatus.pending,
        );
        expect(repository.nextMedication?.name, 'Vitamin D');
        // Same day, 60+ minutes past due with no confirmation: Missed.
        repository = await _repo(database, DateTime(2026, 12, 10, 19, 45));
        expect(
          repository.activeMedications[1].todayStatus,
          MedicationStatus.missed,
        );
        expect(repository.nextMedication?.name, 'Vitamin D');
      });

      test('a Weekly medication shows and reminds only on its weekday', () async {
        final database = storage.open();
        var repository = await _repo(database, _thursday);
        final weekly = await repository.addMedication(
          name: 'Calcium',
          dosage: '1 tablet',
          scheduledHour: 9,
          scheduledMinute: 0,
          frequency: MedicationFrequency.weekly,
        );
        // Added at 13:00, after its 09:00 time: due today.
        expect(
          repository.unconfirmedMedications.map((m) => m.id),
          contains(weekly.id),
        );

        // Friday: not in today's schedule, so no card and no reminder, and
        // Thursday's unconfirmed dose was saved in history as missed.
        repository = await _repo(database, DateTime(2026, 12, 11, 10));
        expect(
          repository.activeMedications.map((m) => m.id),
          isNot(contains(weekly.id)),
        );
        expect(repository.nextElderReminder?.id, isNot(weekly.id));
        expect(
          repository.doseConfirmations.any(
            (dose) => dose.id == 'conf_${weekly.id}_20261210' && dose.wasMissed,
          ),
          isTrue,
        );

        // Saturday: Friday wasn't a Weekly day, so no missed entry for Friday.
        repository = await _repo(database, DateTime(2026, 12, 12, 10));
        expect(
          repository.doseConfirmations.any(
            (dose) => dose.id == 'conf_${weekly.id}_20261211',
          ),
          isFalse,
        );

        // Next Thursday: back, pending within 60 minutes of 09:00.
        repository = await _repo(database, DateTime(2026, 12, 17, 9, 30));
        final back = repository.activeMedications.singleWhere(
          (m) => m.id == weekly.id,
        );
        expect(back.todayStatus, MedicationStatus.pending);
      });

      test('a multi-day gap backfills missed doses for daily, weekly, and accepted F14 schedules', () async {
        final database = storage.open();
        // Thursday 10 Dec 2026, 14:05: Morning is confirmed, Vitamin D is
        // pending (with F14 suggestion to 14:30), Evening is upcoming.
        var repository = await _repo(database, DateTime(2026, 12, 10, 14, 5));
        final weekly = await repository.addMedication(
          name: 'Calcium',
          dosage: '1 tablet',
          scheduledHour: 9,
          scheduledMinute: 0,
          frequency: MedicationFrequency.weekly,
        );
        await repository.acceptReminderSuggestion(
          repository.reminderSuggestions.single,
        );

        // Skip 4 days: reopen on Monday 14 Dec 2026 at 08:30.
        repository = await _repo(
          await storage.reopen(),
          DateTime(2026, 12, 14, 8, 30),
        );

        DoseConfirmation? byId(String id) => repository.doseConfirmations
            .where((dose) => dose.id == id)
            .firstOrNull;

        // Daily unconfirmed on 10 Dec (Evening): missed on 10, 11, 12, 13 Dec.
        for (final day in [10, 11, 12, 13]) {
          final dose = byId('conf_med_evening_202612$day');
          expect(dose, isNotNull, reason: 'Evening missed on Dec $day');
          expect(dose!.wasMissed, isTrue);
          expect((dose.scheduledHour, dose.scheduledMinute), (20, 0));
          expect(dose.recordedAt, DateTime(2026, 12, day, 20, 0));
        }

        // Daily confirmed on 10 Dec (Morning): no missed entry on 10 Dec,
        // missed on 11, 12, 13 Dec only.
        expect(byId('conf_med_morning_20261210'), isNull);
        expect(byId('conf_morning_d0')?.wasMissed, isFalse);
        for (final day in [11, 12, 13]) {
          final dose = byId('conf_med_morning_202612$day');
          expect(dose, isNotNull, reason: 'Morning missed on Dec $day');
          expect(dose!.wasMissed, isTrue);
          expect((dose.scheduledHour, dose.scheduledMinute), (8, 0));
        }

        // Accepted F14 schedule (Vitamin D -> 14:30 from 11 Dec):
        // 10 Dec stays 14:00; 11, 12, 13 Dec record missed at 14:30.
        final dec10VitD = byId('conf_med_vitamin_d_20261210');
        expect(dec10VitD?.wasMissed, isTrue);
        expect((dec10VitD?.scheduledHour, dec10VitD?.scheduledMinute), (14, 0));
        expect(dec10VitD?.recordedAt, DateTime(2026, 12, 10, 14, 0));
        for (final day in [11, 12, 13]) {
          final dose = byId('conf_med_vitamin_d_202612$day');
          expect(dose, isNotNull, reason: 'Vitamin D missed on Dec $day');
          expect(dose!.wasMissed, isTrue);
          expect((dose.scheduledHour, dose.scheduledMinute), (14, 30));
          expect(dose.recordedAt, DateTime(2026, 12, day, 14, 30));
        }

        // Weekly (added Thursday 10 Dec): missed on Thursday 10 Dec only, not Fri–Sun.
        expect(byId('conf_${weekly.id}_20261210')?.wasMissed, isTrue);
        for (final day in [11, 12, 13]) {
          expect(byId('conf_${weekly.id}_202612$day'), isNull);
        }

        // Jump 6 more days to Sunday 20 Dec: Weekly misses only Thursday 17 Dec.
        repository = await _repo(
          await storage.reopen(),
          DateTime(2026, 12, 20, 8, 30),
        );
        expect(byId('conf_${weekly.id}_20261217')?.wasMissed, isTrue);
        for (final day in [14, 15, 16, 18, 19]) {
          expect(byId('conf_${weekly.id}_202612$day'), isNull);
        }
      });
    });
  }

  test('missedDoseConfirmationsForRange caps huge clock jumps to 90 days', () {
    const med = Medication(
      id: 'med_test',
      elderId: 'grandpa',
      name: 'Vitamin D',
      dosage: '1 tablet',
      scheduledHour: 14,
      scheduledMinute: 0,
      todayStatus: MedicationStatus.confirmed,
      addedDay: 20261201,
    );
    expect(missedDoseConfirmationsForRange(med, 20261210, 20261210), isEmpty);
    expect(missedDoseConfirmationsForRange(med, 20261210, 20261209), isEmpty);

    // 200-day jump: capped to the 90 days immediately before todayKey.
    final startKey = 20261210;
    final endKey = medicationDayKey(DateTime(2026, 12, 10), daysAhead: 200);
    final entries = missedDoseConfirmationsForRange(med, startKey, endKey);
    expect(entries, hasLength(maxMissedDoseBackfillDays));
    expect(
      entries.first.id,
      'conf_med_test_${medicationDayKey(DateTime(2026, 12, 10), daysAhead: 110)}',
    );
    expect(
      entries.last.id,
      'conf_med_test_${medicationDayKey(DateTime(2026, 12, 10), daysAhead: 199)}',
    );
  });

  test('upgrading a version 1 database keeps its data', () async {
    final path = '${folder.path}/old.db';
    final storage = _SqliteStorage(path);
    addTearDown(storage.dispose);
    final repository = await _repo(storage.open(), _thursday);
    await repository.addMedication(
      name: 'Calcium',
      dosage: '1 tablet',
      scheduledHour: 9,
      scheduledMinute: 0,
      frequency: MedicationFrequency.weekly,
    );

    // Turn the file back into the Stage 0–8 layout (version 1).
    final raw = await databaseFactoryFfi.openDatabase(path);
    await raw.execute('ALTER TABLE medications DROP COLUMN added_day');
    await raw.execute(
      'ALTER TABLE medications DROP COLUMN suggestion_decision_day',
    );
    await raw.setVersion(1);
    await raw.close();

    final upgradeDay = DateTime(2026, 12, 12, 10);
    final upgraded = SqfliteGranPalDatabase(
      path: path,
      factory: databaseFactoryFfi,
    );
    await upgraded.initialize(referenceTime: upgradeDay);
    final medications = await upgraded.getMedications();
    expect(medications.map((m) => m.name), contains('Calcium'));
    expect(medications, hasLength(4));
    expect(medications.map((m) => m.addedDay).toSet(), {
      medicationDayKey(upgradeDay),
    });
    final check = await databaseFactoryFfi.openDatabase(path);
    expect(await check.getVersion(), SqfliteGranPalDatabase.schemaVersion);
  });

  test('upgrading a version 2 database dates earlier F14 answers', () async {
    final path = '${folder.path}/v2.db';
    final storage = _SqliteStorage(path);
    addTearDown(storage.dispose);
    final repository = await _repo(storage.open(), _thursday);
    await repository.dismissReminderSuggestion('med_vitamin_d');

    // Turn the file back into the 9 Dec layout (version 2).
    final raw = await databaseFactoryFfi.openDatabase(path);
    await raw.execute(
      'ALTER TABLE medications DROP COLUMN suggestion_decision_day',
    );
    await raw.setVersion(2);
    await raw.close();

    final upgradeDay = DateTime(2026, 12, 12, 10);
    final upgraded = SqfliteGranPalDatabase(
      path: path,
      factory: databaseFactoryFfi,
    );
    await upgraded.initialize(referenceTime: upgradeDay);
    final medications = await upgraded.getMedications();
    final vitaminD = medications.singleWhere((m) => m.id == 'med_vitamin_d');
    expect(vitaminD.suggestionDecisionDay, medicationDayKey(upgradeDay));
    expect(
      medications
          .where((m) => m.id != 'med_vitamin_d')
          .map((m) => m.suggestionDecisionDay)
          .toSet(),
      {null},
    );
  });
}
