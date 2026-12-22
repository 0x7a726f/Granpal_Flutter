import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';

void main() {
  // Fixed Wednesday reference date so TODAY / YESTERDAY / MONDAY are explicit.
  final fixedNow = DateTime(2026, 12, 9, 14, 5);

  Future<GranPalRepository> createRepo() async {
    final db = InMemoryGranPalDatabase();
    final repo = GranPalRepository(db, clock: () => fixedNow);
    await repo.initialize();
    return repo;
  }

  group('GranPalSeedData parity with Phase 2 Figma prototype', () {
    test('seeds all people, caregivers, medications, alerts, and settings', () async {
      final repo = await createRepo();

      // Older adults (C1a)
      expect(repo.people.length, 3);
      expect(repo.activeElder.id, 'grandpa');
      expect(repo.activeElder.name, 'Grandpa');
      expect(repo.activeElder.isAvailable, isTrue);
      expect(
        repo.activeElder.lastKnownLocation?.label,
        'Near Syntagma, Athens',
      );
      expect(
        repo.activeElder.lastKnownLocation?.relativeUpdatedLabel(
          referenceTime: fixedNow,
        ),
        'Updated 2 min ago',
      );
      expect(
        repo.people.where((p) => !p.isAvailable).map((p) => p.name),
        containsAll(['Grandma', 'Aunt Eleni']),
      );

      // Connected caregivers (C7, E1, E5)
      expect(repo.activeElderCaregivers.length, 2);
      expect(repo.primaryCaregiver?.name, 'Maria');
      expect(repo.primaryCaregiver?.displayName, 'Maria · You');
      expect(repo.activeCaregiversSummary, 'Maria and Nikos');

      // Medications (C3, E1, E4)
      expect(repo.activeMedications.length, 3);
      expect(
        repo.activeMedications.map((m) => '${m.formattedTime} ${m.name}'),
        [
          '08:00 Morning medication',
          '14:00 Vitamin D',
          '20:00 Evening medication',
        ],
      );
      expect(repo.nextMedication?.name, 'Vitamin D');
      expect(repo.nextMedication?.todayStatus, MedicationStatus.pending);

      // Alerts (C10, C5)
      expect(repo.activeElderAlerts.length, 4);
      expect(
        repo.activeElderAlerts.map(
          (a) =>
              '${a.daySectionLabel(referenceTime: fixedNow)} ${a.historyHeader}',
        ),
        [
          'TODAY 12:31 · Possible fall',
          'YESTERDAY 20:00 · Missed medication',
          'YESTERDAY 18:42 · SOS cancelled',
          'MONDAY 10:15 · Possible fall',
        ],
      );

      // Default settings (S0, C8, C9)
      expect(repo.selectedRole, isNull);
      expect(repo.settings.voicePromptsEnabled, isTrue);
      expect(repo.settings.vibrationEnabled, isTrue);
      expect(repo.settings.fallAlertsEnabled, isTrue);
      expect(repo.settings.sosAlertsEnabled, isTrue);
      expect(repo.settings.missedMedicationAlertsEnabled, isTrue);
      expect(repo.settings.reminderSuggestionsEnabled, isTrue);

      // Static demo constants (E1–E4, C4)
      expect(GranPalDemoConstants.emergencyNumber, '112');
      expect(GranPalDemoConstants.sosHoldDuration, const Duration(seconds: 2));
      expect(
        GranPalDemoConstants.fallCheckCountdown,
        const Duration(seconds: 20),
      );
      expect(GranPalDemoConstants.sampleMedicationInput.name, 'Calcium');
      expect(GranPalDemoConstants.voiceAssistantOptions.length, 3);
      expect(GranPalDemoConstants.fallCheckVoiceReplies.length, 2);
      expect(GranPalDemoConstants.medicationVoiceReplies.length, 2);
    });

    test(
      'initialize is idempotent and does not duplicate seed entries',
      () async {
        final db = InMemoryGranPalDatabase();
        final repo = GranPalRepository(db, clock: () => fixedNow);

        await repo.initialize();
        await repo.initialize();

        expect(repo.people.length, 3);
        expect(repo.caregivers.length, 2);
        expect(repo.medications.length, 3);
        expect(repo.alerts.length, 4);
        expect(repo.doseConfirmations.length, 19);
      },
    );
  });

  group('SQLite map serialization round-trips', () {
    test('all models survive toMap -> fromMap cleanly', () {
      final seed = GranPalSeedData.build(referenceTime: fixedNow);

      for (final person in seed.people) {
        expect(Person.fromMap(person.toMap()), person);
      }
      for (final caregiver in seed.caregivers) {
        expect(Caregiver.fromMap(caregiver.toMap()), caregiver);
      }
      for (final medication in seed.medications) {
        expect(Medication.fromMap(medication.toMap()), medication);
      }
      for (final confirmation in seed.doseConfirmations) {
        expect(DoseConfirmation.fromMap(confirmation.toMap()), confirmation);
      }
      for (final alert in seed.alerts) {
        expect(AlertEvent.fromMap(alert.toMap()), alert);
      }
      expect(AppSettings.fromMap(seed.settings.toMap()), seed.settings);
    });
  });

  group('Local medication day', () {
    test('seed history and confirmations use the current hour', () {
      for (final now in [
        DateTime(2026, 12, 9),
        DateTime(2026, 12, 9, 8, 2),
        DateTime(2026, 12, 9, 9),
      ]) {
        final seed = GranPalSeedData.build(referenceTime: now);
        expect(
          seed.alerts.every((alert) => !alert.timestamp.isAfter(now)),
          isTrue,
        );
        expect(
          seed.doseConfirmations.every((dose) => !dose.recordedAt.isAfter(now)),
          isTrue,
        );
        expect(seed.medications[1].todayStatus, MedicationStatus.upcoming);
      }

      final beforeConfirmation = GranPalSeedData.build(
        referenceTime: DateTime(2026, 12, 9, 8, 2),
      );
      final morning = beforeConfirmation.medications.first;
      expect(morning.todayStatus, MedicationStatus.pending);
      expect(morning.todayConfirmedAt, isNull);
    });

    test(
      'keeps state on the same day and applies F14 once the date advances',
      () async {
        var now = DateTime(2026, 12, 31, 23, 55);
        final db = InMemoryGranPalDatabase();
        final repo = GranPalRepository(db, clock: () => now);
        addTearDown(repo.dispose);
        await repo.initialize();
        await repo.selectRole(AppRole.caregiver);
        await repo.snoozeMedication('med_evening');
        await repo.acceptReminderSuggestion(repo.reminderSuggestions.single);

        Medication medication(String id) => repo.activeMedications.singleWhere(
          (medication) => medication.id == id,
        );

        await repo.initialize();
        expect(
          medication('med_morning').todayStatus,
          MedicationStatus.confirmed,
        );
        expect(medication('med_evening').snoozedUntil, isNotNull);
        expect(medication('med_vitamin_d').formattedTime, '14:00');
        expect(
          medication('med_vitamin_d').nextDayScheduleEffectiveDay,
          20270101,
        );
        expect(
          Medication.fromMap(medication('med_vitamin_d').toMap()),
          medication('med_vitamin_d'),
        );

        final confirmationCount = repo.doseConfirmations.length;
        now = DateTime(2027, 1, 1, 8, 30);
        await repo.refreshForNewDay();
        expect(medication('med_morning').todayStatus, MedicationStatus.pending);
        expect(medication('med_morning').todayConfirmedAt, isNull);
        expect(
          medication('med_evening').todayStatus,
          MedicationStatus.upcoming,
        );
        expect(medication('med_evening').snoozedUntil, isNull);
        expect(medication('med_vitamin_d').formattedTime, '14:30');
        expect(medication('med_vitamin_d').nextDayScheduleEffectiveDay, isNull);
        expect(medication('med_vitamin_d').suggestionOutcomeNote, isNull);
        expect(repo.reminderSuggestions, isEmpty);
        expect(repo.selectedRole, AppRole.caregiver);
        // Vitamin D and Evening were never confirmed on 2026-12-31, so
        // midnight rollover saves both in history as missed.
        expect(repo.doseConfirmations, hasLength(confirmationCount + 2));
        expect(
          repo.doseConfirmations
              .where(
                (dose) =>
                    dose.wasMissed &&
                    dose.recordedAt.year == 2026 &&
                    dose.recordedAt.day == 31,
              )
              .map((dose) => dose.medicationId),
          containsAll(['med_vitamin_d', 'med_evening']),
        );

        await repo.confirmDose('med_morning');
        await repo.initialize();
        expect(
          medication('med_morning').todayStatus,
          MedicationStatus.confirmed,
        );
        expect(repo.doseConfirmations, hasLength(confirmationCount + 3));
      },
    );

    test(
      'uses the day after the acceptance even if a rollover was missed',
      () async {
        var now = DateTime(2026, 12, 9, 14, 5);
        final repo = GranPalRepository(
          InMemoryGranPalDatabase(),
          clock: () => now,
        );
        addTearDown(repo.dispose);
        await repo.initialize();

        Medication vitaminD() => repo.activeMedications.singleWhere(
          (med) => med.id == 'med_vitamin_d',
        );

        now = DateTime(2026, 12, 10, 0, 5);
        await repo.acceptReminderSuggestion(repo.reminderSuggestions.single);
        await repo.initialize();
        expect(vitaminD().formattedTime, '14:00');
        expect(vitaminD().suggestionOutcomeNote, 'From tomorrow: 14:30');

        now = DateTime(2026, 12, 13);
        await repo.initialize();
        expect(vitaminD().formattedTime, '14:30');
        expect(vitaminD().suggestionOutcomeNote, isNull);
      },
    );

    test('C10 day headings never repeat for two different days', () {
      // Wednesday 16 Dec 2026.
      final now = DateTime(2026, 12, 16, 22);
      String heading(DateTime when) => AlertEvent(
        id: 'a',
        elderId: 'grandpa',
        type: AlertType.sosSent,
        tone: AlertTone.danger,
        title: 'Grandpa needs help',
        subtitle: '',
        timestamp: when,
        isActive: false,
      ).daySectionLabel(referenceTime: now);

      expect(heading(DateTime(2026, 12, 16, 9)), 'TODAY');
      expect(heading(DateTime(2026, 12, 15, 23)), 'YESTERDAY');
      // Within the past week: the weekday, as in Figma.
      expect(heading(DateTime(2026, 12, 14, 10)), 'MONDAY');
      expect(heading(DateTime(2026, 12, 10, 10)), 'THURSDAY');
      // A week or more ago: the weekday and the date.
      expect(heading(DateTime(2026, 12, 9, 10)), 'WEDNESDAY 9 DEC');
      expect(heading(DateTime(2026, 12, 7, 10)), 'MONDAY 7 DEC');
      expect(heading(DateTime(2025, 12, 29, 10)), 'MONDAY 29 DEC 2025');
    });

    test(
      'the demo fall keeps the place read with it, not the live one (M4)',
      () {
        LocationSnapshot fallPlace(DateTime now) =>
            GranPalSeedData.build(referenceTime: now).alerts
                .singleWhere((a) => a.id == 'alert_today_fall')
                .location!;

        // Right after the 12:31 fall, as in Figma C5 (243:1081).
        final justAfter = DateTime(2026, 12, 9, 12, 31);
        expect(
          fallPlace(justAfter).relativeUpdatedLabel(referenceTime: justAfter),
          'Updated 2 min ago',
        );
        // Opened at 17:31, the fall's place is 5 hours old; Grandpa's live
        // place on C1 is still 2 minutes old.
        final evening = DateTime(2026, 12, 9, 17, 31);
        expect(fallPlace(evening).updatedAt, DateTime(2026, 12, 9, 12, 29));
        expect(
          fallPlace(evening).relativeUpdatedLabel(referenceTime: evening),
          'Updated 5 hr ago',
        );
        final grandpa = GranPalSeedData.build(referenceTime: evening).people
            .singleWhere((p) => p.id == 'grandpa');
        expect(
          grandpa.lastKnownLocation!.relativeUpdatedLabel(
            referenceTime: evening,
          ),
          'Updated 2 min ago',
        );
        // Before 12:31 the demo fall happens "now", so its place is 2 minutes
        // old, never in the future.
        final morning = DateTime(2026, 12, 9, 9);
        expect(fallPlace(morning).updatedAt, DateTime(2026, 12, 9, 8, 58));
      },
    );

    test(
      'an evening first launch or demo reset makes the C10 missed alert',
      () async {
        final repo = GranPalRepository(
          InMemoryGranPalDatabase(),
          clock: () => DateTime(2026, 12, 9, 19, 45),
        );
        addTearDown(repo.dispose);

        void expectVitaminDMissedAlert() {
          final vitaminD = repo.medications.singleWhere(
            (m) => m.id == 'med_vitamin_d',
          );
          expect(vitaminD.todayStatus, MedicationStatus.missed);
          final alert = repo.activeElderAlerts.singleWhere(
            (a) => a.id == 'alert_missed_med_vitamin_d_20261209',
          );
          expect(alert.timestamp, DateTime(2026, 12, 9, 15));
        }

        await repo.initialize();
        expectVitaminDMissedAlert();
        await repo.resetDemoData();
        expectVitaminDMissedAlert();
      },
    );
  });

  group('F14 answer lasts one day (review fix B2, B3)', () {
    test(
      'Keep shows its note on that day only, then only new late doses count',
      () async {
        var now = DateTime(2026, 12, 9, 14, 5);
        final repo = GranPalRepository(
          InMemoryGranPalDatabase(),
          clock: () => now,
        );
        addTearDown(repo.dispose);
        await repo.initialize();
        Medication vitaminD() => repo.activeMedications.singleWhere(
          (med) => med.id == 'med_vitamin_d',
        );

        await repo.dismissReminderSuggestion('med_vitamin_d');
        expect(vitaminD().suggestionOutcomeNote, 'Reminder stays at 14:00');
        expect(repo.reminderSuggestions, isEmpty);

        // Next day: the note is gone and the old late doses no longer count.
        now = DateTime(2026, 12, 10, 9);
        await repo.refreshForNewDay();
        expect(vitaminD().suggestionOutcomeNote, isNull);
        expect(vitaminD().suggestionDecision, ReminderSuggestionDecision.none);
        expect(repo.reminderSuggestions, isEmpty);

        // Three more late days after the answer bring a new suggestion.
        for (final day in [10, 11, 12]) {
          now = DateTime(2026, 12, day, 9);
          await repo.refreshForNewDay();
          now = DateTime(2026, 12, day, 14, 30);
          await repo.confirmDose('med_vitamin_d');
          if (day < 12) expect(repo.reminderSuggestions, isEmpty);
        }
        final suggestion = repo.reminderSuggestions.single;
        expect(suggestion.suggestedTimeLabel, '14:30');
        expect(suggestion.sampleCount, 3);
        expect(
          suggestion.detailMessage,
          'Grandpa has confirmed Vitamin D around 14:30 on 3 days. '
          'From tomorrow, GranPal will remind him at 14:30.',
        );
      },
    );

    test('Use 14:30 does not suggest again from doses before it', () async {
      var now = DateTime(2026, 12, 9, 14, 5);
      final repo = GranPalRepository(
        InMemoryGranPalDatabase(),
        clock: () => now,
      );
      addTearDown(repo.dispose);
      await repo.initialize();
      await repo.acceptReminderSuggestion(repo.reminderSuggestions.single);

      now = DateTime(2026, 12, 10, 9);
      await repo.refreshForNewDay();
      final vitaminD = repo.activeMedications.singleWhere(
        (med) => med.id == 'med_vitamin_d',
      );
      expect(vitaminD.formattedTime, '14:30');
      expect(vitaminD.suggestionDecision, ReminderSuggestionDecision.none);
      // The doses that led to 14:30 were 30 min late against 14:00; they
      // must not now suggest 15:00.
      expect(repo.reminderSuggestions, isEmpty);
    });
  });

  group('Medication flow & F14 adaptive reminder timing', () {
    test(
      'F14 samples distinct days and early responses reduce the average delay',
      () async {
        final database = InMemoryGranPalDatabase();
        final now = DateTime(2026, 12, 9, 18);
        final repo = GranPalRepository(database, clock: () => now);
        addTearDown(repo.dispose);
        await repo.initialize();
        final medication = await repo.addMedication(
          name: 'Test medication',
          dosage: '1 tablet',
          scheduledHour: 14,
          scheduledMinute: 0,
        );
        var index = 0;
        Future<void> record(int day, int hour, int minute) =>
            database.insertDoseConfirmation(
              DoseConfirmation(
                id: 'test-confirmation-${index++}',
                medicationId: medication.id,
                elderId: medication.elderId,
                scheduledHour: 14,
                scheduledMinute: 0,
                recordedAt: DateTime(2026, 12, day, hour, minute),
              ),
            );
        ReminderTimeSuggestion? suggestion() => repo.reminderSuggestions
            .where((item) => item.medicationId == medication.id)
            .firstOrNull;

        await record(6, 14, 32);
        await record(6, 14, 35);
        await record(6, 14, 36);
        await record(7, 14, 32);
        await repo.initialize();
        expect(suggestion(), isNull);

        await record(8, 13, 30);
        await record(8, 14, 30);
        await repo.initialize();
        expect(suggestion(), isNull);

        await record(9, 14, 35);
        await repo.initialize();
        expect(suggestion()?.sampleCount, 4);
        expect(suggestion()?.suggestedTimeLabel, '14:15');
      },
    );

    test('concurrent and repeated confirmation records one dose', () async {
      final repo = await createRepo();
      addTearDown(repo.dispose);

      await Future.wait([
        repo.confirmDose('med_vitamin_d'),
        repo.confirmDose('med_vitamin_d'),
      ]);
      await repo.confirmDose('med_vitamin_d');
      await repo.snoozeMedication('med_vitamin_d');

      final today = repo.doseConfirmations.where(
        (dose) =>
            dose.medicationId == 'med_vitamin_d' && dose.recordedAt == fixedNow,
      );
      expect(today, hasLength(1));
      final medication = repo.activeMedications.singleWhere(
        (item) => item.id == 'med_vitamin_d',
      );
      expect(medication.todayStatus, MedicationStatus.confirmed);
      expect(medication.snoozedUntil, isNull);
    });

    test(
      'computes F14 suggestion for Vitamin D and handles accept/dismiss',
      () async {
        final repo = await createRepo();

        final suggestions = repo.reminderSuggestions;
        expect(suggestions.length, 1);
        final suggestion = suggestions.first;
        expect(suggestion.medicationId, 'med_vitamin_d');
        expect(suggestion.title, 'Move Vitamin D to 14:30?');
        expect(suggestion.shortReason, 'Usually confirmed around 14:30');

        // Accept ("Use 14:30")
        await repo.acceptReminderSuggestion(suggestion);
        expect(repo.reminderSuggestions, isEmpty);
        final updated = repo.activeMedications.firstWhere(
          (m) => m.id == 'med_vitamin_d',
        );
        expect(updated.suggestionOutcomeNote, 'From tomorrow: 14:30');

        // Fresh repo -> Dismiss ("Keep 14:00")
        final repo2 = await createRepo();
        await repo2.dismissReminderSuggestion('med_vitamin_d');
        expect(repo2.reminderSuggestions, isEmpty);
        final kept = repo2.activeMedications.firstWhere(
          (m) => m.id == 'med_vitamin_d',
        );
        expect(kept.suggestionOutcomeNote, 'Reminder stays at 14:00');
      },
    );

    test('a new medication gets its status from the current time', () async {
      // fixedNow is 14:05: 14:00 has passed, 20:00 has not.
      final repo = await createRepo();
      final past = await repo.addMedication(
        name: 'Calcium',
        dosage: '1 tablet',
        scheduledHour: 14,
        scheduledMinute: 0,
      );
      final later = await repo.addMedication(
        name: 'Magnesium',
        dosage: '1 tablet',
        scheduledHour: 20,
        scheduledMinute: 0,
        frequency: MedicationFrequency.weekly,
      );
      MedicationStatus statusOf(Medication added) => repo.activeMedications
          .firstWhere((m) => m.id == added.id)
          .todayStatus;
      expect(statusOf(past), MedicationStatus.pending);
      expect(statusOf(later), MedicationStatus.upcoming);
    });

    test(
      'adding, confirming, and snoozing medications updates shared state',
      () async {
        final repo = await createRepo();

        await repo.addMedication(
          name: 'Calcium',
          dosage: '1 tablet',
          scheduledHour: 14,
          scheduledMinute: 0,
          frequency: MedicationFrequency.daily,
        );
        expect(repo.activeMedications.length, 4);
        expect(repo.activeMedications.any((m) => m.name == 'Calcium'), isTrue);

        await repo.snoozeMedication('med_vitamin_d');
        expect(
          repo.activeMedications
              .firstWhere((m) => m.id == 'med_vitamin_d')
              .snoozedUntil,
          fixedNow.add(GranPalDemoConstants.medicationSnoozeDuration),
        );

        await repo.confirmDose('med_vitamin_d');
        final vitaminD = repo.activeMedications.firstWhere(
          (m) => m.id == 'med_vitamin_d',
        );
        expect(vitaminD.todayStatus, MedicationStatus.confirmed);
        expect(vitaminD.snoozedUntil, isNull);
      },
    );
  });

  group('Demo Controls (D5), invitations, SOS, location, and settings', () {
    test(
      'switchRoleKeepData preserves edits while resetDemoData restores seed',
      () async {
        final repo = await createRepo();

        await repo.selectRole(AppRole.caregiver);
        await repo.addMedication(
          name: 'Calcium',
          dosage: '1 tablet',
          scheduledHour: 14,
          scheduledMinute: 0,
        );

        await repo.switchRoleKeepData();
        expect(repo.selectedRole, isNull);
        expect(repo.activeMedications.length, 4);

        await repo.selectRole(AppRole.elder);
        expect(repo.selectedRole, AppRole.elder);
        expect(repo.activeMedications.any((m) => m.name == 'Calcium'), isTrue);

        await repo.resetDemoData();
        expect(repo.selectedRole, isNull);
        expect(repo.activeMedications.length, 3);
      },
    );

    test(
      'person picker rejects unavailable people and creates invite links',
      () async {
        final repo = await createRepo();

        expect(await repo.selectElder('grandma'), isFalse);
        expect(repo.activeElder.id, 'grandpa');

        final invitedElder = await repo.inviteOlderAdult(
          name: 'Sofia',
          relationship: 'Grandmother',
        );
        expect(invitedElder.invitationLink, 'https://granpal.app/invite/sofia');
        expect(repo.people.length, 4);

        final invitedCaregiver = await repo.inviteCaregiver(
          name: 'Eleni',
          relationship: 'Granddaughter',
        );
        expect(
          invitedCaregiver.invitationLink,
          'https://granpal.app/invite/eleni',
        );
        expect(repo.activeElderCaregivers.length, 3);
      },
    );

    test(
      'SOS trigger, delivery progression, cancel, and fall check OK',
      () async {
        final repo = await createRepo();

        final sos = await repo.triggerSos();
        expect(repo.activeEmergencyAlert?.id, sos.id);
        expect(sos.deliveries.length, 2);
        expect(sos.deliveries.first.status, DeliveryStatus.sending);

        // One emergency at a time: a fall or the caregiver demo alert while
        // the SOS is open returns the same alert.
        final alertCount = repo.activeElderAlerts.length;
        final again = await repo.triggerSos(
          type: AlertType.possibleFallNoResponse,
        );
        expect(again.id, sos.id);
        expect(repo.activeElderAlerts.length, alertCount);
        expect(repo.activeElderAlerts.where((a) => a.isActive), hasLength(1));

        await repo.updateAlertDeliveries(
          sos.id,
          sos.deliveries
              .map((d) => d.copyWith(status: DeliveryStatus.delivered))
              .toList(),
        );
        expect(
          repo.activeEmergencyAlert?.deliveries.first.status,
          DeliveryStatus.delivered,
        );

        await repo.cancelActiveSos();
        expect(repo.activeEmergencyAlert, isNull);
        expect(repo.activeElderAlerts.first.type, AlertType.sosCancelled);

        final fallOk = await repo.recordFallCheckOk();
        expect(fallOk.type, AlertType.possibleFallOk);
        expect(fallOk.tone, AlertTone.success);
      },
    );

    test('Seen comes only from Maria opening an open alert', () async {
      final repo = await createRepo();
      final sos = await repo.triggerSos();
      DeliveryStatus statusOf(String caregiverId) => repo
          .activeEmergencyAlert!
          .deliveries
          .singleWhere((receipt) => receipt.caregiverId == caregiverId)
          .status;

      // Maria is the caregiver using this phone; Nikos keeps his status.
      await repo.markAlertSeen(sos.id);
      expect(statusOf('caregiver_maria'), DeliveryStatus.seen);
      expect(statusOf('caregiver_nikos'), DeliveryStatus.sending);

      // A late update from the delivery simulator never moves Seen back.
      await repo.updateAlertDeliveries(sos.id, [
        for (final receipt in sos.deliveries)
          receipt.copyWith(status: DeliveryStatus.delivered),
      ]);
      expect(statusOf('caregiver_maria'), DeliveryStatus.seen);
      expect(statusOf('caregiver_nikos'), DeliveryStatus.delivered);

      // A closed alert keeps its receipts as they were.
      await repo.cancelActiveSos();
      await repo.markAlertSeen(sos.id);
      final closed = repo.alerts.singleWhere((alert) => alert.id == sos.id);
      expect(
        closed.deliveries
            .singleWhere((receipt) => receipt.caregiverId == 'caregiver_nikos')
            .status,
        DeliveryStatus.delivered,
      );
    });

    test('alerts carry the location only while sharing is on', () async {
      final db = InMemoryGranPalDatabase();
      final repo = GranPalRepository(db, clock: () => fixedNow);
      await repo.initialize();

      // Sharing on (the seed): SOS and "I'm OK" carry the last place.
      final place = repo.activeElder.lastKnownLocation;
      expect(place, isNotNull);
      final sharedSos = await repo.triggerSos();
      expect(sharedSos.location, place);
      await repo.cancelActiveSos();
      expect((await repo.recordFallCheckOk()).location, place);

      // Sharing off: the place stays saved, but no alert carries it.
      await db.upsertPerson(
        repo.activeElder.copyWith(isLocationSharingEnabled: false),
      );
      final privateRepo = GranPalRepository(db, clock: () => fixedNow);
      await privateRepo.initialize();
      expect(privateRepo.activeElder.lastKnownLocation, place);
      final privateSos = await privateRepo.triggerSos();
      expect(privateSos.location, isNull);
      await privateRepo.cancelActiveSos();
      expect((await privateRepo.recordFallCheckOk()).location, isNull);
    });

    test(
      'location and settings updates work and safety alerts stay on',
      () async {
        final repo = await createRepo();

        final newLocation = LocationSnapshot(
          label: 'National Garden, Athens',
          latitude: 37.9731,
          longitude: 23.7372,
          updatedAt: fixedNow,
        );
        await repo.updateActiveElderLocation(newLocation);
        expect(repo.activeElder.lastKnownLocation, newLocation);

        await repo.updateElderSettings(
          voicePromptsEnabled: false,
          vibrationEnabled: false,
        );
        await repo.updateNotificationSettings(
          missedMedicationAlertsEnabled: false,
          reminderSuggestionsEnabled: false,
        );

        expect(repo.settings.voicePromptsEnabled, isFalse);
        expect(repo.settings.vibrationEnabled, isFalse);
        expect(repo.settings.missedMedicationAlertsEnabled, isFalse);
        expect(repo.settings.reminderSuggestionsEnabled, isFalse);
        expect(repo.reminderSuggestions, isEmpty);
        // C9: Emergency alerts can never be turned off.
        expect(repo.settings.fallAlertsEnabled, isTrue);
        expect(repo.settings.sosAlertsEnabled, isTrue);
      },
    );
  });
}
