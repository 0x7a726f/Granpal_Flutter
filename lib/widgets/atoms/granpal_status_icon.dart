import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// Figma Status Icon types. Each has its own glyph, so colour is never the
/// only cue.
enum StatusIconType {
  /// Possible fall (E2).
  warning(
    Icons.warning_amber_rounded,
    GranPalColors.statusWarningBg,
    GranPalColors.statusWarning,
  ),

  /// SOS sent (E5).
  success(Icons.check, GranPalColors.statusOkBg, GranPalColors.statusOk),

  /// Alert screens.
  danger(
    Icons.error_outline,
    GranPalColors.statusDangerBg,
    GranPalColors.statusDanger,
  );

  const StatusIconType(this.icon, this.background, this.foreground);

  final IconData icon;
  final Color background;
  final Color foreground;
}

/// GranPal Status Icon (Figma atom 92:461): a 112 dp circle with a 2 dp
/// border and a 48 dp glyph that names the situation before any text.
class GranPalStatusIcon extends StatelessWidget {
  const GranPalStatusIcon({super.key, required this.type});

  final StatusIconType type;

  static const double _glyph = 48;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: GranPalSizes.statusIcon,
        height: GranPalSizes.statusIcon,
        decoration: BoxDecoration(
          color: type.background,
          shape: BoxShape.circle,
          border: Border.all(
            color: type.foreground,
            width: GranPalStrokes.stroke2,
          ),
        ),
        child: Icon(type.icon, size: _glyph, color: type.foreground),
      ),
    );
  }
}
