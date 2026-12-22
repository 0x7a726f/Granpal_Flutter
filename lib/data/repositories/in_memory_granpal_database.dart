import '../models/medication_day.dart';
import '../models/models.dart';
import '../seed/granpal_seed_data.dart';
import 'granpal_database.dart';

/// In-memory implementation for tests, previews, and Flutter Web.
class InMemoryGranPalDatabase implements GranPalDatabase {
  final Map<String, Person> _people = {};
  final Map<String, Caregiver> _caregivers = {};
  final Map<String, Medication> _medications = {};
  final List<DoseConfirmation> _doseConfirmations = [];
  final Map<String, AlertEvent> _alerts = {};
  AppSettings _settings = const AppSettings();
  int? _lastMedicationDay;

  @override
  Future<void> initialize({DateTime? referenceTime}) async {
    final now = referenceTime ?? DateTime.now();
    final today = medicationDayKey(now);
    final lastDay = _lastMedicationDay;
    if (lastDay == null) {
      _applySeed(GranPalSeedData.build(referenceTime: now));
    } else if (today > lastDay) {
      for (final item in _medications.values) {
        for (final missed in missedDoseConfirmationsForRange(
          item,
          lastDay,
          today,
        )) {
          if (!_doseConfirmations.any((c) => c.id == missed.id)) {
            _doseConfirmations.add(missed);
          }
        }
      }
      _medications.updateAll((_, item) => rollMedicationToDay(item, now));
    } else {
      return;
    }
    _lastMedicationDay = today;
  }

  @override
  Future<void> resetToSeedData({DateTime? referenceTime}) async {
    final now = referenceTime ?? DateTime.now();
    _people.clear();
    _caregivers.clear();
    _medications.clear();
    _doseConfirmations.clear();
    _alerts.clear();
    _applySeed(GranPalSeedData.build(referenceTime: now));
    _lastMedicationDay = medicationDayKey(now);
  }

  void _applySeed(GranPalSeedBundle bundle) {
    for (final person in bundle.people) {
      _people[person.id] = person;
    }
    for (final caregiver in bundle.caregivers) {
      _caregivers[caregiver.id] = caregiver;
    }
    for (final medication in bundle.medications) {
      _medications[medication.id] = medication;
    }
    _doseConfirmations.addAll(bundle.doseConfirmations);
    for (final alert in bundle.alerts) {
      _alerts[alert.id] = alert;
    }
    _settings = bundle.settings;
  }

  @override
  Future<List<Person>> getPeople() async => List.unmodifiable(_people.values);

  @override
  Future<void> upsertPerson(Person person) async {
    _people[person.id] = person;
  }

  @override
  Future<List<Caregiver>> getCaregivers({String? elderId}) async {
    final values = _caregivers.values.where(
      (c) => elderId == null || c.elderId == elderId,
    );
    return List.unmodifiable(values);
  }

  @override
  Future<void> upsertCaregiver(Caregiver caregiver) async {
    _caregivers[caregiver.id] = caregiver;
  }

  @override
  Future<List<Medication>> getMedications({String? elderId}) async {
    final list =
        _medications.values
            .where((m) => elderId == null || m.elderId == elderId)
            .toList()
          ..sort(
            (a, b) =>
                a.scheduledTotalMinutes.compareTo(b.scheduledTotalMinutes),
          );
    return List.unmodifiable(list);
  }

  @override
  Future<void> upsertMedication(Medication medication) async {
    _medications[medication.id] = medication;
  }

  @override
  Future<void> deleteMedication(String id) async {
    _medications.remove(id);
  }

  @override
  Future<List<DoseConfirmation>> getDoseConfirmations({String? elderId}) async {
    final list =
        _doseConfirmations
            .where((c) => elderId == null || c.elderId == elderId)
            .toList()
          ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    return List.unmodifiable(list);
  }

  @override
  Future<void> insertDoseConfirmation(
    DoseConfirmation confirmation, {
    Medication? updatedMedication,
  }) async {
    final exists = _doseConfirmations.any((c) => c.id == confirmation.id);
    if (!exists) {
      if (updatedMedication != null) {
        _medications[updatedMedication.id] = updatedMedication;
      }
      _doseConfirmations.add(confirmation);
    }
  }

  @override
  Future<List<AlertEvent>> getAlerts({String? elderId}) async {
    final list =
        _alerts.values
            .where((a) => elderId == null || a.elderId == elderId)
            .toList()
          ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return List.unmodifiable(list);
  }

  @override
  Future<void> upsertAlert(AlertEvent alert) async {
    _alerts[alert.id] = alert;
  }

  @override
  Future<AppSettings> getSettings() async => _settings;

  @override
  Future<void> saveSettings(AppSettings settings) async {
    _settings = settings;
  }
}
