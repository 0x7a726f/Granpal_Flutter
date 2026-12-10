import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// Figma Listening Bar states.
enum ListeningBarState { listening, notUnderstood }

/// GranPal Listening Bar (Figma molecule 94:543): mic badge, title, hint and
/// a waveform, shown inside a screen that is already asking a question (E2,
/// E4). Until speech input arrives (Stage 11), tapping it opens the voice
/// response simulation. The screen buttons stay as the fallback.
class GranPalListeningBar extends StatelessWidget {
  const GranPalListeningBar({
    super.key,
    required this.hint,
    this.state = ListeningBarState.listening,
    this.onTap,
  });

  /// What to say, e.g. 'Say “I’m OK” or “Help”'.
  final String hint;
  final ListeningBarState state;

  /// Opens the voice response simulation. `null` makes the bar static.
  final VoidCallback? onTap;

  static const double _badge = 40;
  static const List<double> _bars = [12, 20, 28, 20, 12];

  @override
  Widget build(BuildContext context) {
    final listening = state == ListeningBarState.listening;
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: GranPalSpacing.space16,
        vertical: GranPalSpacing.space12,
      ),
      child: Row(
        children: [
          Container(
            width: _badge,
            height: _badge,
            decoration: BoxDecoration(
              color: listening
                  ? GranPalColors.actionPrimary
                  : GranPalColors.statusWarningBg,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.mic_none,
              size: GranPalSizes.icon,
              color: listening
                  ? GranPalColors.textOnAction
                  : GranPalColors.statusWarning,
            ),
          ),
          const SizedBox(width: GranPalSpacing.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  listening ? 'Listening…' : 'Sorry, I didn’t catch that',
                  style: GranPalTextStyles.labelDefault.copyWith(
                    color: GranPalColors.textPrimary,
                  ),
                ),
                Text(
                  hint,
                  style: GranPalTextStyles.caption.copyWith(
                    color: GranPalColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (listening) ...[
            const SizedBox(width: GranPalSpacing.space12),
            ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (index, height) in _bars.indexed) ...[
                    if (index > 0) const SizedBox(width: GranPalSpacing.space4),
                    Container(
                      width: GranPalSpacing.space4,
                      height: height,
                      decoration: BoxDecoration(
                        color: GranPalColors.actionPrimary,
                        borderRadius: BorderRadius.circular(GranPalRadii.full),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );

    return Semantics(
      button: onTap != null,
      hint: onTap == null ? null : 'Opens the voice response simulation',
      child: Material(
        color: GranPalColors.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GranPalRadii.radius16),
          side: const BorderSide(color: GranPalColors.borderSubtle),
        ),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? content : InkWell(onTap: onTap, child: content),
      ),
    );
  }
}
