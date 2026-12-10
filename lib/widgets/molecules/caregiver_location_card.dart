import 'package:material_ui/material_ui.dart';

import '../../data/models/location_snapshot.dart';
import '../../theme/theme.dart';
import 'granpal_info_card.dart';

/// Last known place and its update time, on C1, C2 and C5.
///
/// Figma shows a Map Card here (map picture + this footer). Until the map
/// is added (Stage 9 follow-up in todo.md), the footer text sits in an Info
/// Card. The screen supplies the section heading ("Latest location").
class CaregiverLocationCard extends StatelessWidget {
  const CaregiverLocationCard({
    super.key,
    required this.location,
    required this.now,
    this.onTap,
  });

  final LocationSnapshot? location;

  /// The app clock, so "Updated 2 min ago" matches the rest of the app.
  final DateTime now;

  /// Opens the Location tab from C1.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GranPalInfoCard(
    title: location?.label ?? 'Location unavailable',
    subtitle:
        location?.relativeUpdatedLabel(referenceTime: now) ??
        'No location has been shared.',
    icon: Icons.location_on_outlined,
    onTap: onTap,
    trailing: onTap == null
        ? null
        : const Icon(Icons.chevron_right, color: GranPalColors.textSecondary),
  );
}
