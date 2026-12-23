import 'package:material_ui/material_ui.dart';

import 'granpal_dimensions.dart';

/// Smallest touch area of a button, so that it is always at least 48 dp on
/// the real screen (Android's advice).
///
/// `GranPalScreenFit` sets a larger [min] on small phones, where the whole
/// app is shown smaller: at 80 %, 60 dp in the layout are 48 dp on screen.
class GranPalTapTarget extends InheritedWidget {
  const GranPalTapTarget({super.key, required this.min, required super.child});

  final double min;

  static double minOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GranPalTapTarget>()?.min ??
      GranPalSizes.iconButton;

  @override
  bool updateShouldNotify(GranPalTapTarget oldWidget) => min != oldWidget.min;
}
