import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../services/sos_delivery_simulator.dart';
import '../../widgets/organisms/elder_sos_details.dart';
import '../../widgets/organisms/granpal_action_dialog.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';
import 'call_112_simulation_screen.dart';

/// E5 (Figma 182:6736) shows the stored alert while [deliveries] advances
/// the simulated receipts. Like Figma, there is no Back arrow: the way out
/// is **Cancel – I’m fine**. Android Back still returns to E1, where
/// **View active SOS** reopens this screen; the receipts keep advancing.
class SosSentScreen extends StatefulWidget {
  const SosSentScreen({
    super.key,
    required this.repository,
    required this.deliveries,
    required this.alert,
    required this.onCallContact,
  });

  final GranPalRepository repository;
  final SosDeliverySimulator deliveries;
  final AlertEvent alert;
  final void Function(BuildContext, Caregiver) onCallContact;

  @override
  State<SosSentScreen> createState() => _SosSentScreenState();
}

class _SosSentScreenState extends State<SosSentScreen> {
  bool _cancelling = false;
  String? _errorText;

  AlertEvent get _alert =>
      widget.repository.alerts
          .where((event) => event.id == widget.alert.id)
          .firstOrNull ??
      widget.alert;

  Future<void> _confirmCancellation() async {
    final names = widget.repository.activeCaregiversSummary;
    final hasFamily = _alert.deliveries.isNotEmpty;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => GranPalActionDialog(
        title: 'Cancel the alert?',
        message: hasFamily
            ? 'We will tell $names that you are fine.'
            : 'We will save that you are fine.',
        elderSized: true,
        choices: const [
          (label: 'Yes, I’m fine', value: true),
          (label: 'No, keep the alert', value: false),
        ],
      ),
    );
    if (confirmed != true || !mounted || _cancelling) return;

    setState(() {
      _cancelling = true;
      _errorText = null;
    });
    try {
      // Wait for a receipt that is already saving, so it cannot reopen
      // the alert after it is cancelled.
      await widget.deliveries.stop();
      if (!mounted) return;
      await widget.repository.cancelActiveSos(alertId: widget.alert.id);
      if (mounted) Navigator.of(context).pop();
    } on Exception {
      if (!mounted) return;
      setState(() {
        _cancelling = false;
        _errorText = 'Could not cancel the alert. Try again.';
      });
      widget.deliveries.start(widget.alert.id);
    }
  }

  Future<void> _simulate112() => Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => const Call112SimulationScreen()),
  );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_cancelling,
      child: Scaffold(
        appBar: const GranPalTopAppBar(title: 'SOS sent'),
        body: SafeArea(
          top: false,
          child: ListenableBuilder(
            listenable: Listenable.merge([
              widget.repository,
              widget.deliveries,
            ]),
            builder: (context, _) {
              final contact = widget.repository.primaryCaregiver;
              return ElderSosDetails(
                alert: _alert,
                locationSharingEnabled:
                    widget.repository.activeElder.isLocationSharingEnabled,
                contactName: contact?.name,
                onCallContact: _cancelling || contact?.phoneNumber == null
                    ? null
                    : () => widget.onCallContact(context, contact!),
                onCall112: _cancelling ? null : _simulate112,
                onCancel: _cancelling ? null : _confirmCancellation,
                errorText:
                    _errorText ??
                    (widget.deliveries.failed
                        ? 'Could not refresh delivery status.'
                        : null),
              );
            },
          ),
        ),
      ),
    );
  }
}
