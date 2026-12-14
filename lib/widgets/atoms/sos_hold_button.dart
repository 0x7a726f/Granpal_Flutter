import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/seed/granpal_seed_data.dart';
import '../../services/vibration.dart';
import '../../theme/theme.dart';

/// Requires a continuous hold for touch input. Accessible activation opens a
/// separate confirmation so keyboard and screen-reader users can act safely.
class SosHoldButton extends StatefulWidget {
  const SosHoldButton({
    super.key,
    required this.onHeld,
    required this.onAccessibleActivate,
    this.vibrationEnabled = true,
  });

  final VoidCallback onHeld;
  final VoidCallback onAccessibleActivate;

  /// Mirrors Grandpa's C8 **Vibration** preference.
  final bool vibrationEnabled;

  @override
  State<SosHoldButton> createState() => _SosHoldButtonState();
}

class _SosHoldButtonState extends State<SosHoldButton>
    with SingleTickerProviderStateMixin {
  /// Inset of the largest square inside the 200 dp circle (≈ 29 dp).
  static const double _textInset =
      GranPalSizes.sos * (1 - 0.7071067811865476) / 2;

  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: GranPalDemoConstants.sosHoldDuration,
  );
  bool _holding = false;
  bool _focused = false;

  void _start(LongPressDownDetails details) {
    setState(() => _holding = true);
    _progress.forward(from: 0);
    if (widget.vibrationEnabled) {
      unawaited(
        GranPalVibration.vibrate(VibrationPattern.sosHold, owner: this),
      );
    }
  }

  void _cancel() {
    if (_holding) {
      unawaited(GranPalVibration.cancel(owner: this));
    }
    if (mounted) setState(() => _holding = false);
    _progress.reset();
  }

  void _held() {
    if (!_holding) return;
    _cancel();
    widget.onHeld();
  }

  @override
  void dispose() {
    unawaited(GranPalVibration.cancel(owner: this));
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FocusableActionDetector(
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onAccessibleActivate(),
          ),
        },
        child: Semantics(
          button: true,
          label: 'SOS',
          hint: 'Hold for 2 seconds or activate to confirm',
          onTap: widget.onAccessibleActivate,
          excludeSemantics: true,
          child: Listener(
            onPointerMove: (event) {
              const bounds = Rect.fromLTWH(
                0,
                0,
                GranPalSizes.sos,
                GranPalSizes.sos,
              );
              if (_holding && !bounds.contains(event.localPosition)) _cancel();
            },
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              gestures: {
                LongPressGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      LongPressGestureRecognizer
                    >(
                      () => LongPressGestureRecognizer(
                        duration: GranPalDemoConstants.sosHoldDuration,
                      ),
                      (recognizer) {
                        recognizer
                          ..onLongPressDown = _start
                          ..onLongPressCancel = _cancel
                          ..onLongPress = _held;
                      },
                    ),
              },
              child: SizedBox.square(
                dimension: GranPalSizes.sos,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    // Figma SOS Hold: Holding uses the darker pressed red.
                    color: _holding
                        ? GranPalColors.emergencyPressed
                        : GranPalColors.emergency,
                    border: _focused
                        ? Border.all(color: GranPalColors.textPrimary, width: 3)
                        : null,
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    fit: StackFit.expand,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(GranPalSpacing.space8),
                        child: AnimatedBuilder(
                          animation: _progress,
                          builder: (context, _) => CircularProgressIndicator(
                            value: _progress.value,
                            color: GranPalColors.textOnEmergency,
                          ),
                        ),
                      ),
                      // The text stays inside the square that fits in the
                      // circle and shrinks at the largest Android font sizes.
                      Padding(
                        padding: const EdgeInsets.all(_textInset),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'SOS',
                                style: GranPalTextStyles.display.copyWith(
                                  color: GranPalColors.textOnEmergency,
                                ),
                              ),
                              const SizedBox(height: GranPalSpacing.space8),
                              Text(
                                _holding ? 'Keep holding' : 'Hold 2 seconds',
                                textAlign: TextAlign.center,
                                style: GranPalTextStyles.labelDefault.copyWith(
                                  color: GranPalColors.textOnEmergency,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
