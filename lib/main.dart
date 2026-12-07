import 'package:flutter/widget_previews.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const GranPalApp());
}

/// Root widget for the GranPal Phase 3 Flutter demo.
///
/// UI components will be built bottom-up following Atomic Design:
/// Tokens -> Atoms -> Molecules -> Organisms -> Templates -> Screens.
class GranPalApp extends StatelessWidget {
  const GranPalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GranPal',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: .fromSeed(seedColor: const Color(0xFF40916C)),
      ),
      home: const GranPalStarterScreen(),
    );
  }
}

class GranPalStarterScreen extends StatelessWidget {
  const GranPalStarterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('GranPal')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: .center,
            children: [
              Text('GranPal · Phase 3', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 12),
              Text(
                'Ready to build bottom-up: Tokens → Atoms → Molecules → Organisms → Screens.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

@Preview(name: 'GranPal Starter', group: 'App', size: Size(412, 917))
Widget granPalStarterPreview() => const GranPalApp();
