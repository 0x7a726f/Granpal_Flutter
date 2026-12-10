import 'package:material_ui/material_ui.dart';

import '../../data/models/medication.dart';
import '../atoms/granpal_status_badge.dart';
import 'granpal_info_card.dart';

/// One dose on C1 and C3. Figma's newly added card (243:1324) shows
/// "1 tablet · Daily"; the app shows it on every card and keeps today's
/// status in a Status Badge below, so both are always visible.
class MedicationDoseCard extends StatelessWidget {
  const MedicationDoseCard({
    super.key,
    required this.medication,
    required this.elderName,
  });

  final Medication medication;
  final String elderName;

  @override
  Widget build(BuildContext context) {
    final (tone, icon, badge) = switch (medication.todayStatus) {
      MedicationStatus.confirmed => (
        InfoCardTone.success,
        Icons.check_circle_outline,
        StatusBadgeTone.success,
      ),
      MedicationStatus.pending => (
        InfoCardTone.warning,
        Icons.schedule,
        StatusBadgeTone.warning,
      ),
      MedicationStatus.upcoming => (
        InfoCardTone.neutral,
        Icons.medication_outlined,
        StatusBadgeTone.neutral,
      ),
      MedicationStatus.missed => (
        InfoCardTone.danger,
        Icons.error_outline,
        StatusBadgeTone.danger,
      ),
    };
    final status = medication.todayStatus.labelFor(elderName);
    final outcome = medication.suggestionOutcomeNote;

    return GranPalInfoCard(
      overline: '${medication.formattedTime} · Scheduled dose',
      title: medication.name,
      subtitle: outcome == null
          ? medication.dosageAndFrequency
          : '${medication.dosageAndFrequency}\n$outcome',
      icon: icon,
      tone: tone,
      footer: Align(
        alignment: AlignmentDirectional.centerStart,
        child: GranPalStatusBadge(label: status, tone: badge),
      ),
    );
  }
}
