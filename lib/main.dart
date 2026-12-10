import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widget_previews.dart';
import 'package:material_ui/material_ui.dart';

import 'data/data.dart';
import 'data/repositories/sqflite_granpal_database.dart';
import 'screens/caregiver/caregiver_home_screen.dart';
import 'screens/dev/design_gallery_screen.dart';
import 'screens/elder/elder_home_screen.dart';
import 'screens/elder/fall_check_screen.dart';
import 'screens/elder/medication_reminder_screen.dart';
import 'screens/elder/sos_sent_screen.dart';
import 'screens/shared/demo_controls.dart';
import 'screens/shared/contact_actions.dart';
import 'screens/shared/role_selection_screen.dart';
import 'services/sos_delivery_simulator.dart';
import 'theme/theme.dart';
import 'widgets/organisms/granpal_action_dialog.dart';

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
  late final SosDeliverySimulator _deliveries;
  late final Future<void> _loaded;
  late final AppLifecycleListener _lifecycle;
  late final DateTime Function() _clock;
  Timer? _midnightTimer;
  bool _safetyFlowOpen = false;

  @override
  void initState() {
    super.initState();
    _clock = widget.clock ?? DateTime.now;
    _repository = GranPalRepository(
      widget.database ?? InMemoryGranPalDatabase(),
      clock: _clock,
    );
    _deliveries = SosDeliverySimulator(_repository);
    _loaded = _repository.initialize();
    _lifecycle = AppLifecycleListener(onResume: _checkMedicationDay);
    _scheduleMidnightRefresh();
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    _lifecycle.dispose();
    _deliveries.dispose();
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
          await _openSafetyFlow(context, checkForFall: true);
        case DemoAction.medication:
          await _repository.refreshForNewDay();
          if (!context.mounted) return;
          final medication = await chooseDemoMedication(
            context,
            _repository.unconfirmedMedications,
          );
          if (medication != null && context.mounted) {
            // The demo trigger stands for the reminder going off now.
            await _openMedicationReminder(context, medication, isDue: true);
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

  Future<void> _openSafetyFlow(
    BuildContext context, {
    bool checkForFall = false,
  }) async {
    if (_safetyFlowOpen ||
        _repository.selectedRole != AppRole.elder ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }

    _safetyFlowOpen = true;
    try {
      final navigator = Navigator.of(context);
      AlertEvent? alert;
      if (checkForFall) {
        final response = await navigator.push<FallResponse>(
          MaterialPageRoute(
            builder: (_) => FallCheckScreen(alertRecipients: _alertRecipients),
          ),
        );
        if (!context.mounted || response == null) return;
        if (response == FallResponse.okay) {
          await _repository.recordFallCheckOk();
          return;
        }
        alert = await _repository.triggerSos(
          type: response == FallResponse.timedOut
              ? AlertType.possibleFallNoResponse
              : AlertType.helpRequested,
        );
      }

      final currentAlert =
          alert ??
          _repository.activeEmergencyAlert ??
          await _repository.triggerSos();
      if (!context.mounted) return;
      // Receipts keep advancing after E5 is closed with Android Back.
      _deliveries.start(currentAlert.id);
      await navigator.push<void>(
        MaterialPageRoute(
          builder: (_) => SosSentScreen(
            repository: _repository,
            deliveries: _deliveries,
            alert: currentAlert,
            onCallContact: _callFamily,
          ),
        ),
      );
    } on Exception {
      if (!context.mounted) return;
      await showDialog<bool>(
        context: context,
        builder: (_) => const GranPalActionDialog(
          title: 'Could not save the demo alert',
          elderSized: true,
          choices: [(label: 'Close', value: true)],
        ),
      );
    } finally {
      _safetyFlowOpen = false;
    }
  }

  /// "Maria and Nikos", or `null` when no caregiver is connected yet.
  String? get _alertRecipients =>
      _repository.activeElderCaregivers.any((c) => !c.isPendingInvitation)
      ? _repository.activeCaregiversSummary
      : null;

  /// E4. From E1 a dose that is not due yet opens as an early reminder:
  /// Grandpa may confirm it now, and "Remind me at 14:00" saves nothing, so
  /// the caregiver keeps seeing Upcoming instead of Pending.
  Future<void> _openMedicationReminder(
    BuildContext context,
    Medication medication, {
    bool? isDue,
  }) async {
    if (ModalRoute.isCurrentOf(context) != true) return;
    final due = isDue ?? medication.isDueAt(_repository.now);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MedicationReminderScreen(
          medication: medication,
          isDue: due,
          onConfirm: () => _repository.confirmDose(medication.id),
          onLater: due
              ? () => _repository.snoozeMedication(medication.id)
              : () async {},
        ),
      ),
    );
  }

  Future<void> _callFamily(BuildContext context, Caregiver caregiver) async {
    final number = caregiver.phoneNumber;
    if (number != null) {
      await openContactDialer(context, caregiver.name, number);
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
              AppRole.elder => ElderHomeScreen(
                repository: _repository,
                onOpenDemoControls: () => _openDemoControls(context),
                onOpenReminder: (medication) =>
                    _openMedicationReminder(context, medication),
                onCallFamily: (caregiver) => _callFamily(context, caregiver),
                onStartSos: () => _openSafetyFlow(context),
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
