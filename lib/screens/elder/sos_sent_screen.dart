import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../widgets/organisms/elder_sos_details.dart';
import '../../widgets/organisms/granpal_action_dialog.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';

/// E5 displays the stored alert and advances local simulated receipts.
class SosSentScreen extends StatefulWidget {
  const SosSentScreen({
    super.key,
    required this.repository,
    required this.alert,
    required this.onCallContact,
  });

  final GranPalRepository repository;
  final AlertEvent alert;
  final void Function(BuildContext, Caregiver) onCallContact;

  @override
  State<SosSentScreen> createState() => _SosSentScreenState();
}

class _SosSentScreenState extends State<SosSentScreen> {
  static const _deliveryStep = Duration(seconds: 2);

  Timer? _deliveryTimer;
  Future<void>? _deliveryWrite;
  bool _cancelling = false;
  String? _errorText;

  AlertEvent get _alert =>
      widget.repository.alerts
          .where((event) => event.id == widget.alert.id)
          .firstOrNull ??
      widget.alert;

  @override
  void initState() {
    super.initState();
    _scheduleDelivery();
  }

  @override
  void dispose() {
    _deliveryTimer?.cancel();
    super.dispose();
  }

  void _scheduleDelivery() {
    final alert = _alert;
    if (!alert.isActive ||
        !alert.deliveries.any(
          (receipt) => receipt.status != DeliveryStatus.seen,
        )) {
      return;
    }

    _deliveryTimer = Timer(_deliveryStep, () {
      _deliveryWrite = _advanceDelivery();
    });
  }

  Future<void> _advanceDelivery() async {
    final alert = _alert;
    if (_cancelling || !alert.isActive) return;
    final next = [
      for (final receipt in alert.deliveries)
        receipt.copyWith(
          status: switch (receipt.status) {
            DeliveryStatus.sending => DeliveryStatus.delivered,
            DeliveryStatus.delivered ||
            DeliveryStatus.seen => DeliveryStatus.seen,
          },
        ),
    ];
    try {
      await widget.repository.updateAlertDeliveries(alert.id, next);
      if (mounted && !_cancelling && _errorText != null) {
        setState(() => _errorText = null);
      }
    } on Exception {
      if (mounted && !_cancelling) {
        setState(() => _errorText = 'Could not refresh delivery status.');
      }
    }
    if (mounted && !_cancelling) _scheduleDelivery();
  }

  Future<void> _confirmCancellation() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const GranPalActionDialog(
        title: 'Are you safe?',
        message: 'Cancelling marks this alert as a false alarm.',
        elderSized: true,
        choices: [
          (label: "Yes, I'm fine", value: true),
          (label: 'Keep alert', value: false),
        ],
      ),
    );
    if (confirmed != true || !mounted || _cancelling) return;

    setState(() => _cancelling = true);
    _deliveryTimer?.cancel();
    try {
      await _deliveryWrite;
      if (!mounted) return;
      await widget.repository.cancelActiveSos(alertId: widget.alert.id);
      if (mounted) Navigator.of(context).pop();
    } on Exception {
      if (!mounted) return;
      setState(() {
        _cancelling = false;
        _errorText = 'Could not cancel the alert. Try again.';
      });
      _scheduleDelivery();
    }
  }

  Future<void> _simulate112() async {
    await showDialog<bool>(
      context: context,
      builder: (_) => const GranPalActionDialog(
        title: '112 call simulation',
        message: 'This is a demo. No call is placed.',
        elderSized: true,
        choices: [(label: 'Return to alert', value: true)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_cancelling,
      child: Scaffold(
        appBar: const GranPalTopAppBar.subpage(title: 'SOS sent'),
        body: SafeArea(
          top: false,
          child: ListenableBuilder(
            listenable: widget.repository,
            builder: (context, _) {
              final contact = widget.repository.primaryCaregiver;
              return ElderSosDetails(
                alert: _alert,
                contactName: contact?.name,
                onCallContact: _cancelling || contact?.phoneNumber == null
                    ? null
                    : () => widget.onCallContact(context, contact!),
                onCall112: _cancelling ? null : _simulate112,
                onCancel: _cancelling ? null : _confirmCancellation,
                errorText: _errorText,
              );
            },
          ),
        ),
      ),
    );
  }
}
