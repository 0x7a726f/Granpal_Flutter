/// Role selected by the user during first-run setup (S0) or Demo Controls.
enum AppRole {
  elder('elder', 'I want help and reminders'),
  caregiver('caregiver', 'I look after a loved one');

  const AppRole(this.storageKey, this.label);

  /// Stable string value used in `shared_preferences` and SQLite.
  final String storageKey;

  /// Label displayed on the S0 Role selection screen.
  final String label;

  static AppRole? fromStorageKey(String? value) {
    if (value == null) return null;
    for (final role in AppRole.values) {
      if (role.storageKey == value) return role;
    }
    return null;
  }
}
