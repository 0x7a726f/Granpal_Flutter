import 'medication.dart';

/// A local calendar date written as YYYYMMDD, without a time or offset.
int medicationDayKey(DateTime date, {int daysAhead = 0}) {
  final day = DateTime.utc(date.year, date.month, date.day + daysAhead);
  return day.year * 10000 + day.month * 100 + day.day;
}

MedicationStatus unconfirmedDoseStatus(DateTime now, int hour, int minute) {
  final currentMinutes = now.hour * 60 + now.minute;
  final scheduledMinutes = hour * 60 + minute;
  return currentMinutes < scheduledMinutes
      ? MedicationStatus.upcoming
      : MedicationStatus.pending;
}

Medication rollMedicationToDay(Medication medication, DateTime now) {
  final effectiveDay = medication.nextDayScheduleEffectiveDay;
  final applySchedule =
      medication.suggestionDecision == ReminderSuggestionDecision.accepted &&
      medication.nextDayScheduledHour != null &&
      medication.nextDayScheduledMinute != null &&
      (effectiveDay == null || effectiveDay <= medicationDayKey(now));
  final hour = applySchedule
      ? medication.nextDayScheduledHour!
      : medication.scheduledHour;
  final minute = applySchedule
      ? medication.nextDayScheduledMinute!
      : medication.scheduledMinute;

  return medication.copyWith(
    scheduledHour: hour,
    scheduledMinute: minute,
    todayStatus: medication.frequency == MedicationFrequency.daily
        ? unconfirmedDoseStatus(now, hour, minute)
        : MedicationStatus.upcoming,
    clearTodayConfirmedAt: true,
    clearNextDaySchedule: applySchedule,
    clearSnoozedUntil: true,
  );
}
