import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/atoms/sos_hold_button.dart';
import '../../widgets/molecules/granpal_info_card.dart';
import '../../widgets/organisms/granpal_action_dialog.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';
import '../../widgets/templates/granpal_actions_layout.dart';

/// E1 home (Figma 182:6687): greeting, status cards, SOS in the free space
/// and the large actions at the bottom.
class ElderHomeScreen extends StatelessWidget {
  const ElderHomeScreen({
    super.key,
    required this.repository,
    required this.onOpenDemoControls,
    required this.onOpenReminder,
    required this.onCallFamily,
    required this.onStartSos,
    this.onOpenVoiceAssistant,
  });

  final GranPalRepository repository;
  final VoidCallback onOpenDemoControls;
  final ValueChanged<Medication> onOpenReminder;
  final ValueChanged<Caregiver> onCallFamily;
  final VoidCallback onStartSos;
  final VoidCallback? onOpenVoiceAssistant;

  Future<void> _confirmSos(BuildContext context) async {
    final hasFamily = repository.activeElderCaregivers.any(
      (caregiver) => !caregiver.isPendingInvitation,
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => GranPalActionDialog(
        title: hasFamily
            ? 'Send SOS to ${repository.activeCaregiversSummary}?'
            : 'Send SOS?',
        elderSized: true,
        choices: const [
          (label: 'Send SOS', value: true),
          (label: 'Go back', value: false),
        ],
      ),
    );
    if (context.mounted && confirmed == true) onStartSos();
  }

  @override
  Widget build(BuildContext context) {
    final elder = repository.activeElder;
    final caregiver = repository.primaryCaregiver;
    final sharing = elder.isLocationSharingEnabled;
    final hasFamily = repository.activeElderCaregivers.any(
      (caregiver) => !caregiver.isPendingInvitation,
    );
    final medication = repository.nextElderReminder;

    return Scaffold(
      appBar: GranPalTopAppBar(
        title: 'GranPal',
        onTitleLongPress: onOpenDemoControls,
      ),
      body: SafeArea(
        top: false,
        child: GranPalActionsLayout(
          fixActions: false,
          contentGap: GranPalSpacing.space24,
          content: [
            Semantics(
              header: true,
              child: Text(
                elderGreeting(repository.now),
                style: GranPalTextStyles.headline,
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GranPalInfoCard(
                  title: sharing
                      ? 'Location sharing is on'
                      : 'Location sharing is off',
                  subtitle: !sharing
                      ? 'Your location is private'
                      : hasFamily
                      ? 'Shared with ${repository.activeCaregiversSummary}'
                      : elder.lastKnownLocation?.label ??
                            'No location available yet',
                  icon: sharing
                      ? Icons.location_on_outlined
                      : Icons.location_off_outlined,
                  tone: sharing ? InfoCardTone.success : InfoCardTone.neutral,
                  largeText: true,
                ),
                const SizedBox(height: GranPalSpacing.space12),
                if (medication != null) ...[
                  GranPalInfoCard(
                    overline: 'Next medication',
                    title: '${medication.name} · ${medication.formattedTime}',
                    subtitle: medication.dosage,
                    icon: Icons.medication_outlined,
                    largeText: true,
                  ),
                  const SizedBox(height: GranPalSpacing.space12),
                  GranPalActionButton(
                    label: 'Open reminder',
                    size: ActionButtonSize.large,
                    onPressed: () => onOpenReminder(medication),
                  ),
                ] else
                  const Text(
                    'No medication reminders available now.',
                    style: GranPalTextStyles.bodyLarge,
                  ),
              ],
            ),
          ],
          middle: SosHoldButton(
            onHeld: onStartSos,
            onAccessibleActivate: () => _confirmSos(context),
            vibrationEnabled: repository.settings.vibrationEnabled,
          ),
          actions: [
            if (repository.activeEmergencyAlert != null)
              GranPalActionButton(
                label: 'View active SOS',
                style: ActionButtonStyle.secondary,
                size: ActionButtonSize.large,
                onPressed: onStartSos,
              ),
            GranPalActionButton(
              label: 'Call family',
              icon: Icons.call_outlined,
              style: ActionButtonStyle.secondary,
              size: ActionButtonSize.large,
              onPressed: caregiver?.phoneNumber == null
                  ? null
                  : () => onCallFamily(caregiver!),
            ),
            GranPalActionButton(
              label: 'Voice assistant',
              icon: Icons.mic_none,
              style: ActionButtonStyle.secondary,
              size: ActionButtonSize.large,
              onPressed: onOpenVoiceAssistant,
            ),
          ],
        ),
      ),
    );
  }
}

/// E1 heading (Figma "Good morning!"), chosen by the time of day:
/// morning until 12:00, afternoon until 18:00, evening after that.
String elderGreeting(DateTime time) {
  if (time.hour < 12) return 'Good morning!';
  if (time.hour < 18) return 'Good afternoon!';
  return 'Good evening!';
}
