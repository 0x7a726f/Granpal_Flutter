import 'package:material_ui/material_ui.dart';

import '../../data/models/location_snapshot.dart';
import 'granpal_info_card.dart';

class CaregiverLocationCard extends StatelessWidget {
  const CaregiverLocationCard({super.key, required this.location});

  final LocationSnapshot? location;

  @override
  Widget build(BuildContext context) => GranPalInfoCard(
    overline: 'Last known location',
    title: location?.label ?? 'Location unavailable',
    subtitle:
        location?.relativeUpdatedLabel() ?? 'No location has been shared.',
    icon: Icons.location_on_outlined,
  );
}
