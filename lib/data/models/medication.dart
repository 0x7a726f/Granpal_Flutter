/// Medication schedule frequency options (matching Figma Frequency Selector).
enum MedicationFrequency {
  daily('daily', 'Daily'),
  weekly('weekly', 'Weekly');

  const MedicationFrequency(this.storageKey, this.label);

  final String storageKey;
  final String label;

  static MedicationFrequency fromStorageKey(String value) {
    for (final freq in MedicationFrequency.values) {
      if (freq.storageKey == value) return freq;
    }
    return MedicationFrequency.daily;
  }
}

/// Today's dose status shown on C1, C3, and E4.
enum MedicationStatus {
  confirmed('confirmed', 'Confirmed'),
  pending('pending', 'Pending · waiting for Grandpa'),
  upcoming('upcoming', 'Upcoming'),
  missed('missed', 'Not confirmed by Grandpa');

  const MedicationStatus(this.storageKey, this.defaultLabel);

  final String storageKey;
  final String defaultLabel;

  String labelFor(String elderName) => switch (this) {
    MedicationStatus.confirmed => 'Confirmed',
    MedicationStatus.pending => 'Pending · waiting for $elderName',
    MedicationStatus.upcoming => 'Upcoming',
    MedicationStatus.missed => 'Not confirmed by $elderName',
  };

  static MedicationStatus fromStorageKey(String value) {
    for (final status in MedicationStatus.values) {
      if (status.storageKey == value) return status;
    }
    return MedicationStatus.upcoming;
  }
}

/// Caregiver decision state on an F14 adaptive reminder time suggestion (C3, C3a).
enum ReminderSuggestionDecision {
  none('none'),
  accepted('accepted'),
  keptOriginal('kept_original');

  const ReminderSuggestionDecision(this.storageKey);

  final String storageKey;

  static ReminderSuggestionDecision fromStorageKey(String? value) {
    for (final decision in ReminderSuggestionDecision.values) {
      if (decision.storageKey == value) return decision;
    }
    return ReminderSuggestionDecision.none;
  }
}

/// Time as GranPal says it aloud ("8 o’clock in the evening", "2:30 in the
/// afternoon"). Android would read "20:00" as "twenty hundred".
String spokenTime(int hour, int minute) {
  if (minute == 0 && hour == 0) return 'midnight';
  if (minute == 0 && hour == 12) return 'noon';
  final hour12 = hour % 12 == 0 ? 12 : hour % 12;
  final time = minute == 0
      ? '$hour12 o’clock'
      : '$hour12:${minute.toString().padLeft(2, '0')}';
  final partOfDay = switch (hour) {
    < 5 => 'at night',
    < 12 => 'in the morning',
    < 18 => 'in the afternoon',
    < 21 => 'in the evening',
    _ => 'at night',
  };
  return '$time $partOfDay';
}

/// Formats an hour/minute pair as 24-hour `HH:mm` (e.g. `08:00`, `14:30`).
String formatTime24h(int hour, int minute) {
  final hh = hour.toString().padLeft(2, '0');
  final mm = minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

/// Prescribed medication item shared across caregiver (C1, C3, C4) and
/// elder (E1, E4) screens.
class Medication {
  const Medication({
    required this.id,
    required this.elderId,
    required this.name,
    required this.dosage,
    required this.scheduledHour,
    required this.scheduledMinute,
    this.frequency = MedicationFrequency.daily,
    this.todayStatus = MedicationStatus.upcoming,
    this.todayConfirmedAt,
    this.nextDayScheduledHour,
    this.nextDayScheduledMinute,
    this.nextDayScheduleEffectiveDay,
    this.suggestionDecision = ReminderSuggestionDecision.none,
    this.suggestionDecisionDay,
    this.snoozedUntil,
    this.addedDay,
  });

  final String id;
  final String elderId;
  final String name;
  final String dosage;
  final int scheduledHour;
  final int scheduledMinute;
  final MedicationFrequency frequency;
  final MedicationStatus todayStatus;
  final DateTime? todayConfirmedAt;

  /// Populated when the caregiver accepts an F14 suggestion (C3a -> "From tomorrow: 14:30").
  final int? nextDayScheduledHour;
  final int? nextDayScheduledMinute;

  /// Local calendar day (YYYYMMDD) on which the accepted time becomes active.
  final int? nextDayScheduleEffectiveDay;

  /// Tracks whether the caregiver accepted or dismissed an F14 suggestion.
  final ReminderSuggestionDecision suggestionDecision;

  /// Local day (YYYYMMDD) the caregiver last answered a suggestion on C3a.
  /// The C3 note ("From tomorrow: 14:30" / "Reminder stays at 14:00") shows
  /// on that day only, and a later suggestion counts only confirmations
  /// from the days after it.
  final int? suggestionDecisionDay;

  /// Set when the older adult taps "Remind me later" on E4.
  final DateTime? snoozedUntil;

  /// Local day (YYYYMMDD) the medication was added. A Weekly medication
  /// repeats on this weekday (decision of 9 Dec). `null` only for rows saved
  /// before this field existed; the database upgrade fills it in.
  final int? addedDay;

  /// Scheduled time formatted as `HH:mm` (e.g. `"14:00"`).
  String get formattedTime => formatTime24h(scheduledHour, scheduledMinute);

  /// Minutes since midnight, useful for sorting Today's schedule chronologically.
  int get scheduledTotalMinutes => scheduledHour * 60 + scheduledMinute;

  /// True when this medication has a dose on [date]: every day for Daily,
  /// and every 7 days from [addedDay] for Weekly.
  bool isScheduledOn(DateTime date) {
    final added = addedDay;
    if (frequency == MedicationFrequency.daily || added == null) return true;
    final start = DateTime.utc(added ~/ 10000, added ~/ 100 % 100, added % 100);
    final day = DateTime.utc(date.year, date.month, date.day);
    final days = day.difference(start).inDays;
    return days >= 0 && days % 7 == 0;
  }

  /// Weekday name of a Weekly medication, such as "Thursday".
  String? get weeklyDayName {
    final added = addedDay;
    if (frequency != MedicationFrequency.weekly || added == null) return null;
    final start = DateTime.utc(added ~/ 10000, added ~/ 100 % 100, added % 100);
    return const [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ][start.weekday - 1];
  }

  /// True once today's dose time has come (or it is already Pending/Missed).
  /// Before that, E4 lets Grandpa confirm early but does not snooze.
  bool isDueAt(DateTime now) =>
      todayStatus == MedicationStatus.pending ||
      todayStatus == MedicationStatus.missed ||
      now.hour * 60 + now.minute >= scheduledTotalMinutes;

  /// True once 60 minutes have passed since today's scheduled time without a
  /// confirmation (or it was explicitly marked missed).
  bool isMissedAt(DateTime now, {int graceMinutes = 60}) =>
      todayStatus != MedicationStatus.confirmed &&
      (todayStatus == MedicationStatus.missed ||
          now.hour * 60 + now.minute >= scheduledTotalMinutes + graceMinutes);

  /// Optional second line shown on C3 after resolving an F14 suggestion.
  String? get suggestionOutcomeNote {
    if (suggestionDecision == ReminderSuggestionDecision.accepted &&
        nextDayScheduledHour != null &&
        nextDayScheduledMinute != null) {
      return 'From tomorrow: ${formatTime24h(nextDayScheduledHour!, nextDayScheduledMinute!)}';
    }
    if (suggestionDecision == ReminderSuggestionDecision.keptOriginal) {
      return 'Reminder stays at $formattedTime';
    }
    return null;
  }

  /// Dose and frequency on C1 and C3 (`"1 tablet · Daily"`). A Weekly
  /// medication also names its day (`"1 tablet · Weekly on Thursday"`).
  String get dosageAndFrequency => switch (weeklyDayName) {
    final day? => '$dosage · ${frequency.label} on $day',
    null => '$dosage · ${frequency.label}',
  };

  Medication copyWith({
    String? id,
    String? elderId,
    String? name,
    String? dosage,
    int? scheduledHour,
    int? scheduledMinute,
    MedicationFrequency? frequency,
    MedicationStatus? todayStatus,
    DateTime? todayConfirmedAt,
    bool clearTodayConfirmedAt = false,
    int? nextDayScheduledHour,
    int? nextDayScheduledMinute,
    int? nextDayScheduleEffectiveDay,
    bool clearNextDaySchedule = false,
    ReminderSuggestionDecision? suggestionDecision,
    int? suggestionDecisionDay,
    DateTime? snoozedUntil,
    bool clearSnoozedUntil = false,
    int? addedDay,
  }) {
    return Medication(
      id: id ?? this.id,
      elderId: elderId ?? this.elderId,
      name: name ?? this.name,
      dosage: dosage ?? this.dosage,
      scheduledHour: scheduledHour ?? this.scheduledHour,
      scheduledMinute: scheduledMinute ?? this.scheduledMinute,
      frequency: frequency ?? this.frequency,
      todayStatus: todayStatus ?? this.todayStatus,
      todayConfirmedAt: clearTodayConfirmedAt
          ? null
          : (todayConfirmedAt ?? this.todayConfirmedAt),
      nextDayScheduledHour: clearNextDaySchedule
          ? null
          : (nextDayScheduledHour ?? this.nextDayScheduledHour),
      nextDayScheduledMinute: clearNextDaySchedule
          ? null
          : (nextDayScheduledMinute ?? this.nextDayScheduledMinute),
      nextDayScheduleEffectiveDay: clearNextDaySchedule
          ? null
          : (nextDayScheduleEffectiveDay ?? this.nextDayScheduleEffectiveDay),
      suggestionDecision: suggestionDecision ?? this.suggestionDecision,
      suggestionDecisionDay:
          suggestionDecisionDay ?? this.suggestionDecisionDay,
      snoozedUntil: clearSnoozedUntil
          ? null
          : (snoozedUntil ?? this.snoozedUntil),
      addedDay: addedDay ?? this.addedDay,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'elder_id': elderId,
    'name': name,
    'dosage': dosage,
    'scheduled_hour': scheduledHour,
    'scheduled_minute': scheduledMinute,
    'frequency': frequency.storageKey,
    'today_status': todayStatus.storageKey,
    'today_confirmed_at': todayConfirmedAt?.toIso8601String(),
    'next_day_scheduled_hour': nextDayScheduledHour,
    'next_day_scheduled_minute': nextDayScheduledMinute,
    'next_day_schedule_effective_day': nextDayScheduleEffectiveDay,
    'suggestion_decision': suggestionDecision.storageKey,
    'suggestion_decision_day': suggestionDecisionDay,
    'snoozed_until': snoozedUntil?.toIso8601String(),
    'added_day': addedDay,
  };

  factory Medication.fromMap(Map<String, Object?> map) {
    return Medication(
      id: map['id']! as String,
      elderId: map['elder_id']! as String,
      name: map['name']! as String,
      dosage: map['dosage']! as String,
      scheduledHour: map['scheduled_hour']! as int,
      scheduledMinute: map['scheduled_minute']! as int,
      frequency: MedicationFrequency.fromStorageKey(
        map['frequency']! as String,
      ),
      todayStatus: MedicationStatus.fromStorageKey(
        map['today_status']! as String,
      ),
      todayConfirmedAt: map['today_confirmed_at'] != null
          ? DateTime.parse(map['today_confirmed_at']! as String)
          : null,
      nextDayScheduledHour: map['next_day_scheduled_hour'] as int?,
      nextDayScheduledMinute: map['next_day_scheduled_minute'] as int?,
      nextDayScheduleEffectiveDay:
          map['next_day_schedule_effective_day'] as int?,
      suggestionDecision: ReminderSuggestionDecision.fromStorageKey(
        map['suggestion_decision'] as String?,
      ),
      suggestionDecisionDay: map['suggestion_decision_day'] as int?,
      snoozedUntil: map['snoozed_until'] != null
          ? DateTime.parse(map['snoozed_until']! as String)
          : null,
      addedDay: map['added_day'] as int?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Medication &&
          id == other.id &&
          elderId == other.elderId &&
          name == other.name &&
          dosage == other.dosage &&
          scheduledHour == other.scheduledHour &&
          scheduledMinute == other.scheduledMinute &&
          frequency == other.frequency &&
          todayStatus == other.todayStatus &&
          todayConfirmedAt == other.todayConfirmedAt &&
          nextDayScheduledHour == other.nextDayScheduledHour &&
          nextDayScheduledMinute == other.nextDayScheduledMinute &&
          nextDayScheduleEffectiveDay == other.nextDayScheduleEffectiveDay &&
          suggestionDecision == other.suggestionDecision &&
          suggestionDecisionDay == other.suggestionDecisionDay &&
          snoozedUntil == other.snoozedUntil &&
          addedDay == other.addedDay;

  @override
  int get hashCode => Object.hash(
    id,
    elderId,
    name,
    dosage,
    scheduledHour,
    scheduledMinute,
    frequency,
    todayStatus,
    todayConfirmedAt,
    nextDayScheduledHour,
    nextDayScheduledMinute,
    nextDayScheduleEffectiveDay,
    suggestionDecision,
    suggestionDecisionDay,
    snoozedUntil,
    addedDay,
  );

  @override
  String toString() =>
      'Medication($id, $name, $formattedTime, ${todayStatus.storageKey})';
}

/// Historical confirmation log entry used by F14 adaptive reminder timing.
class DoseConfirmation {
  const DoseConfirmation({
    required this.id,
    required this.medicationId,
    required this.elderId,
    required this.scheduledHour,
    required this.scheduledMinute,
    required this.recordedAt,
    this.wasMissed = false,
  });

  final String id;
  final String medicationId;
  final String elderId;
  final int scheduledHour;
  final int scheduledMinute;

  /// Actual confirmation timestamp (or scheduled timestamp when [wasMissed]).
  final DateTime recordedAt;

  /// True when the dose was not confirmed.
  final bool wasMissed;

  /// Confirmation offset in minutes relative to scheduled time on that date.
  int get delayMinutes {
    final scheduledMinutes = scheduledHour * 60 + scheduledMinute;
    final actual = recordedAt.toLocal();
    final actualMinutes = actual.hour * 60 + actual.minute;
    return actualMinutes - scheduledMinutes;
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'medication_id': medicationId,
    'elder_id': elderId,
    'scheduled_hour': scheduledHour,
    'scheduled_minute': scheduledMinute,
    'recorded_at': recordedAt.toIso8601String(),
    'was_missed': wasMissed ? 1 : 0,
  };

  factory DoseConfirmation.fromMap(Map<String, Object?> map) {
    return DoseConfirmation(
      id: map['id']! as String,
      medicationId: map['medication_id']! as String,
      elderId: map['elder_id']! as String,
      scheduledHour: map['scheduled_hour']! as int,
      scheduledMinute: map['scheduled_minute']! as int,
      recordedAt: DateTime.parse(map['recorded_at']! as String),
      wasMissed: (map['was_missed']! as int) == 1,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DoseConfirmation &&
          id == other.id &&
          medicationId == other.medicationId &&
          elderId == other.elderId &&
          scheduledHour == other.scheduledHour &&
          scheduledMinute == other.scheduledMinute &&
          recordedAt == other.recordedAt &&
          wasMissed == other.wasMissed;

  @override
  int get hashCode => Object.hash(
    id,
    medicationId,
    elderId,
    scheduledHour,
    scheduledMinute,
    recordedAt,
    wasMissed,
  );
}

/// F14 adaptive reminder time suggestion computed from [DoseConfirmation] history
/// (displayed in C3 banner and C3a dialog).
class ReminderTimeSuggestion {
  const ReminderTimeSuggestion({
    required this.medicationId,
    required this.medicationName,
    required this.elderName,
    required this.currentHour,
    required this.currentMinute,
    required this.suggestedHour,
    required this.suggestedMinute,
    required this.sampleCount,
  });

  final String medicationId;
  final String medicationName;
  final String elderName;
  final int currentHour;
  final int currentMinute;
  final int suggestedHour;
  final int suggestedMinute;
  final int sampleCount;

  String get currentTimeLabel => formatTime24h(currentHour, currentMinute);
  String get suggestedTimeLabel =>
      formatTime24h(suggestedHour, suggestedMinute);

  /// Banner & dialog headline: `"Move Vitamin D to 14:30?"`
  String get title => 'Move $medicationName to $suggestedTimeLabel?';

  /// Banner subtitle on C3: `"Usually confirmed around 14:30"`
  String get shortReason => 'Usually confirmed around $suggestedTimeLabel';

  /// Dialog body on C3a. Figma says "all week"; with fewer than seven days
  /// of confirmations the app names the number of days instead.
  String get detailMessage {
    final days = sampleCount >= 7 ? 'all week' : 'on $sampleCount days';
    return '$elderName has confirmed $medicationName around '
        '$suggestedTimeLabel $days. From tomorrow, GranPal will remind him at '
        '$suggestedTimeLabel.';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReminderTimeSuggestion &&
          medicationId == other.medicationId &&
          medicationName == other.medicationName &&
          elderName == other.elderName &&
          currentHour == other.currentHour &&
          currentMinute == other.currentMinute &&
          suggestedHour == other.suggestedHour &&
          suggestedMinute == other.suggestedMinute &&
          sampleCount == other.sampleCount;

  @override
  int get hashCode => Object.hash(
    medicationId,
    medicationName,
    elderName,
    currentHour,
    currentMinute,
    suggestedHour,
    suggestedMinute,
    sampleCount,
  );
}
