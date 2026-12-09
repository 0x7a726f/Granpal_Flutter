import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

enum CaregiverDestination {
  home('Home', Icons.home_outlined, Icons.home),
  location('Location', Icons.location_on_outlined, Icons.location_on),
  medications('Medications', Icons.medication_outlined, Icons.medication),
  more('More', Icons.more_horiz, Icons.more_horiz);

  const CaregiverDestination(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Caregiver Bottom Navigation (Figma 46:605).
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
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: GranPalColors.borderSubtle)),
      ),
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
              selectedIcon: Icon(destination.selectedIcon),
              label: destination.label,
              enabled: enabledDestinations.contains(destination),
            ),
        ],
      ),
    );
  }
}
