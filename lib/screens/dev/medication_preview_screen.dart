import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../widgets/organisms/add_medication_form.dart';
import '../../widgets/organisms/caregiver_bottom_navigation.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';
import '../../widgets/organisms/medication_list.dart';

/// Exercises C3 and C4 with a repository scoped to the design preview.
class MedicationPreviewScreen extends StatefulWidget {
  const MedicationPreviewScreen({super.key});

  @override
  State<MedicationPreviewScreen> createState() =>
      _MedicationPreviewScreenState();
}

class _MedicationPreviewScreenState extends State<MedicationPreviewScreen> {
  final _repository = GranPalRepository(InMemoryGranPalDatabase());
  late final Future<void> _loaded;

  @override
  void initState() {
    super.initState();
    _loaded = _repository.initialize();
  }

  @override
  void dispose() {
    _repository.dispose();
    super.dispose();
  }

  Future<void> _openForm() async {
    final draft = await Navigator.of(context).push<MedicationDraft>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: const GranPalTopAppBar.subpage(title: 'Add medication'),
          body: AddMedicationForm(
            onSave: (draft) {
              if (ModalRoute.isCurrentOf(context) == true) {
                Navigator.of(context).pop(draft);
              }
            },
          ),
        ),
      ),
    );
    if (!mounted || draft == null) return;

    await _repository.addMedication(
      name: draft.name,
      dosage: draft.dosage,
      scheduledHour: draft.reminderTime.hour,
      scheduledMinute: draft.reminderTime.minute,
      frequency: draft.frequency,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const GranPalTopAppBar(title: 'Medications'),
      bottomNavigationBar: const CaregiverBottomNavigation(
        selectedDestination: CaregiverDestination.medications,
      ),
      body: FutureBuilder<void>(
        future: _loaded,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Could not load sample medications.'),
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListenableBuilder(
            listenable: _repository,
            builder: (context, child) => MedicationList(
              medications: _repository.activeMedications,
              elderName: _repository.activeElder.name,
              suggestion: _repository.reminderSuggestions.firstOrNull,
              onAddMedication: _openForm,
            ),
          );
        },
      ),
    );
  }
}
