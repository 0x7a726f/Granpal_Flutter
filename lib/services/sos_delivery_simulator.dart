import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/data.dart';

/// Stand-in for SOS delivery to the caregivers' phones (the plan simulates
/// only this and the 112 call). It moves each receipt from Sending to
/// Delivered after [firstStep], then to Seen after [secondStep], like the
/// Figma Contact Row prototype. It keeps running when E5 is closed, so a
/// receipt never stays on Sending.
class SosDeliverySimulator extends ChangeNotifier {
  SosDeliverySimulator(
    this._repository, {
    this.firstStep = const Duration(seconds: 1),
    this.secondStep = const Duration(seconds: 2),
  });

  final GranPalRepository _repository;
  final Duration firstStep;
  final Duration secondStep;

  Timer? _timer;
  Future<void>? _write;
  String? _alertId;
  bool _failed = false;

  /// Whether the last delivery update could not be saved.
  bool get failed => _failed;

  /// Starts (or resumes, after a restart) the receipts of [alertId].
  void start(String alertId) {
    if (_alertId == alertId && _timer != null) return;
    _timer?.cancel();
    _alertId = alertId;
    _scheduleNext();
  }

  /// Stops the simulation and waits for a write that is already saving, so
  /// a cancellation is never overwritten by a late receipt.
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    _alertId = null;
    await _write;
  }

  AlertEvent? get _alert {
    final id = _alertId;
    if (id == null) return null;
    return _repository.alerts.where((alert) => alert.id == id).firstOrNull;
  }

  void _scheduleNext() {
    final alert = _alert;
    if (alert == null ||
        !alert.isActive ||
        alert.deliveries.every((r) => r.status == DeliveryStatus.seen)) {
      _timer = null;
      return;
    }
    final stillSending = alert.deliveries.any(
      (receipt) => receipt.status == DeliveryStatus.sending,
    );
    _timer = Timer(stillSending ? firstStep : secondStep, () {
      _write = _advance(alert.id);
    });
  }

  Future<void> _advance(String alertId) async {
    final alert = _alert;
    if (alert == null || alert.id != alertId || !alert.isActive) return;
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
      await _repository.updateAlertDeliveries(alert.id, next);
      _setFailed(false);
    } on Exception {
      _setFailed(true);
    }
    if (_alertId == alertId) _scheduleNext();
  }

  void _setFailed(bool value) {
    if (_failed == value) return;
    _failed = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
