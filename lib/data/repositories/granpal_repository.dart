import 'package:flutter/foundation.dart';

import '../models/medication_day.dart';
import '../models/models.dart';
import '../seed/granpal_seed_data.dart';
import 'granpal_database.dart';

/// Shared application repository built on [ChangeNotifier] (Decision D2).
///
/// Both Elder and Caregiver screens read and mutate shared state exclusively
/// through this repository so edits flow immediately across screens and roles
/// on one phone (Decision D5).
class GranPalRepository extends ChangeNotifier {
  GranPalRepository(this._database, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final GranPalDatabase _database;
  final DateTime Function() _clock;

  /// Current time from the repository clock (fixed in tests).
  DateTime get now => _clock();

  bool _isLoaded = false;
  bool _checkingMissedDoses = false;
  int? _loadedMedicationDay;
  int _idCounter = 0;
  final _doseActionsInProgress = <String>{};

  List<Person> _people = const [];
  List<Caregiver> _caregivers = const [];
  List<Medication> _medications = const [];
  List<DoseConfirmation> _doseConfirmations = const [];
  List<AlertEvent> _alerts = const [];
  List<AlertEvent> _initialMissedDoseAlerts = const [];
  AppSettings _settings = const AppSettings();

  bool get isLoaded => _isLoaded;
  AppSettings get settings => _settings;
  AppRole? get selectedRole => _settings.selectedRole;

  /// Missed-dose alerts newly created during the most recent [initialize]
  /// pass (for example when reopening the app after a dose became 60 minutes
  /// overdue), excluding historical alerts already persisted before startup.
  List<AlertEvent> get initialMissedDoseAlerts =>
      List.unmodifiable(_initialMissedDoseAlerts);

  List<Person> get people => List.unmodifiable(_people);
  List<Caregiver> get caregivers => List.unmodifiable(_caregivers);
  List<Medication> get medications => List.unmodifiable(_medications);
  List<DoseConfirmation> get doseConfirmations =>
      List.unmodifiable(_doseConfirmations);
  List<AlertEvent> get alerts => List.unmodifiable(_alerts);

  /// Active older adult (defaults to Grandpa).
  Person get activeElder {
    for (final person in _people) {
      if (person.id == _settings.selectedElderId) return person;
    }
    return _people.first;
  }

  /// Caregivers connected to [activeElder].
  List<Caregiver> get activeElderCaregivers =>
      List.unmodifiable(_caregivers.where((c) => c.elderId == activeElder.id));

  /// Primary caregiver contact (e.g. Maria for "Call Maria" on E5).
  Caregiver? get primaryCaregiver {
    final list = activeElderCaregivers;
    if (list.isEmpty) return null;
    for (final caregiver in list) {
      if (caregiver.isCurrentUser) return caregiver;
    }
    return list.first;
  }

  /// Human-readable list like `"Maria and Nikos"` for E1 / E5a / C7.
  String get activeCaregiversSummary {
    final names = activeElderCaregivers
        .where((c) => !c.isPendingInvitation)
        .map((c) => c.name)
        .toList();
    if (names.isEmpty) return 'No caregivers yet';
    if (names.length == 1) return names.first;
    if (names.length == 2) return '${names[0]} and ${names[1]}';
    return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  }

  /// Chronologically sorted medications for [activeElder] (C3, E1, E4).
  /// Today's schedule: a Weekly medication is left out on its other days.
  /// Unconfirmed doses follow the clock: Upcoming before their time, Pending
  /// for 60 minutes, and Missed ("Not confirmed by Grandpa") after 60 minutes.
  List<Medication> get activeMedications {
    final now = _clock();
    return List.unmodifiable(
      _medications
          .where((m) => m.elderId == activeElder.id && m.isScheduledOn(now))
          .map((m) {
            if (m.todayStatus == MedicationStatus.confirmed ||
                m.todayStatus == MedicationStatus.missed) {
              return m;
            }
            final live = unconfirmedDoseStatus(
              now,
              m.scheduledHour,
              m.scheduledMinute,
            );
            return live == m.todayStatus ? m : m.copyWith(todayStatus: live);
          }),
    );
  }

  List<Medication> get unconfirmedMedications => List.unmodifiable(
    activeMedications.where(
      (medication) => medication.todayStatus != MedicationStatus.confirmed,
    ),
  );

  /// Next dose that can be opened from E1, respecting a snoozed reminder.
  Medication? get nextElderReminder {
    final now = _clock();
    final available = unconfirmedMedications.where((medication) {
      final until = medication.snoozedUntil;
      return until == null || !until.isAfter(now);
    });
    return available
            .where(
              (medication) =>
                  medication.todayStatus == MedicationStatus.missed ||
                  medication.todayStatus == MedicationStatus.pending,
            )
            .firstOrNull ??
        available.firstOrNull;
  }

  /// Next actionable medication shown on E1 Home and C1 Dashboard
  /// (prioritizes missed/pending, then upcoming, then falls back to latest dose).
  Medication? get nextMedication {
    final meds = activeMedications;
    if (meds.isEmpty) return null;
    for (final med in meds) {
      if (med.todayStatus == MedicationStatus.missed ||
          med.todayStatus == MedicationStatus.pending) {
        return med;
      }
    }
    for (final med in meds) {
      if (med.todayStatus == MedicationStatus.upcoming) return med;
    }
    return meds.first;
  }

  /// Alerts for [activeElder], newest first (C10).
  List<AlertEvent> get activeElderAlerts =>
      List.unmodifiable(_alerts.where((a) => a.elderId == activeElder.id));

  /// Currently open SOS or fall emergency, if any (E5, C5).
  AlertEvent? get activeEmergencyAlert {
    for (final alert in activeElderAlerts) {
      if (alert.isActive) return alert;
    }
    return null;
  }

  /// F14 adaptive reminder time suggestions computed from [DoseConfirmation]
  /// history for medications whose average confirmation delay is >= 15 minutes
  /// across at least 3 distinct days and not yet accepted/dismissed.
  List<ReminderTimeSuggestion> get reminderSuggestions {
    if (!_settings.reminderSuggestionsEnabled) return const [];

    final elder = activeElder;
    final suggestions = <ReminderTimeSuggestion>[];

    for (final med in activeMedications) {
      if (med.suggestionDecision != ReminderSuggestionDecision.none) continue;

      final confirmations = <int, DoseConfirmation>{};
      // History is newest first. Keep the first recorded response on each day.
      // After an answer on C3a, only the days that follow it count, so the
      // late doses that led to the last suggestion do not ask again.
      final answeredDay = med.suggestionDecisionDay ?? 0;
      for (final dose in _doseConfirmations.reversed) {
        if (dose.medicationId != med.id || dose.wasMissed) continue;
        final day = medicationDayKey(dose.recordedAt.toLocal());
        if (day <= answeredDay) continue;
        confirmations.putIfAbsent(day, () => dose);
      }
      if (confirmations.length < 3) continue;

      final avgDelay =
          confirmations.values
              .map((dose) => dose.delayMinutes)
              .reduce((first, second) => first + second) /
          confirmations.length;
      if (avgDelay < 15) continue;

      // Round average offset to nearest 15-minute slot (e.g. +30 min -> 14:30).
      final roundedDelta = (avgDelay / 15).round() * 15;
      final suggestedTotal = (med.scheduledTotalMinutes + roundedDelta).clamp(
        0,
        23 * 60 + 45,
      );
      final suggestedHour = suggestedTotal ~/ 60;
      final suggestedMinute = suggestedTotal % 60;

      if (suggestedHour == med.scheduledHour &&
          suggestedMinute == med.scheduledMinute) {
        continue;
      }

      suggestions.add(
        ReminderTimeSuggestion(
          medicationId: med.id,
          medicationName: med.name,
          elderName: elder.name,
          currentHour: med.scheduledHour,
          currentMinute: med.scheduledMinute,
          suggestedHour: suggestedHour,
          suggestedMinute: suggestedMinute,
          sampleCount: confirmations.length,
        ),
      );
    }

    return List.unmodifiable(suggestions);
  }

  /// Loads initial data and refreshes the schedule if the local day changed.
  ///
  /// The fall service passes `false` for [checkMissedDoses]: only the app
  /// notifies Maria, and only about missed doses that it has found itself.
  Future<void> initialize({bool checkMissedDoses = true}) async {
    final now = _clock();
    await _database.initialize(referenceTime: now);
    await _reload();
    _loadedMedicationDay = medicationDayKey(now);
    if (!checkMissedDoses) return;
    final missed = await _markOverdueDosesMissed();
    _initialMissedDoseAlerts = missed.alerts;
  }

  /// Reloads all cached tables from the underlying database (used when the
  /// background fall-detection isolate writes a GPS fix or emergency alert to
  /// SQLite while the app was paused).
  Future<void> reload() async {
    if (!_isLoaded) return;
    await _reload();
  }

  /// Refreshes today's dose state when returning to the app after midnight.
  Future<void> refreshForNewDay() async {
    final loadedDay = _loadedMedicationDay;
    if (loadedDay == null || medicationDayKey(_clock()) <= loadedDay) return;
    await initialize();
  }

  /// Refreshes clock-driven UI (such as "Updated … ago" labels and due dose
  /// statuses), marks any newly overdue doses as missed, and reloads the
  /// schedule if the local calendar day changed.
  Future<List<AlertEvent>> refreshForClock() async {
    final loadedDay = _loadedMedicationDay;
    if (loadedDay == null) return const [];
    if (medicationDayKey(_clock()) > loadedDay) {
      await initialize();
      return _initialMissedDoseAlerts;
    }
    final result = await _markOverdueDosesMissed();
    if (!result.changed) notifyListeners();
    return result.alerts;
  }

  /// Persists any scheduled doses that crossed 60 minutes past their time
  /// without confirmation and creates C10 alerts when the C9 switch is on.
  Future<List<AlertEvent>> checkMissedDoses() async =>
      (await _markOverdueDosesMissed()).alerts;

  Future<({bool changed, List<AlertEvent> alerts})>
  _markOverdueDosesMissed() async {
    if (_checkingMissedDoses || !_isLoaded) {
      return (changed: false, alerts: const <AlertEvent>[]);
    }
    _checkingMissedDoses = true;
    try {
      final now = _clock();
      final dayKey = medicationDayKey(now);
      final elder = activeElder;
      var changed = false;
      final createdAlerts = <AlertEvent>[];

      for (final med in _medications) {
        if (med.elderId != elder.id || !med.isScheduledOn(now)) continue;
        if (med.todayStatus == MedicationStatus.confirmed ||
            med.todayStatus == MedicationStatus.missed) {
          continue;
        }
        if (!med.isMissedAt(now)) continue;

        await _database.upsertMedication(
          med.copyWith(todayStatus: MedicationStatus.missed),
        );
        changed = true;

        if (_settings.missedMedicationAlertsEnabled) {
          final alertId = 'alert_missed_${med.id}_$dayKey';
          if (!_alerts.any((alert) => alert.id == alertId)) {
            final missedAt = DateTime(
              now.year,
              now.month,
              now.day,
              med.scheduledHour,
              med.scheduledMinute,
            ).add(GranPalDemoConstants.missedDoseGracePeriod);
            final alert = _missedMedicationAlert(
              id: alertId,
              medication: med,
              elderName: elder.name,
              timestamp: missedAt.isAfter(now) ? now : missedAt,
            );
            await _database.upsertAlert(alert);
            createdAlerts.add(alert);
          }
        }
      }

      if (changed) await _reload();
      return (
        changed: changed,
        alerts: List<AlertEvent>.unmodifiable(createdAlerts),
      );
    } finally {
      _checkingMissedDoses = false;
    }
  }

  AlertEvent _missedMedicationAlert({
    required String id,
    required Medication medication,
    required String elderName,
    required DateTime timestamp,
  }) => AlertEvent(
    id: id,
    elderId: medication.elderId,
    type: AlertType.missedMedication,
    tone: AlertTone.warning,
    title: medication.name,
    subtitle: 'Not confirmed by $elderName',
    timestamp: timestamp,
    isActive: false,
  );

  Future<void> _reload() async {
    _people = await _database.getPeople();
    _caregivers = await _database.getCaregivers();
    _medications = await _database.getMedications();
    _doseConfirmations = await _database.getDoseConfirmations();
    _alerts = await _database.getAlerts();
    _settings = await _database.getSettings();
    _isLoaded = true;
    notifyListeners();
  }

  String _nextId(String prefix) {
    _idCounter += 1;
    return '${prefix}_${_clock().microsecondsSinceEpoch}_$_idCounter';
  }

  // ---------------------------------------------------------------------------
  // Role & Demo Controls (S0, D5)
  // ---------------------------------------------------------------------------

  Future<void> selectRole(AppRole role) async {
    final updated = _settings.copyWith(selectedRole: role);
    await _database.saveSettings(updated);
    await _reload();
  }

  /// Demo Controls (D5): return to S0 while preserving all database edits.
  Future<void> switchRoleKeepData() async {
    final updated = _settings.copyWith(clearSelectedRole: true);
    await _database.saveSettings(updated);
    await _reload();
  }

  /// Demo Controls (D5): wipe all edits back to clean seeded defaults + S0.
  Future<void> resetDemoData() async {
    final now = _clock();
    await _database.resetToSeedData(referenceTime: now);
    _initialMissedDoseAlerts = const [];
    _loadedMedicationDay = medicationDayKey(now);
    await _reload();
    // An evening reset gets its missed doses and C10 alerts at once, like an
    // evening first launch.
    await _markOverdueDosesMissed();
  }

  // ---------------------------------------------------------------------------
  // Older Adult Picker & Invitation (C1a, C1b, C1c)
  // ---------------------------------------------------------------------------

  /// Selects an available older adult on the caregiver dashboard.
  /// Returns `false` if the target person is unavailable (Grandma, Aunt Eleni).
  Future<bool> selectElder(String elderId) async {
    final match = _people.where((p) => p.id == elderId).firstOrNull;
    if (match == null || !match.isAvailable) return false;
    final updated = _settings.copyWith(selectedElderId: elderId);
    await _database.saveSettings(updated);
    await _reload();
    return true;
  }

  /// Creates a pending older-adult invitation (C1b -> C1c) and returns the link.
  Future<Person> inviteOlderAdult({
    required String name,
    required String relationship,
  }) async {
    final trimmedName = name.trim();
    final trimmedRel = relationship.trim();
    final link = GranPalDemoConstants.buildInvitationLink(trimmedName);
    final person = Person(
      id: _nextId('person'),
      name: trimmedName,
      relationship: trimmedRel,
      isAvailable: false,
      availabilityNote: 'Unavailable',
      isLocationSharingEnabled: false,
      invitationLink: link,
    );
    await _database.upsertPerson(person);
    await _reload();
    return person;
  }

  // ---------------------------------------------------------------------------
  // Connected Caregivers (C7, C7a, C7b)
  // ---------------------------------------------------------------------------

  Future<Caregiver> inviteCaregiver({
    required String name,
    required String relationship,
  }) async {
    final trimmedName = name.trim();
    final trimmedRel = relationship.trim();
    final link = GranPalDemoConstants.buildInvitationLink(trimmedName);
    final caregiver = Caregiver(
      id: _nextId('caregiver'),
      elderId: activeElder.id,
      name: trimmedName,
      relationship: trimmedRel,
      isPendingInvitation: true,
      invitationLink: link,
    );
    await _database.upsertCaregiver(caregiver);
    await _reload();
    return caregiver;
  }

  // ---------------------------------------------------------------------------
  // Medications & F14 Adaptive Reminders (C3, C3a, C4, E1, E4)
  // ---------------------------------------------------------------------------

  Future<Medication> addMedication({
    required String name,
    required String dosage,
    required int scheduledHour,
    required int scheduledMinute,
    MedicationFrequency frequency = MedicationFrequency.daily,
  }) async {
    final medication = Medication(
      id: _nextId('med'),
      elderId: activeElder.id,
      name: name.trim(),
      dosage: dosage.trim(),
      scheduledHour: scheduledHour,
      scheduledMinute: scheduledMinute,
      frequency: frequency,
      addedDay: medicationDayKey(_clock()),
      // Same time rule as the demo data: a time already passed today is due.
      todayStatus: unconfirmedDoseStatus(
        _clock(),
        scheduledHour,
        scheduledMinute,
      ),
    );
    await _database.upsertMedication(medication);
    await _reload();
    return medication;
  }

  /// Elder confirms a dose on E4 (T6.2) -> visible immediately on Caregiver C3.
  Future<void> confirmDose(String medicationId) =>
      _updateUnconfirmedDose(medicationId, (medication, now) {
        return _database.insertDoseConfirmation(
          DoseConfirmation(
            id: 'conf_${medication.id}_${medicationDayKey(now)}',
            medicationId: medication.id,
            elderId: medication.elderId,
            scheduledHour: medication.scheduledHour,
            scheduledMinute: medication.scheduledMinute,
            recordedAt: now,
          ),
          updatedMedication: medication.copyWith(
            todayStatus: MedicationStatus.confirmed,
            todayConfirmedAt: now,
            clearSnoozedUntil: true,
          ),
        );
      });

  /// Elder taps "Remind me later" on E4. Snoozing does not move the 60-minute
  /// missed-dose deadline, so an already-missed dose keeps its missed status.
  Future<void> snoozeMedication(
    String medicationId, {
    Duration duration = GranPalDemoConstants.medicationSnoozeDuration,
  }) => _updateUnconfirmedDose(medicationId, (medication, now) {
    final keepMissed = medication.isMissedAt(now);
    return _database.upsertMedication(
      medication.copyWith(
        todayStatus: keepMissed
            ? MedicationStatus.missed
            : MedicationStatus.pending,
        snoozedUntil: now.add(duration),
      ),
    );
  });

  /// Demo Controls action: immediately marks the next pending or upcoming dose
  /// as missed so the evaluator does not need to wait 60 minutes.
  Future<({Medication medication, AlertEvent? alert})?> missNextDose() async {
    await refreshForNewDay();
    final candidates = activeMedications.where(
      (medication) =>
          medication.todayStatus == MedicationStatus.pending ||
          medication.todayStatus == MedicationStatus.upcoming,
    );
    final target =
        candidates
            .where(
              (medication) =>
                  medication.todayStatus == MedicationStatus.pending,
            )
            .firstOrNull ??
        candidates.firstOrNull;
    if (target == null) return null;

    final now = _clock();
    final updated = target.copyWith(
      todayStatus: MedicationStatus.missed,
      clearSnoozedUntil: true,
    );
    await _database.upsertMedication(updated);

    AlertEvent? createdAlert;
    if (_settings.missedMedicationAlertsEnabled) {
      final alertId = 'alert_missed_${target.id}_${medicationDayKey(now)}';
      if (!_alerts.any((alert) => alert.id == alertId)) {
        createdAlert = _missedMedicationAlert(
          id: alertId,
          medication: target,
          elderName: activeElder.name,
          timestamp: now,
        );
        await _database.upsertAlert(createdAlert);
      }
    }

    await _reload();
    return (medication: updated, alert: createdAlert);
  }

  Future<void> _updateUnconfirmedDose(
    String medicationId,
    Future<void> Function(Medication, DateTime) save,
  ) async {
    if (!_doseActionsInProgress.add(medicationId)) return;
    try {
      await refreshForNewDay();
      final medication = unconfirmedMedications
          .where((medication) => medication.id == medicationId)
          .firstOrNull;
      if (medication == null) return;
      await save(medication, _clock());
      await _reload();
    } finally {
      _doseActionsInProgress.remove(medicationId);
    }
  }

  /// Caregiver taps "Use 14:30" on C3a (F14).
  Future<void> acceptReminderSuggestion(
    ReminderTimeSuggestion suggestion,
  ) async {
    final med = _medications
        .where((m) => m.id == suggestion.medicationId)
        .firstOrNull;
    if (med == null) return;

    final updated = med.copyWith(
      nextDayScheduledHour: suggestion.suggestedHour,
      nextDayScheduledMinute: suggestion.suggestedMinute,
      nextDayScheduleEffectiveDay: medicationDayKey(_clock(), daysAhead: 1),
      suggestionDecision: ReminderSuggestionDecision.accepted,
      suggestionDecisionDay: medicationDayKey(_clock()),
    );
    await _database.upsertMedication(updated);
    await _reload();
  }

  /// Caregiver taps "Keep 14:00" on C3a (F14).
  Future<void> dismissReminderSuggestion(String medicationId) async {
    final med = _medications.where((m) => m.id == medicationId).firstOrNull;
    if (med == null) return;

    final updated = med.copyWith(
      clearNextDaySchedule: true,
      suggestionDecision: ReminderSuggestionDecision.keptOriginal,
      suggestionDecisionDay: medicationDayKey(_clock()),
    );
    await _database.upsertMedication(updated);
    await _reload();
  }

  // ---------------------------------------------------------------------------
  // Safety Checks, SOS, and Alerts (E2, E5, E5a, C5, C10, T7.1)
  // ---------------------------------------------------------------------------

  /// Elder triggers SOS (E1 2s hold, E2 "I need help", or E3 "Send SOS").
  /// If an emergency is already open, returns it instead of adding another.
  /// Passing [alertId] makes cross-isolate fall escalation idempotent.
  /// Passing [viaVoice] gives voice-assistant SOS its own C5 explanation.
  Future<AlertEvent> triggerSos({
    AlertType type = AlertType.sosSent,
    DeliveryStatus initialStatus = DeliveryStatus.sending,
    String? alertId,
    bool viaVoice = false,
  }) async {
    // One emergency at a time: a fall or a second SOS while an alert is
    // still open returns that alert, so cancelling it clears everything.
    if (activeEmergencyAlert case final open?) return open;

    final elder = activeElder;
    final now = _clock();
    final deliveries = activeElderCaregivers
        .where((c) => !c.isPendingInvitation)
        .map(
          (c) => AlertDeliveryReceipt(
            caregiverId: c.id,
            caregiverName: c.name,
            caregiverInitial: c.initial,
            relationship: c.relationship,
            status: initialStatus,
          ),
        )
        .toList();

    final isFallNoResponse = type == AlertType.possibleFallNoResponse;
    final isHelpRequested = type == AlertType.helpRequested;
    final alert = AlertEvent(
      id: alertId ?? _nextId('alert'),
      elderId: elder.id,
      type: type,
      tone: AlertTone.danger,
      title: '${elder.name} needs help',
      subtitle: switch (type) {
        AlertType.possibleFallNoResponse => 'No answer to the safety check',
        AlertType.helpRequested => '${elder.name} asked for help',
        _ =>
          viaVoice
              ? 'Emergency SOS sent by voice'
              : 'Emergency SOS sent by ${elder.name}',
      },
      // Fixed explanations of the Figma Alert Banner variants (93:550), plus
      // a distinct explanation for voice-triggered SOS (Stage 9/11).
      detailText: isFallNoResponse
          ? 'No answer to the safety check within 20 seconds.'
          : isHelpRequested
          ? 'Answered “I need help” after a possible fall.'
          : viaVoice
          ? 'Asked for help through the voice assistant.'
          : 'Held the SOS button for 2 seconds.',
      timestamp: now,
      location: _sharedLocation(elder),
      isActive: true,
      deliveries: deliveries,
    );
    await _database.upsertAlert(alert);
    await _reload();
    return alert;
  }

  /// Advances delivery receipts on E5 (Sending -> Delivered -> Seen). A
  /// receipt never moves back, so a late Delivered from the simulator cannot
  /// undo a Seen that Maria has already given.
  Future<void> updateAlertDeliveries(
    String alertId,
    List<AlertDeliveryReceipt> deliveries,
  ) async {
    final alert = _alerts.where((a) => a.id == alertId).firstOrNull;
    if (alert == null || !alert.isActive) return;
    final merged = [
      for (final receipt in deliveries)
        _furthest(
          receipt,
          alert.deliveries
              .where((saved) => saved.caregiverId == receipt.caregiverId)
              .firstOrNull,
        ),
    ];
    await _database.upsertAlert(alert.copyWith(deliveries: merged));
    await _reload();
  }

  /// The caregiver using this phone (Maria) has opened the alert (C5): her
  /// receipt on Grandpa's SOS sent screen turns Seen. Only open alerts have
  /// receipts that still matter; other caregivers keep their status.
  Future<void> markAlertSeen(String alertId) async {
    final alert = _alerts.where((a) => a.id == alertId).firstOrNull;
    final me = activeElderCaregivers.where((c) => c.isCurrentUser).firstOrNull;
    if (alert == null || !alert.isActive || me == null) return;
    final receipts = alert.deliveries;
    if (!receipts.any(
      (r) => r.caregiverId == me.id && r.status != DeliveryStatus.seen,
    )) {
      return;
    }
    await updateAlertDeliveries(alertId, [
      for (final receipt in receipts)
        receipt.caregiverId == me.id
            ? receipt.copyWith(status: DeliveryStatus.seen)
            : receipt,
    ]);
  }

  static AlertDeliveryReceipt _furthest(
    AlertDeliveryReceipt next,
    AlertDeliveryReceipt? saved,
  ) => saved != null && saved.status.index > next.status.index
      ? next.copyWith(status: saved.status)
      : next;

  /// Elder confirms 'Yes, I’m fine' on E5a -> closes active SOS and logs cancellation.
  Future<void> cancelActiveSos({String? alertId}) async {
    final active = alertId == null
        ? activeEmergencyAlert
        : _alerts.where((alert) => alert.id == alertId).firstOrNull;
    if (active == null || !active.isActive) return;

    await _database.upsertAlert(
      active.copyWith(
        type: active.type == AlertType.sosSent
            ? AlertType.sosCancelled
            : AlertType.fallCancelled,
        tone: AlertTone.neutral,
        title: 'False alarm',
        subtitle: '${activeElder.name} said he was fine',
        isActive: false,
      ),
    );
    await _reload();
  }

  /// Elder answers 'I’m OK' on E2 fall safety check.
  /// Passing [alertId] makes cross-isolate banner resolution idempotent.
  Future<AlertEvent> recordFallCheckOk({String? alertId}) async {
    final elder = activeElder;
    final alert = AlertEvent(
      id: alertId ?? _nextId('alert'),
      elderId: elder.id,
      type: AlertType.possibleFallOk,
      tone: AlertTone.success,
      title: '${elder.name} is OK',
      subtitle: 'He answered “I’m OK”',
      timestamp: _clock(),
      location: _sharedLocation(elder),
      isActive: false,
    );
    await _database.upsertAlert(alert);
    await _reload();
    return alert;
  }

  /// The location an alert may carry: none while the elder's location
  /// sharing is off, so E1's "Your location is private" holds for alerts too.
  LocationSnapshot? _sharedLocation(Person elder) =>
      elder.isLocationSharingEnabled ? elder.lastKnownLocation : null;

  /// Caregiver acknowledges / dismisses an active emergency alert banner (C5).
  Future<void> acknowledgeAlert(String alertId) async {
    final alert = _alerts.where((a) => a.id == alertId).firstOrNull;
    if (alert == null) return;
    await _database.upsertAlert(alert.copyWith(isActive: false));
    await _reload();
  }

  // ---------------------------------------------------------------------------
  // Location (C1, C2, T7.2)
  // ---------------------------------------------------------------------------

  Future<void> updateActiveElderLocation(LocationSnapshot location) async {
    final updated = activeElder.copyWith(lastKnownLocation: location);
    await _database.upsertPerson(updated);
    await _reload();
  }

  // ---------------------------------------------------------------------------
  // Settings (C8 Grandpa's settings, C9 Notifications)
  // ---------------------------------------------------------------------------

  Future<void> updateElderSettings({
    bool? voicePromptsEnabled,
    bool? vibrationEnabled,
  }) async {
    final updated = _settings.copyWith(
      voicePromptsEnabled: voicePromptsEnabled,
      vibrationEnabled: vibrationEnabled,
    );
    await _database.saveSettings(updated);
    await _reload();
  }

  Future<void> updateNotificationSettings({
    bool? missedMedicationAlertsEnabled,
    bool? reminderSuggestionsEnabled,
  }) async {
    final updated = _settings.copyWith(
      missedMedicationAlertsEnabled: missedMedicationAlertsEnabled,
      reminderSuggestionsEnabled: reminderSuggestionsEnabled,
    );
    await _database.saveSettings(updated);
    await _reload();
  }
}
