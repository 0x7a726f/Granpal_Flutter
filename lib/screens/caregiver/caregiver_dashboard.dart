import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/molecules/caregiver_location_card.dart';
import '../../widgets/molecules/medication_dose_card.dart';
import '../shared/contact_actions.dart';
import 'caregiver_invitations.dart';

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

  Future<void> _openPeople(BuildContext context) async {
    final addPerson = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
          children: [
            const Text('Choose a person', style: GranPalTextStyles.title),
            const SizedBox(height: GranPalSpacing.space12),
            for (final person in repository.people)
              ListTile(
                title: Text(person.name),
                subtitle: Text(
                  person.isAvailable
                      ? person.relationship
                      : person.invitationLink != null
                      ? 'Invitation pending'
                      : person.availabilityNote ?? 'Unavailable',
                ),
                enabled: person.id == repository.activeElder.id,
                selected: person.id == repository.activeElder.id,
                trailing: person.id == repository.activeElder.id
                    ? const Icon(Icons.check)
                    : null,
                onTap: person.id == repository.activeElder.id
                    ? () => Navigator.pop(context, false)
                    : null,
              ),
            const SizedBox(height: GranPalSpacing.space16),
            GranPalActionButton(
              label: 'Add a person',
              style: ActionButtonStyle.secondary,
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    );
    if (context.mounted && addPerson == true) {
      await openCaregiverInvitation(context, repository, forOlderAdult: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final elder = repository.activeElder;
    final phone = elder.phoneNumber;
    return ListView(
      padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton(
            onPressed: () => _openPeople(context),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text(elder.name)),
                const SizedBox(width: GranPalSpacing.space8),
                const Icon(Icons.keyboard_arrow_down),
              ],
            ),
          ),
        ),
        const SizedBox(height: GranPalSpacing.space16),
        CaregiverLocationCard(location: elder.lastKnownLocation),
        const SizedBox(height: GranPalSpacing.space8),
        GranPalActionButton(
          label: 'View location',
          style: ActionButtonStyle.secondary,
          onPressed: onViewLocation,
        ),
        if (repository.nextMedication case final medication?) ...[
          const SizedBox(height: GranPalSpacing.space16),
          MedicationDoseCard(medication: medication, elderName: elder.name),
        ],
        const SizedBox(height: GranPalSpacing.space16),
        GranPalActionButton(label: 'View alerts', onPressed: onViewAlerts),
        const SizedBox(height: GranPalSpacing.space8),
        GranPalActionButton(
          label: 'Call ${elder.name}',
          style: ActionButtonStyle.secondary,
          icon: Icons.call_outlined,
          onPressed: phone == null
              ? null
              : () => openContactDialer(context, elder.name, phone),
        ),
      ],
    );
  }
}
