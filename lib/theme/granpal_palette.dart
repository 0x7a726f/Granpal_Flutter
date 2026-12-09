import 'package:material_ui/material_ui.dart';

/// GranPal raw palette (Figma "01 · Tokens" → Primitives, node 71:910).
///
/// These are the raw colour steps of Palette B. Components should not use
/// them directly: use the semantic roles in [GranPalColors] instead, exactly
/// as in Figma, where primitives are hidden from the colour pickers.
abstract final class GranPalPalette {
  // warm (neutrals with a warm brown tint)
  static const Color warm0 = Color(0xFFFFFFFF);
  static const Color warm50 = Color(0xFFFFFAF4);
  static const Color warm100 = Color(0xFFF8F0E6);
  static const Color warm200 = Color(0xFFEDE2D6);
  static const Color warm300 = Color(0xFFDCCDBE);
  static const Color warm400 = Color(0xFFBBA796);
  static const Color warm500 = Color(0xFF8C7A6B);
  static const Color warm600 = Color(0xFF6B5A4E);
  static const Color warm700 = Color(0xFF4E3D33);
  static const Color warm800 = Color(0xFF3E2723);
  static const Color warm900 = Color(0xFF24160F);

  // green (actions and success)
  static const Color green50 = Color(0xFFEEF8F1);
  static const Color green100 = Color(0xFFD8F3DC);
  static const Color green200 = Color(0xFFB7E4C7);
  static const Color green300 = Color(0xFF95D5B2);
  static const Color green400 = Color(0xFF74C69D);
  static const Color green500 = Color(0xFF52B788);
  static const Color green600 = Color(0xFF40916C);
  static const Color green700 = Color(0xFF2D6A4F);
  static const Color green800 = Color(0xFF1B4332);
  static const Color green900 = Color(0xFF081C15);

  // peach (warm backgrounds)
  static const Color peach50 = Color(0xFFFFF3E8);
  static const Color peach100 = Color(0xFFFCE8D6);
  static const Color peach200 = Color(0xFFF9D2B3);
  static const Color peach400 = Color(0xFFF6A766);

  // coral (brand accent)
  static const Color coral500 = Color(0xFFE8674A);

  // amber (warnings)
  static const Color amber50 = Color(0xFFFFF4DE);
  static const Color amber600 = Color(0xFFB26A00);
  static const Color amber800 = Color(0xFF7A4500);

  // red (danger and emergency)
  static const Color red50 = Color(0xFFFDECEA);
  static const Color red100 = Color(0xFFF9D3CF);
  static const Color red600 = Color(0xFFC62828);
  static const Color red700 = Color(0xFFB3261E);
  static const Color red800 = Color(0xFF8C1D18);
}
