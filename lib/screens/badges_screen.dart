import 'package:flutter/material.dart';

import '../main.dart';
import '../models.dart';

/// "Moje odznaki": statystyki meldowań i wszystkie odznaki (zdobyte i do zdobycia).
class BadgesScreen extends StatefulWidget {
  const BadgesScreen({super.key});

  @override
  State<BadgesScreen> createState() => _BadgesScreenState();
}

class _BadgesScreenState extends State<BadgesScreen> {
  List<FanBadge> _badges = [];
  Map<String, DateTime> _earned = {};
  int _total = 0;
  int _away = 0;
  int _stadiums = 0;
  int _season = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = supabase.auth.currentUser!.id;
    try {
      final badgeRows = await supabase
          .from('badges')
          .select('code, name, description, icon')
          .order('sort');
      final earnedRows = await supabase
          .from('user_badges')
          .select('badge_code, earned_at')
          .eq('user_id', uid);
      final checkinRows = await supabase
          .from('checkins')
          .select('is_away, stadium_club_id, created_at');

      final year = DateTime.now().year;
      final stadiums = <int>{};
      var away = 0;
      var season = 0;
      for (final c in checkinRows) {
        if (c['is_away'] == true) away++;
        stadiums.add((c['stadium_club_id'] as num).toInt());
        final created = DateTime.parse(c['created_at'] as String).toLocal();
        if (created.year == year) season++;
      }

      if (!mounted) return;
      setState(() {
        _badges = badgeRows.map(FanBadge.fromMap).toList();
        _earned = {
          for (final e in earnedRows)
            e['badge_code'] as String:
                DateTime.parse(e['earned_at'] as String).toLocal(),
        };
        _total = checkinRows.length;
        _away = away;
        _stadiums = stadiums.length;
        _season = season;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Nie udało się wczytać odznak. Pociągnij w dół, by odświeżyć.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final earnedCount = _badges.where((b) => _earned.containsKey(b.code)).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Moje odznaki')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? ListView(children: const [
                SizedBox(height: 200),
                Center(child: CircularProgressIndicator()),
              ])
            : ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                children: [
                  if (_error != null)
                    Padding(
                        padding: const EdgeInsets.all(12), child: Text(_error!)),
                  Row(
                    children: [
                      _Stat(label: 'Mecze', value: _total),
                      _Stat(label: 'Wyjazdy', value: _away),
                      _Stat(label: 'Stadiony', value: _stadiums),
                      _Stat(label: 'W tym sezonie', value: _season),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    child: Text(
                        'Meldujesz się w pokoju meczu, będąc na stadionie (do 1 km), '
                        'od 3 godzin przed meczem.'),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                    child: Text('Zdobyte: $earnedCount z ${_badges.length}',
                        style: Theme.of(context).textTheme.titleSmall),
                  ),
                  ..._badges.map((b) => _BadgeTile(
                        badge: b,
                        earnedAt: _earned[b.code],
                      )),
                ],
              ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Card(
        margin: const EdgeInsets.all(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          child: Column(
            children: [
              Text('$value',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(color: scheme.primary)),
              const SizedBox(height: 2),
              Text(label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge, this.earnedAt});
  final FanBadge badge;
  final DateTime? earnedAt;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final earned = earnedAt != null;
    final d = earnedAt;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      color: earned ? scheme.primaryContainer : null,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor:
              earned ? scheme.primary : scheme.surfaceContainerHighest,
          foregroundColor: earned ? scheme.onPrimary : scheme.outline,
          child: Icon(earned ? badge.iconData : Icons.lock_outline),
        ),
        title: Text(badge.name,
            style: TextStyle(
                fontWeight: FontWeight.w600,
                color: earned ? null : scheme.onSurfaceVariant)),
        subtitle: Text(d != null
            ? 'Zdobyta ${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}'
            : badge.description),
      ),
    );
  }
}
