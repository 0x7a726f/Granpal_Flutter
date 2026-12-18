import 'package:material_ui/material_ui.dart';

import '../../data/models/medication.dart';
import '../../theme/theme.dart';
import '../atoms/granpal_action_button.dart';
import '../molecules/granpal_info_card.dart';
import '../molecules/granpal_listening_bar.dart';
import '../templates/granpal_actions_layout.dart';

/// E4 content (Figma 182:6726): centred prompt, dose card and listening
/// bar, with the two large actions at the bottom.
///
/// [isDue] false is the early case (decision: Grandpa may confirm a dose a
/// little before its time). The prompt and the card top line say it is not
/// due yet, and the second button becomes "Remind me at 14:00".
class ElderMedicationReminder extends StatelessWidget {
  const ElderMedicationReminder({
    super.key,
    required this.medication,
    required this.onConfirm,
    required this.onLater,
    required this.onVoiceReply,
    this.listeningState = ListeningBarState.listening,
    this.isDue = true,
    this.errorText,
  });

  final Medication medication;
  final VoidCallback? onConfirm;
  final VoidCallback? onLater;
  final VoidCallback? onVoiceReply;
  final ListeningBarState listeningState;
  final bool isDue;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return GranPalActionsLayout(
      centerContent: true,
      contentGap: GranPalSpacing.space24,
      content: [
        Semantics(
          header: true,
          child: Text(
            isDue ? 'It’s time for your medication' : 'Your next medication',
            textAlign: TextAlign.center,
            style: GranPalTextStyles.headline,
          ),
        ),
        GranPalInfoCard(
          overline: isDue ? 'Take now' : 'Not due yet',
          title: medication.name,
          subtitle: '${medication.dosage} · ${medication.formattedTime}',
          icon: Icons.medication_outlined,
          largeText: true,
        ),
        GranPalListeningBar(
          hint: 'Say “I’ve taken it” or “Later”',
          state: listeningState,
          onTap: onVoiceReply,
        ),
        if (errorText case final error?)
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              textAlign: TextAlign.center,
              style: GranPalTextStyles.bodyLarge.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
      ],
      actions: [
        GranPalActionButton(
          label: 'I’ve taken it',
          size: ActionButtonSize.large,
          icon: Icons.check,
          onPressed: onConfirm,
        ),
        GranPalActionButton(
          label: isDue
              ? 'Remind me later'
              : 'Remind me at ${medication.formattedTime}',
          icon: Icons.schedule,
          style: ActionButtonStyle.secondary,
          size: ActionButtonSize.large,
          onPressed: onLater,
        ),
      ],
    );
  }
}
