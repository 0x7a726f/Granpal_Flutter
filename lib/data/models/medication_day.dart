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

/// Today's status for a dose when the app first opens on a new day.
///
/// A dose already more than 60 minutes late stays Pending here instead of
/// Missed: `GranPalRepository` marks it Missed right after loading, and only
/// that step creates Maria's "Missed medication" alert (C10). Jumping
/// straight to Missed would skip the alert.
MedicationStatus _statusAtStartOfDay(DateTime now, int hour, int minute) {
  final status = unconfirmedDoseStatus(now, hour, minute);
  return status == MedicationStatus.missed ? MedicationStatus.pending : status;
}

/// Builds a missed-dose history entry when [medication] was scheduled on
/// [previousDayKey] and was still unconfirmed at midnight rollover.
DoseConfirmation? missedDoseConfirmationForDay(
  Medication medication,
  int previousDayKey,
) {
  if (medication.todayStatus == MedicationStatus.confirmed) return null;
  final previousDay = medicationDayDate(previousDayKey);
  if (!medication.isScheduledOn(previousDay)) return null;
  return DoseConfirmation(
    id: 'conf_${medication.id}_$previousDayKey',
    medicationId: medication.id,
    elderId: medication.elderId,
    scheduledHour: medication.scheduledHour,
    scheduledMinute: medication.scheduledMinute,
    recordedAt: DateTime(
      previousDay.year,
      previousDay.month,
      previousDay.day,
      medication.scheduledHour,
      medication.scheduledMinute,
    ),
    wasMissed: true,
  );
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
        ? _statusAtStartOfDay(now, hour, minute)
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
