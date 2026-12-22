import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/repositories/sqflite_granpal_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// Thursday 10 Dec 2026, 13:00.
final _now = DateTime(2026, 12, 10, 13);

/// The app and the fall service each open the same database file. Like on
/// Android, the desktop engine runs all connections on one worker, so a
/// connection that waits inside SQLite blocks the other one.
void main() {
  sqfliteFfiInit();
  late Directory folder;
  late String path;
  late Database other;
  late SqfliteGranPalDatabase database;

  SqfliteGranPalDatabase connect({
    Duration busyLimit = const Duration(seconds: 10),
  }) => SqfliteGranPalDatabase(
    path: path,
    factory: databaseFactoryFfi,
    singleInstance: false,
    busyLimit: busyLimit,
  );

  /// Keeps the file locked from the other connection until [release], and
  /// saves one medication name in two steps meanwhile.
  Future<void> holdLock(Future<void> release) async {
    final started = Completer<void>();
    final saved = other.transaction((transaction) async {
      Future<void> rename(String name) =>
          transaction.update('medications', {'name': name}, where: 'rowid = 1');
      await rename('Half saved');
      started.complete();
      await release;
      await rename('Saved by the service');
    }, exclusive: true);
    unawaited(saved);
    await started.future;
  }

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('granpal_shared_');
    path = '${folder.path}/granpal.db';
    database = connect();
    await database.initialize(referenceTime: _now);
    other = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
  });
  tearDown(() async {
    await other.close();
    await database.close();
    await folder.delete(recursive: true);
  });

  test('writes and reads wait while the other connection is saving', () async {
    final settings = await database.getSettings();
    final person = (await database.getPeople()).first;
    await holdLock(Future<void>.delayed(const Duration(milliseconds: 400)));

    // All three start while the file is locked.
    final write = database.saveSettings(
      settings.copyWith(voicePromptsEnabled: false),
    );
    final upsert = database.upsertPerson(
      person.copyWith(name: 'Grandpa Nikos'),
    );
    final medications = await database.getMedications();
    await Future.wait([write, upsert]);

    // Both sides ended with their own data, and nothing half saved was read.
    expect(
      medications.map((medication) => medication.name),
      allOf(contains('Saved by the service'), isNot(contains('Half saved'))),
    );
    expect((await database.getSettings()).voicePromptsEnabled, isFalse);
    expect((await database.getPeople()).first.name, 'Grandpa Nikos');
  });

  test('opening waits while the other connection is saving', () async {
    await holdLock(Future<void>.delayed(const Duration(milliseconds: 400)));

    final second = connect();
    addTearDown(second.close);
    await second.initialize(referenceTime: _now.add(const Duration(days: 1)));

    expect(
      (await second.getMedications()).map((medication) => medication.name),
      contains('Saved by the service'),
    );
  });

  test(
    'a lock that never ends gives an error, and trying again works',
    () async {
      final release = Completer<void>();
      await holdLock(release.future);
      final second = connect(busyLimit: const Duration(milliseconds: 200));
      addTearDown(second.close);

      await expectLater(
        second.initialize(referenceTime: _now),
        throwsA(isA<DatabaseException>()),
      );

      release.complete();
      await second.initialize(referenceTime: _now);
      expect(await second.getMedications(), isNotEmpty);
    },
  );

  test(
    'a write that is still waiting ends when its connection closes',
    () async {
      final release = Completer<void>();
      final settings = await database.getSettings();
      await holdLock(release.future);
      final write = expectLater(
        database.saveSettings(settings),
        throwsA(isA<DatabaseException>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await database.close();
      await write;
      release.complete();
    },
  );
}
