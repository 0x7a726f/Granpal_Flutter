import 'package:flutter/widget_previews.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/dev/design_gallery_screen.dart';
import 'theme/theme.dart';

void main() {
  registerFontLicenses();
  runApp(const GranPalApp());
}

/// Root widget for the GranPal Phase 3 Flutter demo.
///
/// UI components are built bottom-up following Atomic Design:
/// Tokens -> Atoms -> Molecules -> Organisms -> Templates -> Screens.
class GranPalApp extends StatelessWidget {
  const GranPalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GranPal',
      debugShowCheckedModeBanner: false,
      theme: GranPalTheme.light(),
      // Temporary home until S0 role selection is built (step 5).
      home: const DesignGalleryScreen(),
    );
  }
}

@Preview(name: 'GranPal app', group: 'App', size: Size(412, 917))
Widget granPalAppPreview() => const GranPalApp();
