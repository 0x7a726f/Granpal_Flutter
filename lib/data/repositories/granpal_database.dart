import '../models/models.dart';

/// Abstract storage contract (Decision D1).
///
/// Android uses a `sqflite` implementation (Stage 5, T5.1); the web preview
/// and unit tests use [InMemoryGranPalDatabase] behind this same interface so
/// screens and [GranPalRepository] never depend directly on a concrete DB.
abstract class GranPalDatabase {
  /// Initializes storage and seeds fictional demo records if empty (idempotent).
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
  Future<void> insertDoseConfirmation(DoseConfirmation confirmation);

  // Alerts (falls, SOS, missed medication)
  Future<List<AlertEvent>> getAlerts({String? elderId});
  Future<void> upsertAlert(AlertEvent alert);

  // App, elder phone, and caregiver notification settings
  Future<AppSettings> getSettings();
  Future<void> saveSettings(AppSettings settings);
}
