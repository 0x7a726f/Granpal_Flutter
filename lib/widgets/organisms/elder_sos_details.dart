import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../atoms/granpal_action_button.dart';
import '../molecules/granpal_info_card.dart';

/// Shared cards and actions used on the elder's SOS status page.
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
    return ListView(
      padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
      children: [
        Text(alert.subtitle, style: GranPalTextStyles.bodyLarge),
        const SizedBox(height: GranPalSpacing.space16),
        const Text('Simulated delivery', style: GranPalTextStyles.title),
        const SizedBox(height: GranPalSpacing.space8),
        if (alert.deliveries.isEmpty)
          const Text(
            'No caregivers connected.',
            style: GranPalTextStyles.bodyLarge,
          ),
        for (final (index, receipt) in alert.deliveries.indexed) ...[
          if (index > 0) const SizedBox(height: GranPalSpacing.space8),
          GranPalInfoCard(
            overline: receipt.relationship,
            title: receipt.caregiverName,
            subtitle: receipt.status.label,
            icon: switch (receipt.status) {
              DeliveryStatus.sending => Icons.schedule,
              DeliveryStatus.delivered => Icons.check,
              DeliveryStatus.seen => Icons.done_all,
            },
            largeText: true,
          ),
        ],
        const SizedBox(height: GranPalSpacing.space16),
        GranPalInfoCard(
          overline: 'Last shared location',
          title: location?.label ?? 'Location unavailable',
          subtitle:
              location?.relativeUpdatedLabel() ??
              'No location has been shared.',
          icon: Icons.location_on_outlined,
          largeText: true,
        ),
        const SizedBox(height: GranPalSpacing.space24),
        if (contactName case final name?) ...[
          GranPalActionButton(
            label: 'Call $name',
            icon: Icons.call_outlined,
            size: ActionButtonSize.large,
            onPressed: onCallContact,
          ),
          const SizedBox(height: GranPalSpacing.space8),
        ],
        GranPalActionButton(
          label: 'Call 112 (simulation)',
          size: ActionButtonSize.large,
          style: ActionButtonStyle.secondary,
          onPressed: onCall112,
        ),
        const SizedBox(height: GranPalSpacing.space8),
        GranPalActionButton(
          label: 'Cancel alert',
          size: ActionButtonSize.large,
          style: ActionButtonStyle.tertiary,
          onPressed: onCancel,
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
      ],
    );
  }
}
