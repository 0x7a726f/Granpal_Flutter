import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../atoms/granpal_action_button.dart';
import '../atoms/granpal_status_icon.dart';
import '../molecules/granpal_info_card.dart';
import 'granpal_notified_card.dart';

/// E5 SOS sent body (Figma 182:6736): confirmation, who was notified, the
/// shared location, and the actions pinned to the bottom.
class ElderSosDetails extends StatelessWidget {
  const ElderSosDetails({
    super.key,
    required this.alert,
    required this.onCall112,
    required this.onCancel,
    this.contactName,
    this.onCallContact,
    this.errorText,
  });

  final AlertEvent alert;
  final String? contactName;
  final VoidCallback? onCallContact;
  final VoidCallback? onCall112;
  final VoidCallback? onCancel;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final location = alert.location;
    final muted = GranPalTextStyles.bodyLarge.copyWith(
      color: GranPalColors.textSecondary,
    );
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              GranPalSpacing.screenMargin,
              GranPalSpacing.space24,
              GranPalSpacing.screenMargin,
              0,
            ),
            children: [
              const Center(
                child: GranPalStatusIcon(type: StatusIconType.success),
              ),
              const SizedBox(height: GranPalSpacing.space12),
              Semantics(
                header: true,
                child: const Text(
                  'Help is on the way',
                  textAlign: TextAlign.center,
                  style: GranPalTextStyles.headline,
                ),
              ),
              const SizedBox(height: GranPalSpacing.space8),
              Text(
                'Your family has been alerted.',
                textAlign: TextAlign.center,
                style: muted,
              ),
              const SizedBox(height: GranPalSpacing.space16),
              GranPalNotifiedCard(receipts: alert.deliveries),
              const SizedBox(height: GranPalSpacing.space16),
              if (location == null)
                const GranPalInfoCard(
                  title: 'Location not shared',
                  subtitle: 'No location is available yet.',
                  icon: Icons.location_off_outlined,
                  largeText: true,
                )
              else
                GranPalInfoCard(
                  title: 'Your location was shared',
                  subtitle: location.label,
                  icon: Icons.location_on_outlined,
                  tone: InfoCardTone.success,
                  largeText: true,
                ),
              if (errorText case final error?) ...[
                const SizedBox(height: GranPalSpacing.space12),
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
              const SizedBox(height: GranPalSpacing.space16),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            GranPalSpacing.screenMargin,
            GranPalSpacing.space16,
            GranPalSpacing.screenMargin,
            GranPalSpacing.space24,
          ),
          child: Column(
            children: [
              GranPalActionButton(
                label: 'Call 112 (simulation)',
                icon: Icons.call_outlined,
                style: ActionButtonStyle.emergency,
                size: ActionButtonSize.large,
                onPressed: onCall112,
              ),
              if (contactName case final name?) ...[
                const SizedBox(height: GranPalSpacing.space12),
                GranPalActionButton(
                  label: 'Call $name',
                  icon: Icons.call_outlined,
                  style: ActionButtonStyle.secondary,
                  size: ActionButtonSize.large,
                  onPressed: onCallContact,
                ),
              ],
              const SizedBox(height: GranPalSpacing.space12),
              GranPalActionButton(
                label: 'Cancel – I’m fine',
                style: ActionButtonStyle.tertiary,
                size: ActionButtonSize.large,
                onPressed: onCancel,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
