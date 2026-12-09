import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widget_previews.dart';
import 'package:material_ui/material_ui.dart';

import 'data/data.dart';
import 'data/repositories/sqflite_granpal_database.dart';
import 'screens/caregiver/caregiver_home_screen.dart';
import 'screens/dev/design_gallery_screen.dart';
import 'screens/elder/elder_home_screen.dart';
import 'screens/elder/medication_reminder_screen.dart';
import 'screens/shared/demo_controls.dart';
import 'screens/shared/role_selection_screen.dart';
import 'services/phone_dialer.dart';
import 'theme/theme.dart';

void main() {
  registerFontLicenses();
  final database = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? SqfliteGranPalDatabase()
      : null;
  runApp(GranPalApp(database: database));
}

/// Root widget for the GranPal Phase 3 Flutter demo.
///
/// UI components are built bottom-up following Atomic Design:
/// Tokens -> Atoms -> Molecules -> Organisms -> Templates -> Screens.
class GranPalApp extends StatefulWidget {
  const GranPalApp({super.key, this.database, this.clock});

  final GranPalDatabase? database;
  final DateTime Function()? clock;

  @override
  State<GranPalApp> createState() => _GranPalAppState();
}

class _GranPalAppState extends State<GranPalApp> {
  late final GranPalRepository _repository;
  late final Future<void> _loaded;
  late final AppLifecycleListener _lifecycle;
  late final DateTime Function() _clock;
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    _clock = widget.clock ?? DateTime.now;
    _repository = GranPalRepository(
      widget.database ?? InMemoryGranPalDatabase(),
      clock: _clock,
    );
    _loaded = _repository.initialize();
    _lifecycle = AppLifecycleListener(onResume: _checkMedicationDay);
    _scheduleMidnightRefresh();
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    _lifecycle.dispose();
    _repository.dispose();
    super.dispose();
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = _clock();
    final midnight = now.isUtc
        ? DateTime.utc(now.year, now.month, now.day + 1)
        : DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(midnight.difference(now), _checkMedicationDay);
  }

  void _checkMedicationDay() {
    unawaited(_refreshForNewDay());
    _scheduleMidnightRefresh();
  }

  Future<void> _refreshForNewDay() async {
    try {
      await _repository.refreshForNewDay();
    } on Exception catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack, library: 'GranPal'),
      );
    }
  }

  Future<void> _openDemoControls(BuildContext context) async {
    final role = _repository.selectedRole;
    if (role == null || ModalRoute.isCurrentOf(context) != true) return;
    final action = await showDemoControls(context, role: role);
    if (!context.mounted) return;

    try {
      switch (action) {
        case DemoAction.switchRole:
          await _repository.switchRoleKeepData();
        case DemoAction.reset:
          if (await confirmDemoReset(context) == true && context.mounted) {
            await _repository.resetDemoData();
          }
        case DemoAction.fall:
          final isOkay = await showDemoFallCheck(context);
          if (!context.mounted) return;
          if (isOkay == true) {
            await _repository.recordFallCheckOk();
          } else if (isOkay == false) {
            await _repository.triggerSos(
              type: AlertType.helpRequested,
              initialStatus: DeliveryStatus.delivered,
            );
          }
        case DemoAction.medication:
          await _repository.refreshForNewDay();
          if (!context.mounted) return;
          final medication = await chooseDemoMedication(
            context,
            _repository.unconfirmedMedications,
          );
          if (medication != null && context.mounted) {
            await _openMedicationReminder(context, medication);
          }
        case DemoAction.caregiverAlert:
          await _repository.triggerSos(initialStatus: DeliveryStatus.delivered);
        case DemoAction.designGallery:
          await Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => const DesignGalleryScreen()),
          );
        case null:
          break;
      }
    } on Exception {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Could not complete the demo action'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _openMedicationReminder(
    BuildContext context,
    Medication medication,
  ) async {
    if (ModalRoute.isCurrentOf(context) != true) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MedicationReminderScreen(
          medication: medication,
          onConfirm: () => _repository.confirmDose(medication.id),
          onLater: () => _repository.snoozeMedication(medication.id),
        ),
      ),
    );
  }

  Future<void> _callFamily(BuildContext context, Caregiver caregiver) async {
    final number = caregiver.phoneNumber;
    if (number == null || await PhoneDialer.open(number) || !context.mounted) {
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Call ${caregiver.name}'),
        content: SelectableText(number),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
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
              AppRole.elder => ElderHomeScreen(
                repository: _repository,
                onOpenDemoControls: () => _openDemoControls(context),
                onOpenReminder: (medication) =>
                    _openMedicationReminder(context, medication),
                onCallFamily: (caregiver) => _callFamily(context, caregiver),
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
