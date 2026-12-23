import 'package:material_ui/material_ui.dart';

import '../../data/models/medication.dart';
import '../../theme/theme.dart';
import '../atoms/granpal_action_button.dart';
import '../molecules/granpal_info_card.dart';
import '../molecules/medication_dose_card.dart';
import '../templates/granpal_actions_layout.dart';

/// C3 content. The caregiver shell supplies the app bar and navigation.
///
/// Add medication stays at the bottom, so a long list cannot hide it.
class MedicationList extends StatelessWidget {
  const MedicationList({
    super.key,
    required this.medications,
    required this.elderName,
    required this.onAddMedication,
    this.suggestion,
    this.onSuggestionTap,
  });

  final List<Medication> medications;
  final String elderName;
  final VoidCallback onAddMedication;
  final ReminderTimeSuggestion? suggestion;
  final VoidCallback? onSuggestionTap;

  @override
  Widget build(BuildContext context) {
    return GranPalActionsLayout(
      content: [
        const Text('Today’s schedule', style: GranPalTextStyles.headline),
        const SizedBox(height: GranPalSpacing.space16),
        if (medications.isEmpty) const Text('No medications scheduled.'),
        for (final (index, medication) in medications.indexed) ...[
          if (index > 0) const SizedBox(height: GranPalSpacing.space12),
          MedicationDoseCard(medication: medication, elderName: elderName),
        ],
        if (suggestion case final ReminderTimeSuggestion item) ...[
          const SizedBox(height: GranPalSpacing.space16),
          GranPalInfoCard(
            overline: 'Suggested reminder time',
            title: item.title,
            subtitle: item.shortReason,
            icon: Icons.history,
            onTap: onSuggestionTap,
            trailing: const Icon(
              Icons.chevron_right,
              color: GranPalColors.textSecondary,
            ),
          ),
        ],
      ],
      actions: [
        GranPalActionButton(
          label: 'Add medication',
          icon: Icons.add,
          style: ActionButtonStyle.secondary,
          onPressed: onAddMedication,
        ),
      ],
    );
  }
}
