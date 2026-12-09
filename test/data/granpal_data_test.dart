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

  group('Medication flow & F14 adaptive reminder timing', () {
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
