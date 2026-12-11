import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

enum CaregiverDestination {
  home('Home', Icons.home_outlined),
  location('Location', Icons.location_on_outlined),
  medications('Medications', Icons.medication_outlined),
  more('More', Icons.more_horiz);

  const CaregiverDestination(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Caregiver Bottom Navigation (Figma 46:605). As in Figma, the active tab
/// keeps the same outline icon; only the green indicator and the colours
/// change. The white bar meets the screen without a divider line.
///
/// Labels grow with the phone's font size, but only until the longest one
/// ("Medications") still fits on one line in its quarter of the bar.
/// Flutter's own limit (130 %) is too much on a 411 dp phone: the word
/// broke into "Medication" and "s".
class CaregiverBottomNavigation extends StatelessWidget {
  const CaregiverBottomNavigation({
    super.key,
    required this.selectedDestination,
    this.onDestinationSelected,
    this.enabledDestinations = const {
      CaregiverDestination.home,
      CaregiverDestination.location,
      CaregiverDestination.medications,
      CaregiverDestination.more,
    },
  });

  final CaregiverDestination selectedDestination;
  final ValueChanged<CaregiverDestination>? onDestinationSelected;
  final Set<CaregiverDestination> enabledDestinations;

  /// Flutter's own limit for navigation labels.
  static const double flutterMaxLabelScale = 1.3;

  /// The largest text scale at which every label fits on one line when the
  /// bar is [barWidth] wide. Never below 100 %.
  static double maxLabelScale(BuildContext context, double barWidth) {
    final style = NavigationBarTheme.of(context).labelTextStyle
        ?.resolve({WidgetState.selected});
    final slotWidth = barWidth / CaregiverDestination.values.length;
    var widest = 0.0;
    for (final destination in CaregiverDestination.values) {
      final painter = TextPainter(
        text: TextSpan(text: destination.label, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    if (widest == 0) return flutterMaxLabelScale;
    return (slotWidth / widest).clamp(1.0, flutterMaxLabelScale);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: maxLabelScale(context, constraints.maxWidth),
        child: NavigationBar(
          selectedIndex: selectedDestination.index,
          onDestinationSelected: onDestinationSelected == null
              ? null
              : (index) =>
                    onDestinationSelected!(CaregiverDestination.values[index]),
          destinations: [
            for (final destination in CaregiverDestination.values)
              NavigationDestination(
                icon: Icon(destination.icon),
                label: destination.label,
                enabled: enabledDestinations.contains(destination),
              ),
          ],
        ),
      ),
    );
  }
}
