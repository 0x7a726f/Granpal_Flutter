import 'location_snapshot.dart';

/// Older adult profile shown in the caregiver person picker (C1a),
/// add-person flow (C1b/C1c), dashboard (C1), and elder home (E1).
class Person {
  const Person({
    required this.id,
    required this.name,
    required this.relationship,
    this.phoneNumber,
    this.isAvailable = true,
    this.availabilityNote,
    this.isLocationSharingEnabled = true,
    this.lastKnownLocation,
    this.invitationLink,
  });

  final String id;
  final String name;
  final String relationship;
  final String? phoneNumber;

  /// Whether this person is actively connected in the demo (Grandpa = true;
  /// Grandma and Aunt Eleni = false per Phase 2 C1a / M3).
  final bool isAvailable;

  /// Optional status note shown when unavailable (e.g. "Unavailable" or
  /// "Invitation pending").
  final String? availabilityNote;

  /// Whether GPS location sharing (F1) is active on the older adult's device.
  final bool isLocationSharingEnabled;

  /// Latest known location for F1 / F6 / C1 / C2 / C5.
  final LocationSnapshot? lastKnownLocation;

  /// Generated invite link for newly invited older adults (C1b / C1c).
  final String? invitationLink;

  String get displayPickerLabel =>
      isAvailable ? name : '$name · ${availabilityNote ?? 'Unavailable'}';

  Person copyWith({
    String? id,
    String? name,
    String? relationship,
    String? phoneNumber,
    bool? isAvailable,
    String? availabilityNote,
    bool? isLocationSharingEnabled,
    LocationSnapshot? lastKnownLocation,
    String? invitationLink,
  }) {
    return Person(
      id: id ?? this.id,
      name: name ?? this.name,
      relationship: relationship ?? this.relationship,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      isAvailable: isAvailable ?? this.isAvailable,
      availabilityNote: availabilityNote ?? this.availabilityNote,
      isLocationSharingEnabled:
          isLocationSharingEnabled ?? this.isLocationSharingEnabled,
      lastKnownLocation: lastKnownLocation ?? this.lastKnownLocation,
      invitationLink: invitationLink ?? this.invitationLink,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'relationship': relationship,
    'phone_number': phoneNumber,
    'is_available': isAvailable ? 1 : 0,
    'availability_note': availabilityNote,
    'is_location_sharing_enabled': isLocationSharingEnabled ? 1 : 0,
    'invitation_link': invitationLink,
    if (lastKnownLocation != null) ...lastKnownLocation!.toMap(),
  };

  factory Person.fromMap(Map<String, Object?> map) {
    final hasLocation =
        map['location_label'] != null &&
        map['latitude'] != null &&
        map['longitude'] != null &&
        map['location_updated_at'] != null;

    return Person(
      id: map['id']! as String,
      name: map['name']! as String,
      relationship: map['relationship']! as String,
      phoneNumber: map['phone_number'] as String?,
      isAvailable: (map['is_available']! as int) == 1,
      availabilityNote: map['availability_note'] as String?,
      isLocationSharingEnabled:
          (map['is_location_sharing_enabled']! as int) == 1,
      lastKnownLocation: hasLocation ? LocationSnapshot.fromMap(map) : null,
      invitationLink: map['invitation_link'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Person &&
          id == other.id &&
          name == other.name &&
          relationship == other.relationship &&
          phoneNumber == other.phoneNumber &&
          isAvailable == other.isAvailable &&
          availabilityNote == other.availabilityNote &&
          isLocationSharingEnabled == other.isLocationSharingEnabled &&
          lastKnownLocation == other.lastKnownLocation &&
          invitationLink == other.invitationLink;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    relationship,
    phoneNumber,
    isAvailable,
    availabilityNote,
    isLocationSharingEnabled,
    lastKnownLocation,
    invitationLink,
  );

  @override
  String toString() => 'Person($id, $name, available: $isAvailable)';
}
