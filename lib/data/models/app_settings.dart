import 'app_role.dart';

/// Persisted app preferences combining S0 role selection, C8 elder device
/// settings, and C9 caregiver notification settings.
class AppSettings {
  const AppSettings({
    this.selectedRole,
    this.selectedElderId = 'grandpa',
    this.voicePromptsEnabled = true,
    this.vibrationEnabled = true,
    this.missedMedicationAlertsEnabled = true,
    this.reminderSuggestionsEnabled = true,
  });

  /// Chosen role on this phone (`null` until user picks on S0).
  final AppRole? selectedRole;

  /// Currently selected older adult on the caregiver dashboard (`"grandpa"`).
  final String selectedElderId;

  /// C8: "Voice prompts — Read reminders aloud".
  final bool voicePromptsEnabled;

  /// C8: "Vibration — Vibrate with reminders".
  final bool vibrationEnabled;

  /// C9: "Fall alerts — Always on for safety" (cannot be disabled).
  bool get fallAlertsEnabled => true;

  /// C9: "SOS and help requests — Always on for safety" (cannot be disabled).
  bool get sosAlertsEnabled => true;

  /// C9: "Missed medication — A dose is not confirmed".
  final bool missedMedicationAlertsEnabled;

  /// C9: "Reminder suggestions — A new reminder time is suggested" (on by default).
  final bool reminderSuggestionsEnabled;

  AppSettings copyWith({
    AppRole? selectedRole,
    bool clearSelectedRole = false,
    String? selectedElderId,
    bool? voicePromptsEnabled,
    bool? vibrationEnabled,
    bool? missedMedicationAlertsEnabled,
    bool? reminderSuggestionsEnabled,
  }) {
    return AppSettings(
      selectedRole: clearSelectedRole
          ? null
          : (selectedRole ?? this.selectedRole),
      selectedElderId: selectedElderId ?? this.selectedElderId,
      voicePromptsEnabled: voicePromptsEnabled ?? this.voicePromptsEnabled,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      missedMedicationAlertsEnabled:
          missedMedicationAlertsEnabled ?? this.missedMedicationAlertsEnabled,
      reminderSuggestionsEnabled:
          reminderSuggestionsEnabled ?? this.reminderSuggestionsEnabled,
    );
  }

  Map<String, Object?> toMap() => {
    'selected_role': selectedRole?.storageKey,
    'selected_elder_id': selectedElderId,
    'voice_prompts_enabled': voicePromptsEnabled ? 1 : 0,
    'vibration_enabled': vibrationEnabled ? 1 : 0,
    'missed_medication_alerts_enabled': missedMedicationAlertsEnabled ? 1 : 0,
    'reminder_suggestions_enabled': reminderSuggestionsEnabled ? 1 : 0,
  };

  factory AppSettings.fromMap(Map<String, Object?> map) {
    return AppSettings(
      selectedRole: AppRole.fromStorageKey(map['selected_role'] as String?),
      selectedElderId: (map['selected_elder_id'] as String?) ?? 'grandpa',
      voicePromptsEnabled: ((map['voice_prompts_enabled'] as int?) ?? 1) == 1,
      vibrationEnabled: ((map['vibration_enabled'] as int?) ?? 1) == 1,
      missedMedicationAlertsEnabled:
          ((map['missed_medication_alerts_enabled'] as int?) ?? 1) == 1,
      reminderSuggestionsEnabled:
          ((map['reminder_suggestions_enabled'] as int?) ?? 1) == 1,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSettings &&
          selectedRole == other.selectedRole &&
          selectedElderId == other.selectedElderId &&
          voicePromptsEnabled == other.voicePromptsEnabled &&
          vibrationEnabled == other.vibrationEnabled &&
          missedMedicationAlertsEnabled ==
              other.missedMedicationAlertsEnabled &&
          reminderSuggestionsEnabled == other.reminderSuggestionsEnabled;

  @override
  int get hashCode => Object.hash(
    selectedRole,
    selectedElderId,
    voicePromptsEnabled,
    vibrationEnabled,
    missedMedicationAlertsEnabled,
    reminderSuggestionsEnabled,
  );
}
