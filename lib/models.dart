import 'package:flutter/material.dart';

class Club {
  final int id;
  final String name;
  final String city;

  const Club({required this.id, required this.name, required this.city});

  factory Club.fromMap(Map<String, dynamic> m) => Club(
        id: (m['id'] as num).toInt(),
        name: m['name'] as String,
        city: m['city'] as String,
      );
}

class Profile {
  final String id;
  final String nick;
  final int? clubId;

  const Profile({required this.id, required this.nick, this.clubId});

  factory Profile.fromMap(Map<String, dynamic> m) => Profile(
        id: m['id'] as String,
        nick: m['nick'] as String,
        clubId: (m['club_id'] as num?)?.toInt(),
      );
}

class SpeedwayMatch {
  final int id;
  final int homeClubId;
  final int awayClubId;
  final String homeName;
  final String awayName;
  final String homeCity;
  final DateTime startsAt;
  final String? league;

  const SpeedwayMatch({
    required this.id,
    required this.homeClubId,
    required this.awayClubId,
    required this.homeName,
    required this.awayName,
    required this.homeCity,
    required this.startsAt,
    this.league,
  });

  factory SpeedwayMatch.fromMap(Map<String, dynamic> m) {
    final home = (m['home'] as Map?) ?? const {};
    final away = (m['away'] as Map?) ?? const {};
    return SpeedwayMatch(
      id: (m['id'] as num).toInt(),
      homeClubId: (m['home_club_id'] as num).toInt(),
      awayClubId: (m['away_club_id'] as num).toInt(),
      homeName: (home['name'] as String?) ?? '?',
      awayName: (away['name'] as String?) ?? '?',
      homeCity: (home['city'] as String?) ?? '',
      startsAt: DateTime.parse(m['starts_at'] as String).toLocal(),
      league: m['league'] as String?,
    );
  }

  String get title => '$homeName – $awayName';

  bool involves(int? clubId) =>
      clubId != null && (homeClubId == clubId || awayClubId == clubId);

  /// Meldowanie: od 3 h przed do 4 h po starcie (tak samo jak w bazie).
  bool get isCheckinOpen {
    final now = DateTime.now();
    return now.isAfter(startsAt.subtract(const Duration(hours: 3))) &&
        now.isBefore(startsAt.add(const Duration(hours: 4)));
  }

  /// Te same godziny co w bazie: od 12 h przed do 6 h po starcie.
  bool get isRoomOpen {
    final now = DateTime.now();
    return now.isAfter(startsAt.subtract(const Duration(hours: 12))) &&
        now.isBefore(startsAt.add(const Duration(hours: 6)));
  }
}

enum ReportKind {
  rain('rain', 'Pada', Icons.water_drop),
  dry('dry', 'Sucho', Icons.wb_sunny),
  watering('watering', 'Tor polewany', Icons.opacity),
  drying('drying', 'Osuszanie toru', Icons.air),
  queues('queues', 'Kolejki przy wejściu', Icons.groups),
  other('other', 'Inne', Icons.chat_bubble_outline);

  const ReportKind(this.code, this.label, this.icon);

  final String code;
  final String label;
  final IconData icon;

  static ReportKind fromCode(String code) =>
      ReportKind.values.firstWhere((k) => k.code == code,
          orElse: () => ReportKind.other);
}

class Report {
  final int id;
  final String userId;
  final String nick;
  final ReportKind kind;
  final String? note;
  final bool onSite;
  final DateTime createdAt;

  const Report({
    required this.id,
    required this.userId,
    required this.nick,
    required this.kind,
    required this.note,
    required this.onSite,
    required this.createdAt,
  });

  factory Report.fromMap(Map<String, dynamic> m) {
    final profile = m['profiles'] as Map?;
    return Report(
      id: (m['id'] as num).toInt(),
      userId: m['user_id'] as String,
      nick: (profile?['nick'] as String?) ?? 'kibic',
      kind: ReportKind.fromCode(m['kind'] as String),
      note: m['note'] as String?,
      onSite: m['on_site'] as bool? ?? false,
      createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
    );
  }
}

class FanBadge {
  final String code;
  final String name;
  final String description;
  final String icon;

  const FanBadge({
    required this.code,
    required this.name,
    required this.description,
    required this.icon,
  });

  factory FanBadge.fromMap(Map<String, dynamic> m) => FanBadge(
        code: m['code'] as String,
        name: m['name'] as String,
        description: m['description'] as String,
        icon: (m['icon'] as String?) ?? 'emoji_events',
      );

  IconData get iconData => _badgeIcons[icon] ?? Icons.emoji_events;
}

/// Nazwy ikon z tabeli badges -> ikony w aplikacji.
const Map<String, IconData> _badgeIcons = {
  'flag': Icons.flag,
  'directions_bus': Icons.directions_bus,
  'event_repeat': Icons.event_repeat,
  'local_fire_department': Icons.local_fire_department,
  'route': Icons.route,
  'explore': Icons.explore,
  'map': Icons.map,
  'military_tech': Icons.military_tech,
  'emoji_events': Icons.emoji_events,
  'star': Icons.star,
  'sports_motorsports': Icons.sports_motorsports,
};
