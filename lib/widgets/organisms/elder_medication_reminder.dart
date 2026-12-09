import 'package:material_ui/material_ui.dart';

import '../../data/models/medication.dart';
import '../../theme/theme.dart';
import '../atoms/granpal_action_button.dart';
import '../molecules/granpal_info_card.dart';

/// Dose details and large actions for the elder reminder.
class ElderMedicationReminder extends StatelessWidget {
  const ElderMedicationReminder({
    super.key,
    required this.medication,
    required this.onConfirm,
    required this.onLater,
    required this.onVoiceReply,
    this.errorText,
  });

  final Medication medication;
  final VoidCallback? onConfirm;
  final VoidCallback? onLater;
  final VoidCallback? onVoiceReply;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
      children: [
        Text('Time for your medication', style: GranPalTextStyles.headline),
        const SizedBox(height: GranPalSpacing.space24),
        GranPalInfoCard(
          overline: medication.formattedTime,
          title: medication.name,
          subtitle: medication.dosageAndFrequency,
          icon: Icons.medication_outlined,
          largeText: true,
        ),
        const SizedBox(height: GranPalSpacing.space24),
        GranPalActionButton(
          label: "I've taken it",
          size: ActionButtonSize.large,
          icon: Icons.check,
          onPressed: onConfirm,
        ),
        const SizedBox(height: GranPalSpacing.space12),
        GranPalActionButton(
          label: 'Remind me later',
          style: ActionButtonStyle.secondary,
          size: ActionButtonSize.large,
          onPressed: onLater,
        ),
        const SizedBox(height: GranPalSpacing.space12),
        GranPalActionButton(
          label: 'Voice reply',
          icon: Icons.mic_none,
          style: ActionButtonStyle.tertiary,
          size: ActionButtonSize.large,
          onPressed: onVoiceReply,
        ),
        if (errorText case final error?) ...[
          const SizedBox(height: GranPalSpacing.space16),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: GranPalTextStyles.bodyLarge.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
