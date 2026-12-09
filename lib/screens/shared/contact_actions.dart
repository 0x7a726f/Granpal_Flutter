import 'package:material_ui/material_ui.dart';

import '../../data/models/location_snapshot.dart';
import '../../services/maps_directions.dart';
import '../../services/phone_dialer.dart';

Future<void> openContactDialer(
  BuildContext context,
  String name,
  String number,
) async {
  if (await PhoneDialer.open(number) || !context.mounted) return;
  await _showContactDetail(context, 'Call $name', number);
}

Future<void> openLocationDirections(
  BuildContext context,
  LocationSnapshot location,
) async {
  if (await MapsDirections.open(location) || !context.mounted) return;
  await _showContactDetail(
    context,
    'Google Maps directions',
    MapsDirections.urlFor(location).toString(),
  );
}

Future<void> _showContactDetail(
  BuildContext context,
  String title,
  String detail,
) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(title),
    content: SelectableText(detail),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  ),
);
