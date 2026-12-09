import 'package:flutter/foundation.dart';
import 'package:flutter/widget_previews.dart';
import 'package:material_ui/material_ui.dart';

import 'data/data.dart';
import 'screens/caregiver/caregiver_home_screen.dart';
import 'screens/dev/design_gallery_screen.dart';
import 'screens/shared/role_selection_screen.dart';
import 'theme/theme.dart';
import 'widgets/organisms/granpal_top_app_bar.dart';

void main() {
  registerFontLicenses();
  runApp(const GranPalApp());
}

/// Root widget for the GranPal Phase 3 Flutter demo.
///
/// UI components are built bottom-up following Atomic Design:
/// Tokens -> Atoms -> Molecules -> Organisms -> Templates -> Screens.
class GranPalApp extends StatefulWidget {
  const GranPalApp({super.key});

  @override
  State<GranPalApp> createState() => _GranPalAppState();
}

enum _DemoAction { switchRole, designGallery }

class _GranPalAppState extends State<GranPalApp> {
  final _repository = GranPalRepository(InMemoryGranPalDatabase());
  late final Future<void> _loaded;

  @override
  void initState() {
    super.initState();
    _loaded = _repository.initialize();
  }

  @override
  void dispose() {
    _repository.dispose();
    super.dispose();
  }

  Future<void> _openDemoControls(BuildContext context) async {
    final action = await showDialog<_DemoAction>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Demo Controls'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, _DemoAction.switchRole),
            child: const Text('Switch role (keep data)'),
          ),
          if (kDebugMode)
            SimpleDialogOption(
              onPressed: () =>
                  Navigator.pop(context, _DemoAction.designGallery),
              child: const Text('Design gallery'),
            ),
        ],
      ),
    );
    if (!context.mounted) return;

    switch (action) {
      case _DemoAction.switchRole:
        await _repository.switchRoleKeepData();
      case _DemoAction.designGallery:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => const DesignGalleryScreen()),
        );
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GranPal',
      debugShowCheckedModeBanner: false,
      theme: GranPalTheme.light(),
      home: FutureBuilder<void>(
        future: _loaded,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Scaffold(
              body: Center(child: Text('Could not load GranPal.')),
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          return ListenableBuilder(
            listenable: _repository,
            builder: (context, _) => switch (_repository.selectedRole) {
              null => RoleSelectionScreen(
                onRoleSelected: _repository.selectRole,
              ),
              AppRole.caregiver => CaregiverHomeScreen(
                repository: _repository,
                onOpenDemoControls: () => _openDemoControls(context),
              ),
              AppRole.elder => Scaffold(
                appBar: GranPalTopAppBar(
                  title: 'GranPal',
                  onTitleLongPress: () => _openDemoControls(context),
                ),
                body: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
                    child: Text(
                      _repository.activeElder.name,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                ),
              ),
            },
          );
        },
      ),
    );
  }
}

@Preview(name: 'GranPal app', group: 'App', size: Size(412, 917))
Widget granPalAppPreview() => const GranPalApp();
