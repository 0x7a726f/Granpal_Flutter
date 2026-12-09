import 'package:material_ui/material_ui.dart';

import '../../data/repositories/granpal_repository.dart';
import '../../theme/theme.dart';
import '../../widgets/molecules/medication_dose_card.dart';
import '../../widgets/organisms/caregiver_bottom_navigation.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';
import '../../widgets/organisms/medication_list.dart';
import 'add_medication_screen.dart';

/// Caregiver navigation for the C1–C3 medication flow.
class CaregiverHomeScreen extends StatefulWidget {
  const CaregiverHomeScreen({
    super.key,
    required this.repository,
    required this.onOpenDemoControls,
  });

  final GranPalRepository repository;
  final VoidCallback onOpenDemoControls;

  @override
  State<CaregiverHomeScreen> createState() => _CaregiverHomeScreenState();
}

class _CaregiverHomeScreenState extends State<CaregiverHomeScreen> {
  CaregiverDestination _destination = CaregiverDestination.home;

  void _openForm() {
    if (ModalRoute.isCurrentOf(context) != true) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AddMedicationScreen(repository: widget.repository),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repository = widget.repository;
    final elderName = repository.activeElder.name;
    final showSchedule = _destination == CaregiverDestination.medications;

    return Scaffold(
      appBar: GranPalTopAppBar(
        title: showSchedule ? 'Medications' : 'GranPal',
        onTitleLongPress: widget.onOpenDemoControls,
      ),
      bottomNavigationBar: CaregiverBottomNavigation(
        selectedDestination: _destination,
        enabledDestinations: const {
          CaregiverDestination.home,
          CaregiverDestination.medications,
        },
        onDestinationSelected: (destination) {
          setState(() => _destination = destination);
        },
      ),
      body: SafeArea(
        top: false,
        child: IndexedStack(
          index: showSchedule ? 1 : 0,
          children: [
            ListView(
              padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
              children: [
                Text(
                  elderName,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                if (repository.nextMedication case final medication?) ...[
                  const SizedBox(height: GranPalSpacing.space16),
                  MedicationDoseCard(
                    medication: medication,
                    elderName: elderName,
                  ),
                ],
              ],
            ),
            MedicationList(
              medications: repository.activeMedications,
              elderName: elderName,
              onAddMedication: _openForm,
            ),
          ],
        ),
      ),
    );
  }
}
