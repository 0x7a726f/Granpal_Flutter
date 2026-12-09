import '../models/models.dart';

/// Abstract storage contract (Decision D1).
///
/// Android uses SQLite while browser previews and widget tests use an
/// in-memory store. Screens work with the shared repository.
abstract class GranPalDatabase {
  /// Seeds first-launch data and rolls the schedule forward on a later day.
  Future<void> initialize({DateTime? referenceTime});

  /// Wipes all records and restores the clean seeded demo dataset (D5 Reset).
  Future<void> resetToSeedData({DateTime? referenceTime});

  // People (older adults)
  Future<List<Person>> getPeople();
  Future<void> upsertPerson(Person person);

  // Connected caregivers
  Future<List<Caregiver>> getCaregivers({String? elderId});
  Future<void> upsertCaregiver(Caregiver caregiver);

  // Medications
  Future<List<Medication>> getMedications({String? elderId});
  Future<void> upsertMedication(Medication medication);
  Future<void> deleteMedication(String id);

  // Historical dose confirmations (powers F14 adaptive reminders)
  Future<List<DoseConfirmation>> getDoseConfirmations({String? elderId});

  /// Stores the confirmation and any associated status change together.
  Future<void> insertDoseConfirmation(
    DoseConfirmation confirmation, {
    Medication? updatedMedication,
  });

  // Alerts (falls, SOS, missed medication)
  Future<List<AlertEvent>> getAlerts({String? elderId});
  Future<void> upsertAlert(AlertEvent alert);

  // App, elder phone, and caregiver notification settings
  Future<AppSettings> getSettings();
  Future<void> saveSettings(AppSettings settings);
}
