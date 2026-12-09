import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

class GranPalListeningBar extends StatelessWidget {
  const GranPalListeningBar({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: GranPalColors.statusOkBg,
        borderRadius: BorderRadius.circular(GranPalRadii.radius16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(GranPalSpacing.space12),
        child: Row(
          children: [
            const Icon(Icons.mic_none, color: GranPalColors.actionPrimary),
            const SizedBox(width: GranPalSpacing.space8),
            Expanded(child: Text(label, style: GranPalTextStyles.bodyLarge)),
          ],
        ),
      ),
    );
  }
}
