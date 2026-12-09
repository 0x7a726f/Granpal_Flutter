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

  @override
  Widget build(BuildContext context) {
    return NavigationBar(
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
    );
  }
}
