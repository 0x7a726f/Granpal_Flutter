import 'medication.dart';

/// Minutes after a dose's scheduled time before an unconfirmed dose becomes
/// missed ("Not confirmed by Grandpa"). Snoozing does not move this window.
const int missedDoseGraceMinutes = 60;

/// A local calendar date written as YYYYMMDD, without a time or offset.
int medicationDayKey(DateTime date, {int daysAhead = 0}) {
  final day = DateTime.utc(date.year, date.month, date.day + daysAhead);
  return day.year * 10000 + day.month * 100 + day.day;
}

/// Converts a YYYYMMDD [dayKey] back to a local midnight [DateTime].
DateTime medicationDayDate(int dayKey) =>
    DateTime(dayKey ~/ 10000, dayKey ~/ 100 % 100, dayKey % 100);

MedicationStatus unconfirmedDoseStatus(DateTime now, int hour, int minute) {
  final currentMinutes = now.hour * 60 + now.minute;
  final scheduledMinutes = hour * 60 + minute;
  if (currentMinutes < scheduledMinutes) return MedicationStatus.upcoming;
  if (currentMinutes < scheduledMinutes + missedDoseGraceMinutes) {
    return MedicationStatus.pending;
  }
  return MedicationStatus.missed;
}

/// Today's status for a dose when the app first opens on a new day, or when
/// the demo data is first created.
///
/// A dose already more than 60 minutes late stays Pending here instead of
/// Missed: `GranPalRepository` marks it Missed right after loading, and only
/// that step creates Maria's "Missed medication" alert (C10). Jumping
/// straight to Missed would skip the alert.
MedicationStatus doseStatusAtStartOfDay(DateTime now, int hour, int minute) {
  final status = unconfirmedDoseStatus(now, hour, minute);
  return status == MedicationStatus.missed ? MedicationStatus.pending : status;
}

/// Maximum number of missed days backfilled in a single rollover, guarding
/// against large device clock jumps.
const int maxMissedDoseBackfillDays = 90;

/// Builds a missed-dose history entry when [medication] was scheduled on
/// [previousDayKey] and was still unconfirmed at midnight rollover.
DoseConfirmation? missedDoseConfirmationForDay(
  Medication medication,
  int previousDayKey,
) {
  final nextDayKey = medicationDayKey(
    medicationDayDate(previousDayKey),
    daysAhead: 1,
  );
  return missedDoseConfirmationsForRange(
    medication,
    previousDayKey,
    nextDayKey,
  ).firstOrNull;
}

/// Builds missed-dose history entries for every calendar day `d` with
/// `lastDayKey <= d < todayKey` where [medication] was scheduled and not
/// confirmed.
///
/// On [lastDayKey], a dose already confirmed that day is skipped. On strictly
/// intermediate days (`lastDayKey < d < todayKey`) the app was not opened, so
/// every scheduled dose was missed. Accepted F14 schedule changes apply from
/// their effective day onward. Backfill is capped at
/// [maxMissedDoseBackfillDays] days before [todayKey].
List<DoseConfirmation> missedDoseConfirmationsForRange(
  Medication medication,
  int lastDayKey,
  int todayKey,
) {
  if (todayKey <= lastDayKey) return const [];
  final lastUtc = DateTime.utc(
    lastDayKey ~/ 10000,
    lastDayKey ~/ 100 % 100,
    lastDayKey % 100,
  );
  final todayUtc = DateTime.utc(
    todayKey ~/ 10000,
    todayKey ~/ 100 % 100,
    todayKey % 100,
  );
  final totalDays = todayUtc.difference(lastUtc).inDays;
  if (totalDays <= 0) return const [];

  final startOffset = totalDays > maxMissedDoseBackfillDays
      ? totalDays - maxMissedDoseBackfillDays
      : 0;
  final hasAcceptedSchedule =
      medication.suggestionDecision == ReminderSuggestionDecision.accepted &&
      medication.nextDayScheduledHour != null &&
      medication.nextDayScheduledMinute != null;
  final effectiveDay = medication.nextDayScheduleEffectiveDay;

  final results = <DoseConfirmation>[];
  for (var offset = startOffset; offset < totalDays; offset++) {
    final dayKey = medicationDayKey(lastUtc, daysAhead: offset);
    if (dayKey == lastDayKey &&
        medication.todayStatus == MedicationStatus.confirmed) {
      continue;
    }
    final day = medicationDayDate(dayKey);
    if (!medication.isScheduledOn(day)) continue;

    final applySchedule =
        hasAcceptedSchedule &&
        (effectiveDay == null ? dayKey > lastDayKey : effectiveDay <= dayKey);
    final hour = applySchedule
        ? medication.nextDayScheduledHour!
        : medication.scheduledHour;
    final minute = applySchedule
        ? medication.nextDayScheduledMinute!
        : medication.scheduledMinute;

    results.add(
      DoseConfirmation(
        id: 'conf_${medication.id}_$dayKey',
        medicationId: medication.id,
        elderId: medication.elderId,
        scheduledHour: hour,
        scheduledMinute: minute,
        recordedAt: DateTime(day.year, day.month, day.day, hour, minute),
        wasMissed: true,
      ),
    );
  }
  return List.unmodifiable(results);
}

Medication rollMedicationToDay(Medication medication, DateTime now) {
  final effectiveDay = medication.nextDayScheduleEffectiveDay;
  final applySchedule =
      medication.suggestionDecision == ReminderSuggestionDecision.accepted &&
      medication.nextDayScheduledHour != null &&
      medication.nextDayScheduledMinute != null &&
      (effectiveDay == null || effectiveDay <= medicationDayKey(now));
  final decisionDay = medication.suggestionDecisionDay;
  final answeredBeforeToday =
      medication.suggestionDecision != ReminderSuggestionDecision.none &&
      (decisionDay == null || decisionDay < medicationDayKey(now));
  final hour = applySchedule
      ? medication.nextDayScheduledHour!
      : medication.scheduledHour;
  final minute = applySchedule
      ? medication.nextDayScheduledMinute!
      : medication.scheduledMinute;

  return medication.copyWith(
    scheduledHour: hour,
    scheduledMinute: minute,
    // A Weekly medication is due only on its weekday; other days it is not
    // in today's schedule at all (see GranPalRepository.activeMedications).
    todayStatus: medication.isScheduledOn(now)
        ? doseStatusAtStartOfDay(now, hour, minute)
        : MedicationStatus.upcoming,
    clearTodayConfirmedAt: true,
    clearNextDaySchedule: applySchedule,
    clearSnoozedUntil: true,
    // The C3 note about the caregiver's F14 answer lasts for that day only.
    suggestionDecision: answeredBeforeToday
        ? ReminderSuggestionDecision.none
        : medication.suggestionDecision,
  );
}
