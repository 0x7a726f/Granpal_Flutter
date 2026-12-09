import 'package:material_ui/material_ui.dart';

/// GranPal shadows (Figma effect style `GranPal/Elevation/2`).
///
/// Only floating surfaces use it: Dialog, Snackbar and Time Picker.
/// Cards stay flat with a `border/subtle` outline.
abstract final class GranPalShadows {
  /// Two drop shadows in warm/900: y1 blur 3 at 8 % and y6 blur 16 at 14 %.
  static const List<BoxShadow> elevation2 = [
    BoxShadow(color: Color(0x1424160F), offset: Offset(0, 1), blurRadius: 3),
    BoxShadow(color: Color(0x2424160F), offset: Offset(0, 6), blurRadius: 16),
  ];
}
