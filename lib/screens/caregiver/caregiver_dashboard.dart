import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/molecules/caregiver_location_card.dart';
import '../../widgets/molecules/medication_dose_card.dart';
import '../../widgets/organisms/granpal_elder_selector.dart';
import '../shared/contact_actions.dart';
import 'caregiver_invitations.dart';

/// C1 Care dashboard (Figma 182:7027) with the C1a person list (243:1025).
class CaregiverDashboard extends StatelessWidget {
  const CaregiverDashboard({
    super.key,
    required this.repository,
    required this.onViewLocation,
    required this.onViewAlerts,
  });

  final GranPalRepository repository;
  final VoidCallback onViewLocation;
  final VoidCallback onViewAlerts;

  /// "Connected · Updated 2 min ago" under the name in the Elder Selector.
  String _status(Person elder) {
    final location = elder.lastKnownLocation;
    if (location == null) return 'Connected';
    return 'Connected · '
        '${location.relativeUpdatedLabel(referenceTime: repository.now)}';
  }

  String _pickerLabel(Person person) =>
      person.invitationLink != null && !person.isAvailable
      ? '${person.name} · Invitation pending'
      : person.displayPickerLabel;

  /// Width of a standard Action Button with an icon and a one-line label:
  /// [startPadding], the 24 dp icon, an 8 dp gap, the label and 24 dp.
  static double _buttonWidth(
    BuildContext context,
    String label,
    double startPadding,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: GranPalTextStyles.labelDefault),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return startPadding +
        GranPalSpacing.space24 +
        GranPalSizes.icon +
        GranPalSpacing.space8 +
        width;
  }

  @override
  Widget build(BuildContext context) {
    final elder = repository.activeElder;
    final phone = elder.phoneNumber;

    GranPalActionButton viewAlerts({bool compact = false}) =>
        GranPalActionButton(
          label: 'View alerts',
          icon: Icons.notifications_none,
          style: ActionButtonStyle.secondary,
          compact: compact,
          onPressed: onViewAlerts,
        );
    GranPalActionButton callElder({bool compact = false}) =>
        GranPalActionButton(
          label: 'Call ${elder.name}',
          icon: Icons.call_outlined,
          compact: compact,
          onPressed: phone == null
              ? null
              : () => openContactDialer(context, elder.name, phone),
        );

    return ListView(
      padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
      children: [
        const Text('Care dashboard', style: GranPalTextStyles.headline),
        const SizedBox(height: GranPalSpacing.space16),
        GranPalElderSelector(
          name: elder.name,
          status: _status(elder),
          people: [
            for (final person in repository.people)
              (label: _pickerLabel(person), selected: person.id == elder.id),
          ],
          onAddPerson: () =>
              openCaregiverInvitation(context, repository, forOlderAdult: true),
        ),
        const SizedBox(height: GranPalSpacing.space16),
        Text(
          'Latest location',
          style: GranPalTextStyles.overline.copyWith(
            color: GranPalColors.textSecondary,
          ),
        ),
        const SizedBox(height: GranPalSpacing.space8),
        CaregiverLocationCard(
          location: elder.lastKnownLocation,
          now: repository.now,
          onTap: onViewLocation,
        ),
        if (repository.nextMedication case final medication?) ...[
          const SizedBox(height: GranPalSpacing.space16),
          MedicationDoseCard(medication: medication, elderName: elder.name),
        ],
        const SizedBox(height: GranPalSpacing.space16),
        // Side by side as in Figma when both labels fit on one line;
        // stacked otherwise (narrow phone or large text).
        // Side by side as in Figma. If a label would wrap, the buttons use
        // Material's 16 dp icon padding; if it still wraps, they stack.
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = GranPalSpacing.space12;
            final half = (constraints.maxWidth - gap) / 2;
            final labels = ['View alerts', 'Call ${elder.name}'];
            bool fit(double startPadding) => labels.every(
              (label) => _buttonWidth(context, label, startPadding) <= half,
            );
            final compact = !fit(GranPalSpacing.space24);
            if (compact && !fit(GranPalSpacing.space16)) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  viewAlerts(),
                  const SizedBox(height: gap),
                  callElder(),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: viewAlerts(compact: compact)),
                const SizedBox(width: gap),
                Expanded(child: callElder(compact: compact)),
              ],
            );
          },
        ),
      ],
    );
  }
}
