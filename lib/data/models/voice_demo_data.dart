import 'medication.dart';

/// Action triggered by a simulated voice phrase on E2, E3, or E4.
enum VoiceCommandAction {
  callFamily,
  sendSos,
  confirmOk,
  confirmMedicationTaken,
  snoozeMedication,
}

/// Simulated voice reply / suggestion chip item matching Figma E2, E3, and E4.
class VoicePromptOption {
  const VoicePromptOption({required this.phrase, required this.action});

  final String phrase;
  final VoiceCommandAction action;
}

/// Sample prefilled medication input matching C4 ("Add medication" form).
class SampleMedicationInput {
  const SampleMedicationInput({
    required this.name,
    required this.dosage,
    required this.hour,
    required this.minute,
    required this.frequency,
  });

  final String name;
  final String dosage;
  final int hour;
  final int minute;
  final MedicationFrequency frequency;
}
