import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../atoms/granpal_avatar.dart';
import '../atoms/granpal_status_badge.dart';

/// GranPal Contact Row (Figma molecule 93:517): avatar, name and relation,
/// and the delivery status of an alert to one caregiver
/// (Sending → Delivered → Seen).
class GranPalContactRow extends StatelessWidget {
  const GranPalContactRow({super.key, required this.receipt});

  final AlertDeliveryReceipt receipt;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: GranPalSpacing.space8),
        child: Row(
          children: [
            GranPalAvatar(initials: receipt.caregiverInitial),
            const SizedBox(width: GranPalSpacing.space12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    receipt.caregiverName,
                    style: GranPalTextStyles.labelDefault.copyWith(
                      color: GranPalColors.textPrimary,
                    ),
                  ),
                  Text(
                    receipt.relationship,
                    style: GranPalTextStyles.caption.copyWith(
                      color: GranPalColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: GranPalSpacing.space12),
            GranPalStatusBadge(
              label: receipt.status.label,
              tone: receipt.status == DeliveryStatus.seen
                  ? StatusBadgeTone.success
                  : StatusBadgeTone.neutral,
            ),
          ],
        ),
      ),
    );
  }
}
