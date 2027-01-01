import 'package:flutter/material.dart';

import '../config.dart';
import '../format.dart';
import '../main.dart';
import '../models.dart';
import 'badges_screen.dart';
import 'match_room_screen.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen(
      {super.key, required this.profile, required this.onProfileChanged});

  final Profile profile;
  final Future<void> Function() onProfileChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<SpeedwayMatch> _matches = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final since = DateTime.now()
          .subtract(const Duration(hours: 6))
          .toUtc()
          .toIso8601String();
      final rows = await supabase
          .from('matches')
          .select('id, starts_at, league, home_club_id, away_club_id, '
              'home:clubs!matches_home_club_id_fkey(name, city), '
              'away:clubs!matches_away_club_id_fkey(name, city)')
          .gte('starts_at', since)
          .order('starts_at')
          .limit(100);
      if (!mounted) return;
      setState(() {
        _matches = rows.map(SpeedwayMatch.fromMap).toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Nie udało się wczytać meczów. Pociągnij w dół, by odświeżyć.';
      });
    }
  }

  void _openProfile() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ProfileScreen(
        existing: widget.profile,
        onSaved: widget.onProfileChanged,
      ),
    ));
  }

  void _openMatch(SpeedwayMatch m) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => MatchRoomScreen(match: m),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final clubId = widget.profile.clubId;
    final mine = _matches.where((m) => m.involves(clubId)).toList();
    final others = _matches.where((m) => !m.involves(clubId)).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppConfig.appName),
        actions: [
          IconButton(
            tooltip: 'Moje odznaki',
            icon: const Icon(Icons.emoji_events_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const BadgesScreen()),
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'profile') _openProfile();
              if (v == 'logout') supabase.auth.signOut();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                  value: 'profile',
                  child: Text('Profil (${widget.profile.nick})')),
              const PopupMenuItem(value: 'logout', child: Text('Wyloguj')),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? ListView(children: const [
                SizedBox(height: 200),
                Center(child: CircularProgressIndicator()),
              ])
            : ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  if (_error != null)
                    Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(_error!)),
                  if (_error == null && _matches.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Brak nadchodzących meczów.'),
                    ),
                  if (mine.isNotEmpty) ...[
                    const _SectionTitle('Mecze Twojego klubu'),
                    ...mine.map((m) => _MatchTile(
                        match: m, highlight: true, onTap: () => _openMatch(m))),
                  ],
                  if (others.isNotEmpty) ...[
                    _SectionTitle(
                        mine.isEmpty ? 'Nadchodzące mecze' : 'Pozostałe mecze'),
                    ...others.map((m) =>
                        _MatchTile(match: m, onTap: () => _openMatch(m))),
                  ],
                ],
              ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Text(text,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(color: Theme.of(context).colorScheme.primary)),
    );
  }
}

class _MatchTile extends StatelessWidget {
  const _MatchTile(
      {required this.match, required this.onTap, this.highlight = false});

  final SpeedwayMatch match;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final open = match.isRoomOpen;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: highlight ? scheme.primaryContainer : null,
      child: ListTile(
        onTap: onTap,
        title: Text(match.title,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text([
          formatMatchTime(match.startsAt),
          if (match.homeCity.isNotEmpty) match.homeCity,
          if (match.league != null && match.league!.isNotEmpty) match.league!,
        ].join(' · ')),
        trailing: open
            ? Chip(
                label: const Text('Pokój otwarty'),
                visualDensity: VisualDensity.compact,
                backgroundColor: scheme.tertiaryContainer,
              )
            : const Icon(Icons.chevron_right),
      ),
    );
  }
}
