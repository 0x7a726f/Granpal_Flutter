import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// Shows the whole app a little smaller on phones with less room than the
/// Figma frame (412 × 917 dp), so the buttons at the bottom stay in view.
/// A big phone with a larger screen zoom has less room too.
///
/// Everything shrinks together, like zooming out, so each screen keeps its
/// Figma proportions. It never goes below [minScale], to keep the text
/// readable and the buttons large; what still does not fit scrolls.
/// Touch areas stay at least 48 dp on the real screen ([GranPalTapTarget]).
///
/// Phones at least as big as the frame, landscape, and people who chose a
/// font size above 130 % get no scaling.
class GranPalScreenFit extends StatelessWidget {
  const GranPalScreenFit({super.key, required this.child});

  final Widget child;

  /// Smallest size: a 72 dp elder button is then still 58 dp. A 360 × 780 dp
  /// phone with three navigation buttons needs 0.81.
  static const double minScale = 0.8;

  /// Largest text scale that is still fitted (Android "130 %").
  static const double maxTextScale = 1.3;

  /// Figma's frame height (917 dp) without the status and navigation bars
  /// (24 dp each).
  static const double _designHeight = 917 - 48;

  /// The scale for a phone with this window. The keyboard does not change it.
  static double scaleFor(MediaQueryData media) {
    final size = media.size;
    if (size.isEmpty ||
        size.width > size.height ||
        media.textScaler.scale(16) / 16 > maxTextScale) {
      return 1;
    }
    final height = size.height - media.viewPadding.vertical;
    final fit = math.min(
      size.width / GranPalSizes.figmaFrame.width,
      height / _designHeight,
    );
    return fit.clamp(minScale, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final media = MediaQuery.of(context)
            .copyWith(size: constraints.biggest);
        final scale = scaleFor(media);
        final size = media.size / scale;
        return MediaQuery(
          data: media.copyWith(
            size: size,
            devicePixelRatio: media.devicePixelRatio * scale,
            padding: media.padding / scale,
            viewPadding: media.viewPadding / scale,
            viewInsets: media.viewInsets / scale,
            systemGestureInsets: media.systemGestureInsets / scale,
          ),
          // Always the same widgets, so a change of size keeps the open
          // screens.
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox.fromSize(
              size: size,
              child: GranPalTapTarget(
                min: GranPalSizes.iconButton / scale,
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}
