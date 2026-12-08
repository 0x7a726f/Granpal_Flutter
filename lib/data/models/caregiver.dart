/// Connected caregiver / family member caring for an older adult
/// (shown in E1, E5, E5a, C7, C7a, C7b).
class Caregiver {
  const Caregiver({
    required this.id,
    required this.elderId,
    required this.name,
    required this.relationship,
    this.roleLabel = 'Caregiver',
    this.phoneNumber,
    this.isCurrentUser = false,
    this.isPendingInvitation = false,
    this.invitationLink,
  });

  final String id;
  final String elderId;
  final String name;
  final String relationship;
  final String roleLabel;
  final String? phoneNumber;

  /// Marks the active caregiver account on this phone ("Maria · You" in C7).
  final bool isCurrentUser;

  /// True for caregivers invited via C7a before accepting.
  final bool isPendingInvitation;

  final String? invitationLink;

  /// Single uppercase letter shown in avatar badges (e.g. "M", "N").
  String get initial =>
      name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();

  /// Display title in Connected people (C7): "Maria · You" or "Nikos".
  String get displayName => isCurrentUser ? '$name · You' : name;

  /// Subtitle in Connected people (C7): "Daughter · Caregiver".
  String get subtitle => isPendingInvitation
      ? '$relationship · Invitation sent'
      : '$relationship · $roleLabel';

  Caregiver copyWith({
    String? id,
    String? elderId,
    String? name,
    String? relationship,
    String? roleLabel,
    String? phoneNumber,
    bool? isCurrentUser,
    bool? isPendingInvitation,
    String? invitationLink,
  }) {
    return Caregiver(
      id: id ?? this.id,
      elderId: elderId ?? this.elderId,
      name: name ?? this.name,
      relationship: relationship ?? this.relationship,
      roleLabel: roleLabel ?? this.roleLabel,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      isCurrentUser: isCurrentUser ?? this.isCurrentUser,
      isPendingInvitation: isPendingInvitation ?? this.isPendingInvitation,
      invitationLink: invitationLink ?? this.invitationLink,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'elder_id': elderId,
    'name': name,
    'relationship': relationship,
    'role_label': roleLabel,
    'phone_number': phoneNumber,
    'is_current_user': isCurrentUser ? 1 : 0,
    'is_pending_invitation': isPendingInvitation ? 1 : 0,
    'invitation_link': invitationLink,
  };

  factory Caregiver.fromMap(Map<String, Object?> map) {
    return Caregiver(
      id: map['id']! as String,
      elderId: map['elder_id']! as String,
      name: map['name']! as String,
      relationship: map['relationship']! as String,
      roleLabel: (map['role_label'] as String?) ?? 'Caregiver',
      phoneNumber: map['phone_number'] as String?,
      isCurrentUser: (map['is_current_user']! as int) == 1,
      isPendingInvitation: (map['is_pending_invitation']! as int) == 1,
      invitationLink: map['invitation_link'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Caregiver &&
          id == other.id &&
          elderId == other.elderId &&
          name == other.name &&
          relationship == other.relationship &&
          roleLabel == other.roleLabel &&
          phoneNumber == other.phoneNumber &&
          isCurrentUser == other.isCurrentUser &&
          isPendingInvitation == other.isPendingInvitation &&
          invitationLink == other.invitationLink;

  @override
  int get hashCode => Object.hash(
    id,
    elderId,
    name,
    relationship,
    roleLabel,
    phoneNumber,
    isCurrentUser,
    isPendingInvitation,
    invitationLink,
  );

  @override
  String toString() => 'Caregiver($id, $name, $relationship)';
}
