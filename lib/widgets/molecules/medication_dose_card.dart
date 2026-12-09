import 'package:material_ui/material_ui.dart';

import '../../data/models/medication.dart';
import 'granpal_info_card.dart';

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
    final (tone, icon) = switch (medication.todayStatus) {
      MedicationStatus.confirmed => (
        InfoCardTone.success,
        Icons.check_circle_outline,
      ),
      MedicationStatus.pending => (InfoCardTone.warning, Icons.schedule),
      MedicationStatus.upcoming => (
        InfoCardTone.neutral,
        Icons.medication_outlined,
      ),
      MedicationStatus.missed => (InfoCardTone.danger, Icons.error_outline),
    };
    final status = medication.todayStatus.labelFor(elderName);
    final outcome = medication.suggestionOutcomeNote;

    return GranPalInfoCard(
      overline: '${medication.formattedTime} · Scheduled dose',
      title: medication.name,
      subtitle: outcome == null ? status : '$status\n$outcome',
      icon: icon,
      tone: tone,
    );
  }
}
