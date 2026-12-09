import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';

enum DemoAction {
  switchRole('Switch role (keep data)'),
  reset('Reset demo data'),
  fall('Trigger fall'),
  medication('Trigger medication reminder'),
  caregiverAlert('Trigger caregiver alert'),
  designGallery('Design gallery');

  const DemoAction(this.label);

  final String label;
}

Future<DemoAction?> showDemoControls(
  BuildContext context, {
  required AppRole role,
}) {
  final actions = [
    DemoAction.switchRole,
    DemoAction.reset,
    if (role == AppRole.elder) ...[DemoAction.fall, DemoAction.medication],
    if (role == AppRole.caregiver) DemoAction.caregiverAlert,
    if (kDebugMode) DemoAction.designGallery,
  ];

  return showDialog<DemoAction>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Demo Controls'),
      children: [
        for (final action in actions)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, action),
            child: Text(action.label),
          ),
      ],
    ),
  );
}

Future<bool?> confirmDemoReset(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Reset demo data?'),
    content: const Text(
      'Saved changes will be removed and the original demo data restored.',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: const Text('Reset'),
      ),
    ],
  ),
);

Future<Medication?> chooseDemoMedication(
  BuildContext context,
  List<Medication> medications,
) => showDialog<Medication>(
  context: context,
  builder: (context) => SimpleDialog(
    title: const Text('Choose a medication'),
    children: [
      if (medications.isEmpty)
        const Padding(
          padding: EdgeInsets.all(GranPalSpacing.screenMargin),
          child: Text('There are no unconfirmed medications today.'),
        ),
      for (final medication in medications)
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, medication),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(medication.name, style: GranPalTextStyles.title),
              Text('${medication.formattedTime} · ${medication.dosage}'),
            ],
          ),
        ),
    ],
  ),
);

/// Manual fall prompt for Demo Controls. Both choices reuse the shared store.
Future<bool?> showDemoFallCheck(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Are you okay?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GranPalActionButton(
          label: "I'm OK",
          size: ActionButtonSize.large,
          onPressed: () => Navigator.pop(context, true),
        ),
        const SizedBox(height: GranPalSpacing.space8),
        GranPalActionButton(
          label: 'I need help',
          size: ActionButtonSize.large,
          style: ActionButtonStyle.secondary,
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    ),
    scrollable: true,
  ),
);
