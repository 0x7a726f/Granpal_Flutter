import 'dart:convert';

import 'location_snapshot.dart';
import 'medication.dart';

/// Event kinds shown across E2, E5, E5a, C5, and C10.
enum AlertType {
  possibleFallNoResponse(
    'possible_fall_no_response',
    'Possible fall',
    'Possible fall · no response',
  ),
  possibleFallOk('possible_fall_ok', 'Possible fall', 'Possible fall'),
  sosSent('sos_sent', 'SOS', 'SOS alert'),
  sosCancelled('sos_cancelled', 'SOS cancelled', 'SOS cancelled'),

  /// A fall alert (no answer or "I need help") that Grandpa then cancelled
  /// on E5a. Kept apart from [sosCancelled] so C10 still says it was a fall.
  fallCancelled(
    'fall_cancelled',
    'Possible fall cancelled',
    'Possible fall cancelled',
  ),
  helpRequested(
    'help_requested',
    'Possible fall',
    'Possible fall · asked for help',
  ),
  missedMedication(
    'missed_medication',
    'Missed medication',
    'Missed medication',
  );

  const AlertType(this.storageKey, this.historyLabel, this.bannerLabel);

  final String storageKey;

  /// Compact label used in C10 history rows (e.g. "12:31 · Possible fall").
  final String historyLabel;

  /// Type label on the C5 Alert Banner and the caregiver banner (Figma 93:550:
  /// "Possible fall · no response", "SOS alert", "Possible fall · asked for
  /// help").
  final String bannerLabel;

  static AlertType fromStorageKey(String value) {
    for (final type in AlertType.values) {
      if (type.storageKey == value) return type;
    }
    return AlertType.sosSent;
  }
}

/// Visual/semantic tone matching GranPal status cards & badges.
enum AlertTone {
  danger('danger'),
  warning('warning'),
  success('success'),
  neutral('neutral');

  const AlertTone(this.storageKey);

  final String storageKey;

  static AlertTone fromStorageKey(String value) {
    for (final tone in AlertTone.values) {
      if (tone.storageKey == value) return tone;
    }
    return AlertTone.neutral;
  }
}

/// Notification delivery progression on E5 / E5a (Sending -> Delivered -> Seen).
enum DeliveryStatus {
  sending('sending', 'Sending'),
  delivered('delivered', 'Delivered'),
  seen('seen', 'Seen');

  const DeliveryStatus(this.storageKey, this.label);

  final String storageKey;
  final String label;

  static DeliveryStatus fromStorageKey(String value) {
    for (final status in DeliveryStatus.values) {
      if (status.storageKey == value) return status;
    }
    return DeliveryStatus.sending;
  }
}

/// Per-caregiver delivery receipt displayed on E5 ("Notified" card).
class AlertDeliveryReceipt {
  const AlertDeliveryReceipt({
    required this.caregiverId,
    required this.caregiverName,
    required this.caregiverInitial,
    required this.relationship,
    required this.status,
  });

  final String caregiverId;
  final String caregiverName;
  final String caregiverInitial;
  final String relationship;
  final DeliveryStatus status;

  AlertDeliveryReceipt copyWith({DeliveryStatus? status}) {
    return AlertDeliveryReceipt(
      caregiverId: caregiverId,
      caregiverName: caregiverName,
      caregiverInitial: caregiverInitial,
      relationship: relationship,
      status: status ?? this.status,
    );
  }

  Map<String, Object?> toJson() => {
    'caregiver_id': caregiverId,
    'caregiver_name': caregiverName,
    'caregiver_initial': caregiverInitial,
    'relationship': relationship,
    'status': status.storageKey,
  };

  factory AlertDeliveryReceipt.fromJson(Map<String, Object?> json) {
    return AlertDeliveryReceipt(
      caregiverId: json['caregiver_id']! as String,
      caregiverName: json['caregiver_name']! as String,
      caregiverInitial: json['caregiver_initial']! as String,
      relationship: json['relationship']! as String,
      status: DeliveryStatus.fromStorageKey(json['status']! as String),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AlertDeliveryReceipt &&
          caregiverId == other.caregiverId &&
          caregiverName == other.caregiverName &&
          caregiverInitial == other.caregiverInitial &&
          relationship == other.relationship &&
          status == other.status;

  @override
  int get hashCode => Object.hash(
    caregiverId,
    caregiverName,
    caregiverInitial,
    relationship,
    status,
  );
}

/// Safety, SOS, fall-check, or missed-medication event shown in C5, C10, and E5.
class AlertEvent {
  const AlertEvent({
    required this.id,
    required this.elderId,
    required this.type,
    required this.tone,
    required this.title,
    required this.subtitle,
    required this.timestamp,
    this.detailText,
    this.location,
    this.isActive = false,
    this.deliveries = const [],
  });

  final String id;
  final String elderId;
  final AlertType type;
  final AlertTone tone;
  final String title;
  final String subtitle;

  /// Longer explanation shown on C5 Emergency alert (e.g. "No answer to the
  /// safety check within 20 seconds.").
  final String? detailText;

  final DateTime timestamp;
  final LocationSnapshot? location;

  /// True while an SOS or unacknowledged fall emergency is actively open.
  final bool isActive;

  /// Caregiver notification receipts shown in E5's "Notified" card.
  final List<AlertDeliveryReceipt> deliveries;

  String get formattedTime => formatTime24h(timestamp.hour, timestamp.minute);

  /// Header line in C10 history cards (e.g. `"12:31 · Possible fall"`).
  String get historyHeader => '$formattedTime · ${type.historyLabel}';

  /// Day group heading in C10: `TODAY`, `YESTERDAY`, or the weekday name
  /// within the past week, as in Figma (243:1065). Older days add the date
  /// (`MONDAY 7 DEC`), so two Mondays never get the same heading; another
  /// year adds the year too.
  String daySectionLabel({DateTime? referenceTime}) {
    final now = (referenceTime ?? DateTime.now()).toLocal();
    final event = timestamp.toLocal();
    final today = DateTime.utc(now.year, now.month, now.day);
    final eventDay = DateTime.utc(event.year, event.month, event.day);
    final dayDiff = today.difference(eventDay).inDays;
    if (dayDiff == 0) return 'TODAY';
    if (dayDiff == 1) return 'YESTERDAY';
    const weekdays = [
      'MONDAY',
      'TUESDAY',
      'WEDNESDAY',
      'THURSDAY',
      'FRIDAY',
      'SATURDAY',
      'SUNDAY',
    ];
    final weekday = weekdays[event.weekday - 1];
    if (dayDiff > 1 && dayDiff < 7) return weekday;
    const months = [
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC',
    ];
    final date = '$weekday ${event.day} ${months[event.month - 1]}';
    return event.year == now.year ? date : '$date ${event.year}';
  }

  AlertEvent copyWith({
    String? id,
    String? elderId,
    AlertType? type,
    AlertTone? tone,
    String? title,
    String? subtitle,
    String? detailText,
    DateTime? timestamp,
    LocationSnapshot? location,
    bool? isActive,
    List<AlertDeliveryReceipt>? deliveries,
  }) {
    return AlertEvent(
      id: id ?? this.id,
      elderId: elderId ?? this.elderId,
      type: type ?? this.type,
      tone: tone ?? this.tone,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      detailText: detailText ?? this.detailText,
      timestamp: timestamp ?? this.timestamp,
      location: location ?? this.location,
      isActive: isActive ?? this.isActive,
      deliveries: deliveries ?? this.deliveries,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'elder_id': elderId,
    'type': type.storageKey,
    'tone': tone.storageKey,
    'title': title,
    'subtitle': subtitle,
    'detail_text': detailText,
    'timestamp': timestamp.toIso8601String(),
    'is_active': isActive ? 1 : 0,
    'deliveries_json': jsonEncode(deliveries.map((d) => d.toJson()).toList()),
    if (location != null) ...location!.toMap(),
  };

  factory AlertEvent.fromMap(Map<String, Object?> map) {
    final hasLocation =
        map['location_label'] != null &&
        map['latitude'] != null &&
        map['longitude'] != null &&
        map['location_updated_at'] != null;

    final rawDeliveries = map['deliveries_json'] as String?;
    final deliveries = rawDeliveries == null || rawDeliveries.isEmpty
        ? const <AlertDeliveryReceipt>[]
        : (jsonDecode(rawDeliveries) as List<dynamic>)
              .map(
                (item) =>
                    AlertDeliveryReceipt.fromJson(item as Map<String, Object?>),
              )
              .toList();

    return AlertEvent(
      id: map['id']! as String,
      elderId: map['elder_id']! as String,
      type: AlertType.fromStorageKey(map['type']! as String),
      tone: AlertTone.fromStorageKey(map['tone']! as String),
      title: map['title']! as String,
      subtitle: map['subtitle']! as String,
      detailText: map['detail_text'] as String?,
      timestamp: DateTime.parse(map['timestamp']! as String),
      location: hasLocation ? LocationSnapshot.fromMap(map) : null,
      isActive: (map['is_active']! as int) == 1,
      deliveries: deliveries,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! AlertEvent) return false;
    if (deliveries.length != other.deliveries.length) return false;
    for (var i = 0; i < deliveries.length; i++) {
      if (deliveries[i] != other.deliveries[i]) return false;
    }
    return id == other.id &&
        elderId == other.elderId &&
        type == other.type &&
        tone == other.tone &&
        title == other.title &&
        subtitle == other.subtitle &&
        detailText == other.detailText &&
        timestamp == other.timestamp &&
        location == other.location &&
        isActive == other.isActive;
  }

  @override
  int get hashCode => Object.hash(
    id,
    elderId,
    type,
    tone,
    title,
    subtitle,
    detailText,
    timestamp,
    location,
    isActive,
    Object.hashAll(deliveries),
  );
}
