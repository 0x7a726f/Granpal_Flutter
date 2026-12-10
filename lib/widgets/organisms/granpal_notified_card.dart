import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../molecules/granpal_contact_row.dart';

/// GranPal Notified Card (Figma organism 96:582): tells Grandpa who received
/// the SOS and whether they have seen it (E5). Rows are split by a divider.
class GranPalNotifiedCard extends StatelessWidget {
  const GranPalNotifiedCard({super.key, required this.receipts});

  final List<AlertDeliveryReceipt> receipts;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: GranPalColors.bgSurface,
        borderRadius: BorderRadius.circular(GranPalRadii.radius16),
        border: Border.all(color: GranPalColors.borderSubtle),
      ),
      child: Padding(
        padding: const EdgeInsets.all(GranPalSpacing.space16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              // The plan labels every simulation; delivery is simulated.
              'Notified · simulated',
              style: GranPalTextStyles.overline.copyWith(
                color: GranPalColors.textSecondary,
              ),
            ),
            const SizedBox(height: GranPalSpacing.space4),
            if (receipts.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: GranPalSpacing.space8,
                ),
                child: Text(
                  'No family members are connected yet.',
                  style: GranPalTextStyles.bodyLarge.copyWith(
                    color: GranPalColors.textSecondary,
                  ),
                ),
              ),
            for (final (index, receipt) in receipts.indexed) ...[
              if (index > 0)
                const Divider(
                  height: GranPalStrokes.stroke1,
                  thickness: GranPalStrokes.stroke1,
                  color: GranPalColors.borderSubtle,
                ),
              GranPalContactRow(receipt: receipt),
            ],
          ],
        ),
      ),
    );
  }
}
