import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/atoms/sos_hold_button.dart';
import '../../widgets/molecules/granpal_info_card.dart';
import '../../widgets/organisms/granpal_action_dialog.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';

/// E1 composition using the shared cards and elder-sized actions.
class ElderHomeScreen extends StatelessWidget {
  const ElderHomeScreen({
    super.key,
    required this.repository,
    required this.onOpenDemoControls,
    required this.onOpenReminder,
    required this.onCallFamily,
    required this.onStartSos,
  });

  final GranPalRepository repository;
  final VoidCallback onOpenDemoControls;
  final ValueChanged<Medication> onOpenReminder;
  final ValueChanged<Caregiver> onCallFamily;
  final VoidCallback onStartSos;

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
    final location = elder.lastKnownLocation;
    final sharing = elder.isLocationSharingEnabled;
    final medication = repository.nextElderReminder;

    return Scaffold(
      appBar: GranPalTopAppBar(
        title: 'GranPal',
        onTitleLongPress: onOpenDemoControls,
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
          children: [
            Text('Hello, ${elder.name}', style: GranPalTextStyles.headline),
            const SizedBox(height: GranPalSpacing.space16),
            GranPalInfoCard(
              overline: 'Location sharing',
              title: sharing
                  ? 'Location sharing is on'
                  : 'Location sharing is off',
              subtitle: sharing
                  ? location?.label ?? 'No location available yet'
                  : 'Your location is private',
              icon: sharing
                  ? Icons.location_on_outlined
                  : Icons.location_off_outlined,
              largeText: true,
            ),
            const SizedBox(height: GranPalSpacing.space16),
            if (medication != null) ...[
              GranPalInfoCard(
                overline: 'Next medication',
                title: medication.name,
                subtitle: '${medication.formattedTime} · ${medication.dosage}',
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
            const SizedBox(height: GranPalSpacing.space24),
            SosHoldButton(
              onHeld: onStartSos,
              onAccessibleActivate: () => _confirmSos(context),
            ),
            const SizedBox(height: GranPalSpacing.space12),
            if (repository.activeEmergencyAlert != null) ...[
              GranPalActionButton(
                label: 'View active SOS',
                style: ActionButtonStyle.secondary,
                size: ActionButtonSize.large,
                onPressed: onStartSos,
              ),
              const SizedBox(height: GranPalSpacing.space12),
            ],
            GranPalActionButton(
              label: 'Call family',
              icon: Icons.call_outlined,
              style: ActionButtonStyle.secondary,
              size: ActionButtonSize.large,
              onPressed: caregiver?.phoneNumber == null
                  ? null
                  : () => onCallFamily(caregiver!),
            ),
            const SizedBox(height: GranPalSpacing.space12),
            const GranPalActionButton(
              label: 'Voice assistant',
              icon: Icons.mic_none,
              style: ActionButtonStyle.secondary,
              size: ActionButtonSize.large,
              onPressed: null,
            ),
          ],
        ),
      ),
    );
  }
}
