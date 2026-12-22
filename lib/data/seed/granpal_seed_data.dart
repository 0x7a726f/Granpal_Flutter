import '../models/medication_day.dart';
import '../models/models.dart';

/// Static demo copy, durations, and sample inputs matching the Phase 2 Figma
/// prototype (E1–E5a, C1–C10).
abstract final class GranPalDemoConstants {
  static const String emergencyNumber = '112';

  /// Fixed "date added" (YYYYMMDD) of the demo medications.
  static const int seedMedicationAddedDay = 20261201;

  /// E1: "Hold 2 seconds" before SOS dispatches.
  static const Duration sosHoldDuration = Duration(seconds: 2);

  /// E2 / C5: 20-second safety check countdown before auto-alerting caregivers.
  static const Duration fallCheckCountdown = Duration(seconds: 20);

  /// E4: "Remind me later" snooze interval.
  static const Duration medicationSnoozeDuration = Duration(minutes: 15);

  /// Missed-dose rule (plan.md): unconfirmed doses turn missed 60 minutes
  /// after their scheduled time; "Remind me later" does not move this.
  static const Duration missedDoseGracePeriod = Duration(minutes: 60);

  /// Default active older adult ID in the demo.
  static const String defaultElderId = 'grandpa';

  /// C4 prefill / sample example shown in the prototype.
  static const SampleMedicationInput sampleMedicationInput =
      SampleMedicationInput(
        name: 'Calcium',
        dosage: '1 tablet',
        hour: 14,
        minute: 0,
        frequency: MedicationFrequency.daily,
      );

  /// C1b form hints.
  static const String addPersonNameHint = 'e.g. Sofia';
  static const String addPersonRelationshipHint = 'e.g. Grandmother';

  /// C7a form hints.
  static const String inviteCaregiverNameHint = 'Enter their name';
  static const String inviteCaregiverRelationshipHint = 'e.g. Granddaughter';

  /// C1c & C7b snackbar copy (only snackbar used in the app per Phase 2 rules).
  static const String invitationLinkCopiedMessage =
      'Invitation link copied to clipboard';

  /// E3 Voice assistant hint phrases.
  static const List<VoicePromptOption> voiceAssistantOptions = [
    VoicePromptOption(
      phrase: 'Call my daughter',
      action: VoiceCommandAction.callFamily,
    ),
    VoicePromptOption(
      phrase: 'Send a help alert',
      action: VoiceCommandAction.sendSos,
    ),
    VoicePromptOption(phrase: 'I’m fine', action: VoiceCommandAction.confirmOk),
  ];

  /// E2 Potential fall safety check simulated voice replies.
  static const List<VoicePromptOption> fallCheckVoiceReplies = [
    VoicePromptOption(phrase: 'I’m OK', action: VoiceCommandAction.confirmOk),
    VoicePromptOption(phrase: 'Help', action: VoiceCommandAction.sendSos),
  ];

  /// E4 Medication reminder simulated voice replies.
  static const List<VoicePromptOption> medicationVoiceReplies = [
    VoicePromptOption(
      phrase: 'I’ve taken it',
      action: VoiceCommandAction.confirmMedicationTaken,
    ),
    VoicePromptOption(
      phrase: 'Later',
      action: VoiceCommandAction.snoozeMedication,
    ),
  ];

  /// Builds a fictional shareable invitation URL for C1b/C1c and C7a/C7b.
  static String buildInvitationLink(String personName) {
    final slug = personName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final token = slug.isEmpty ? 'family' : slug;
    return 'https://granpal.app/invite/$token';
  }
}

/// Complete snapshot of seeded fictional demo records for first launch and
/// Demo Controls reset (D5 / T5.2).
class GranPalSeedBundle {
  const GranPalSeedBundle({
    required this.people,
    required this.caregivers,
    required this.medications,
    required this.doseConfirmations,
    required this.alerts,
    required this.settings,
  });

  final List<Person> people;
  final List<Caregiver> caregivers;
  final List<Medication> medications;
  final List<DoseConfirmation> doseConfirmations;
  final List<AlertEvent> alerts;
  final AppSettings settings;
}

/// Deterministic factory for ALL GranPal demo data (F1–F14, S0, E1–E5a, C1–C10).
///
/// Timestamps are generated relative to [referenceTime] so labels such as
/// `"Updated 2 min ago"`, `"TODAY"`, `"YESTERDAY"`, `"MONDAY"`, and the
/// 6-day Vitamin D late-confirmation history remain fresh on any grading date.
abstract final class GranPalSeedData {
  static GranPalSeedBundle build({DateTime? referenceTime}) {
    final now = referenceTime ?? DateTime.now();
    final today = _calendarDay(now);
    final yesterday = _calendarDay(today, offset: -1);
    final earlierMonday = _mostRecentMondayBefore(yesterday);
    final morningConfirmation = _atTime(today, 8, 4);
    final morningWasConfirmed = !morningConfirmation.isAfter(now);
    final prototypeFallTime = _atTime(today, 12, 31);
    final fallTime = prototypeFallTime.isAfter(now) ? now : prototypeFallTime;

    final syntagmaLocation = LocationSnapshot(
      label: 'Near Syntagma, Athens',
      latitude: 37.9755,
      longitude: 23.7348,
      updatedAt: now.subtract(const Duration(minutes: 2)),
    );

    // Older adults (C1a: Grandpa active; Grandma & Aunt Eleni unavailable).
    final people = <Person>[
      Person(
        id: 'grandpa',
        name: 'Grandpa',
        relationship: 'Grandfather',
        phoneNumber: '+30 210 555 0101',
        isAvailable: true,
        isLocationSharingEnabled: true,
        lastKnownLocation: syntagmaLocation,
      ),
      const Person(
        id: 'grandma',
        name: 'Grandma',
        relationship: 'Grandmother',
        isAvailable: false,
        availabilityNote: 'Unavailable',
        isLocationSharingEnabled: false,
      ),
      const Person(
        id: 'aunt_eleni',
        name: 'Aunt Eleni',
        relationship: 'Aunt',
        isAvailable: false,
        availabilityNote: 'Unavailable',
        isLocationSharingEnabled: false,
      ),
    ];

    // Connected caregivers for Grandpa (C7, E1, E5, E5a).
    final caregivers = <Caregiver>[
      const Caregiver(
        id: 'caregiver_maria',
        elderId: 'grandpa',
        name: 'Maria',
        relationship: 'Daughter',
        roleLabel: 'Caregiver',
        phoneNumber: '+30 210 555 0102',
        isCurrentUser: true,
      ),
      const Caregiver(
        id: 'caregiver_nikos',
        elderId: 'grandpa',
        name: 'Nikos',
        relationship: 'Son',
        roleLabel: 'Caregiver',
        phoneNumber: '+30 210 555 0103',
        isCurrentUser: false,
      ),
    ];

    // Today's medications for Grandpa (C3, E1, E4).
    final medications = <Medication>[
      Medication(
        id: 'med_morning',
        elderId: 'grandpa',
        name: 'Morning medication',
        dosage: '1 tablet',
        scheduledHour: 8,
        scheduledMinute: 0,
        frequency: MedicationFrequency.daily,
        addedDay: GranPalDemoConstants.seedMedicationAddedDay,
        todayStatus: morningWasConfirmed
            ? MedicationStatus.confirmed
            : doseStatusAtStartOfDay(now, 8, 0),
        todayConfirmedAt: morningWasConfirmed ? morningConfirmation : null,
      ),
      Medication(
        id: 'med_vitamin_d',
        elderId: 'grandpa',
        name: 'Vitamin D',
        dosage: '1 tablet',
        scheduledHour: 14,
        scheduledMinute: 0,
        frequency: MedicationFrequency.daily,
        addedDay: GranPalDemoConstants.seedMedicationAddedDay,
        todayStatus: doseStatusAtStartOfDay(now, 14, 0),
      ),
      Medication(
        id: 'med_evening',
        elderId: 'grandpa',
        name: 'Evening medication',
        dosage: '1 tablet',
        scheduledHour: 20,
        scheduledMinute: 0,
        frequency: MedicationFrequency.daily,
        addedDay: GranPalDemoConstants.seedMedicationAddedDay,
        todayStatus: doseStatusAtStartOfDay(now, 20, 0),
      ),
    ];

    // Historical confirmations over the past 6 days (+ today's morning dose).
    // Vitamin D was consistently confirmed around 14:30 (+28 to +32 min late),
    // which triggers F14's "Move Vitamin D to 14:30?" suggestion automatically.
    final vitaminDMinutes = [28, 31, 30, 29, 32, 30];
    final morningMinutes = [2, 5, 1, 4, 3, 2];
    final eveningMinutes = [3, 5, 2, 4, 6];

    final doseConfirmations = <DoseConfirmation>[
      // Today's confirmed morning dose
      if (morningWasConfirmed)
        DoseConfirmation(
          id: 'conf_morning_d0',
          medicationId: 'med_morning',
          elderId: 'grandpa',
          scheduledHour: 8,
          scheduledMinute: 0,
          recordedAt: morningConfirmation,
        ),
      // Past 6 days of Morning medication (on time -> no F14 suggestion)
      for (var dayOffset = 1; dayOffset <= 6; dayOffset++)
        DoseConfirmation(
          id: 'conf_morning_d$dayOffset',
          medicationId: 'med_morning',
          elderId: 'grandpa',
          scheduledHour: 8,
          scheduledMinute: 0,
          recordedAt: _atTime(
            _calendarDay(today, offset: -dayOffset),
            8,
            morningMinutes[dayOffset - 1],
          ),
        ),
      // Past 6 days of Vitamin D (~14:30 -> triggers F14 suggestion to 14:30)
      for (var dayOffset = 1; dayOffset <= 6; dayOffset++)
        DoseConfirmation(
          id: 'conf_vitamind_d$dayOffset',
          medicationId: 'med_vitamin_d',
          elderId: 'grandpa',
          scheduledHour: 14,
          scheduledMinute: 0,
          recordedAt: _atTime(
            _calendarDay(today, offset: -dayOffset),
            14,
            vitaminDMinutes[dayOffset - 1],
          ),
        ),
      // Yesterday's missed evening medication (matches C10 alert history)
      DoseConfirmation(
        id: 'conf_evening_d1_missed',
        medicationId: 'med_evening',
        elderId: 'grandpa',
        scheduledHour: 20,
        scheduledMinute: 0,
        recordedAt: _atTime(yesterday, 20, 0),
        wasMissed: true,
      ),
      // Prior 5 days of Evening medication (on time)
      for (var dayOffset = 2; dayOffset <= 6; dayOffset++)
        DoseConfirmation(
          id: 'conf_evening_d$dayOffset',
          medicationId: 'med_evening',
          elderId: 'grandpa',
          scheduledHour: 20,
          scheduledMinute: 0,
          recordedAt: _atTime(
            _calendarDay(today, offset: -dayOffset),
            20,
            eveningMinutes[dayOffset - 2],
          ),
        ),
    ];

    // Alert history matching C10 ("Alerts") and C5 ("Emergency alert").
    final alerts = <AlertEvent>[
      AlertEvent(
        id: 'alert_today_fall',
        elderId: 'grandpa',
        type: AlertType.possibleFallNoResponse,
        tone: AlertTone.danger,
        title: 'Grandpa needs help',
        subtitle: 'No answer to the safety check',
        detailText: 'No answer to the safety check within 20 seconds.',
        timestamp: fallTime,
        // The place saved with the fall, read 2 minutes before it: Figma's
        // C5 (243:1081), seen right after the 12:31 fall, says "Updated
        // 2 min ago". Opened later in the day it says how old that place
        // really is ("Updated 5 hr ago" at 17:31), not Grandpa's live one.
        location: syntagmaLocation.copyWith(
          updatedAt: fallTime.subtract(const Duration(minutes: 2)),
        ),
        isActive: false,
        deliveries: const [
          AlertDeliveryReceipt(
            caregiverId: 'caregiver_maria',
            caregiverName: 'Maria',
            caregiverInitial: 'M',
            relationship: 'Daughter',
            status: DeliveryStatus.seen,
          ),
          AlertDeliveryReceipt(
            caregiverId: 'caregiver_nikos',
            caregiverName: 'Nikos',
            caregiverInitial: 'N',
            relationship: 'Son',
            status: DeliveryStatus.delivered,
          ),
        ],
      ),
      AlertEvent(
        id: 'alert_yesterday_missed_med',
        elderId: 'grandpa',
        type: AlertType.missedMedication,
        tone: AlertTone.warning,
        title: 'Evening medication',
        subtitle: 'Not confirmed by Grandpa',
        timestamp: _atTime(yesterday, 20, 0),
      ),
      AlertEvent(
        id: 'alert_yesterday_sos_cancelled',
        elderId: 'grandpa',
        type: AlertType.sosCancelled,
        tone: AlertTone.neutral,
        title: 'False alarm',
        subtitle: 'Grandpa said he was fine',
        timestamp: _atTime(yesterday, 18, 42),
      ),
      AlertEvent(
        id: 'alert_earlier_fall_ok',
        elderId: 'grandpa',
        type: AlertType.possibleFallOk,
        tone: AlertTone.success,
        title: 'Grandpa is OK',
        subtitle: 'He answered “I’m OK”',
        timestamp: _atTime(earlierMonday, 10, 15),
      ),
    ];

    const settings = AppSettings(
      selectedRole: null,
      selectedElderId: GranPalDemoConstants.defaultElderId,
      voicePromptsEnabled: true,
      vibrationEnabled: true,
      missedMedicationAlertsEnabled: true,
      reminderSuggestionsEnabled: true,
    );

    return GranPalSeedBundle(
      people: people,
      caregivers: caregivers,
      medications: medications,
      doseConfirmations: doseConfirmations,
      alerts: alerts,
      settings: settings,
    );
  }

  static DateTime _calendarDay(DateTime date, {int offset = 0}) => date.isUtc
      ? DateTime.utc(date.year, date.month, date.day + offset)
      : DateTime(date.year, date.month, date.day + offset);

  static DateTime _atTime(DateTime day, int hour, int minute) => day.isUtc
      ? DateTime.utc(day.year, day.month, day.day, hour, minute)
      : DateTime(day.year, day.month, day.day, hour, minute);

  /// Returns the most recent Monday strictly before [beforeDay], so the
  /// seeded "MONDAY" alert always groups cleanly after "TODAY" and "YESTERDAY".
  static DateTime _mostRecentMondayBefore(DateTime beforeDay) {
    var candidate = _calendarDay(beforeDay, offset: -1);
    while (candidate.weekday != DateTime.monday) {
      candidate = _calendarDay(candidate, offset: -1);
    }
    return candidate;
  }
}
