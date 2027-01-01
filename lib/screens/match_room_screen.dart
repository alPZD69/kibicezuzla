import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../format.dart';
import '../location.dart';
import '../main.dart';
import '../models.dart';

class MatchRoomScreen extends StatefulWidget {
  const MatchRoomScreen({super.key, required this.match});

  final SpeedwayMatch match;

  @override
  State<MatchRoomScreen> createState() => _MatchRoomScreenState();
}

class _MatchRoomScreenState extends State<MatchRoomScreen> {
  List<Report> _reports = [];
  bool _loading = true;
  bool _checkedIn = false;
  bool _checkingIn = false;
  RealtimeChannel? _channel;
  Timer? _ticker;
  Timer? _debounce;

  String get _myId => supabase.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _load();
    _loadCheckin();
    _channel = supabase
        .channel('match-${widget.match.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'reports',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'match_id',
            value: widget.match.id,
          ),
          callback: (_) => _scheduleReload(),
        )
        .subscribe();
    // Odświeża napisy typu "5 min temu".
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _debounce?.cancel();
    final channel = _channel;
    if (channel != null) supabase.removeChannel(channel);
    super.dispose();
  }

  void _scheduleReload() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  Future<void> _load() async {
    try {
      final rows = await supabase
          .from('reports')
          .select('id, user_id, kind, note, on_site, created_at, profiles(nick)')
          .eq('match_id', widget.match.id)
          .order('created_at', ascending: false)
          .limit(100);
      if (!mounted) return;
      setState(() {
        _reports = rows.map(Report.fromMap).toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _show('Nie udało się wczytać raportów.');
    }
  }

  Future<void> _loadCheckin() async {
    try {
      final row = await supabase
          .from('checkins')
          .select('id')
          .eq('match_id', widget.match.id)
          .maybeSingle();
      if (mounted) setState(() => _checkedIn = row != null);
    } catch (_) {
      // Brak informacji o meldunku nie blokuje pokoju meczu.
    }
  }

  Future<void> _checkIn() async {
    setState(() => _checkingIn = true);
    final loc = await getCurrentLocation();
    final pos = loc.position;
    if (pos == null) {
      if (mounted) setState(() => _checkingIn = false);
      _show(loc.problem ?? 'Brak lokalizacji.');
      return;
    }
    try {
      final result = await supabase.rpc('check_in', params: {
        'p_match_id': widget.match.id,
        'p_lat': pos.latitude,
        'p_lng': pos.longitude,
      });
      final badges = (result as List)
          .map((e) => FanBadge.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (!mounted) return;
      setState(() {
        _checkedIn = true;
        _checkingIn = false;
      });
      if (badges.isEmpty) {
        _show('Zameldowano! Mecz zaliczony.');
      } else {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => _NewBadgesDialog(badges: badges),
        );
      }
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _checkingIn = false);
      if (e.message.contains('Już jesteś zameldowany')) {
        if (mounted) setState(() => _checkedIn = true);
      }
      _show(e.message);
    } catch (_) {
      if (mounted) setState(() => _checkingIn = false);
      _show('Nie udało się zameldować. Sprawdź internet.');
    }
  }

  void _show(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _addReport() async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _NewReportSheet(match: widget.match),
    );
    if (sent == true) {
      _show('Dzięki! Raport dodany.');
      _load();
    }
  }

  Future<void> _reportActions(Report r) async {
    final mine = r.userId == _myId;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (mine)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Usuń mój raport'),
                onTap: () => Navigator.pop(sheetContext, 'delete'),
              ),
            if (!mine) ...[
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: const Text('Zgłoś raport'),
                subtitle: const Text('Fałszywy, obraźliwy lub spam'),
                onTap: () => Navigator.pop(sheetContext, 'flag'),
              ),
              ListTile(
                leading: const Icon(Icons.block),
                title: Text('Zablokuj ${r.nick}'),
                subtitle: const Text('Nie zobaczysz więcej raportów tej osoby'),
                onTap: () => Navigator.pop(sheetContext, 'block'),
              ),
            ],
          ],
        ),
      ),
    );
    if (action == null) return;

    try {
      switch (action) {
        case 'delete':
          await supabase.from('reports').delete().eq('id', r.id);
          _show('Raport usunięty.');
        case 'flag':
          await supabase.from('flags').insert({'report_id': r.id});
          _show('Dzięki, zgłoszenie przyjęte.');
        case 'block':
          await supabase.from('blocks').insert({'blocked_id': r.userId});
          _show('Zablokowano ${r.nick}.');
      }
      _load();
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        _show(action == 'flag'
            ? 'Ten raport już zgłosiłeś.'
            : 'Ta osoba jest już zablokowana.');
      } else {
        _show(e.message);
      }
    } catch (_) {
      _show('Nie udało się. Sprawdź internet.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    Report? latestOnSite;
    for (final r in _reports) {
      if (r.onSite) {
        latestOnSite = r;
        break;
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(m.title)),
      floatingActionButton: m.isRoomOpen
          ? FloatingActionButton.extended(
              onPressed: _addReport,
              icon: const Icon(Icons.add_comment),
              label: const Text('Dodaj raport'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            _MatchHeader(match: m),
            if (_checkedIn)
              const _CheckinDone()
            else if (m.isCheckinOpen)
              _CheckinCard(busy: _checkingIn, onPressed: _checkIn),
            if (latestOnSite != null) _LatestOnSite(report: latestOnSite),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_reports.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  m.isRoomOpen
                      ? 'Nikt jeszcze nie dodał raportu. Jesteś na miejscu? Daj znać innym!'
                      : 'Raporty będzie można dodawać od 12 godzin przed meczem.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ..._reports.map((r) => _ReportTile(
                    report: r,
                    onMore: () => _reportActions(r),
                  )),
          ],
        ),
      ),
    );
  }
}

class _MatchHeader extends StatelessWidget {
  const _MatchHeader({required this.match});
  final SpeedwayMatch match;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Icon(Icons.schedule, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text([
              formatMatchTime(match.startsAt),
              if (match.homeCity.isNotEmpty) match.homeCity,
            ].join(' · ')),
          ),
          Text(
            match.isRoomOpen ? 'Pokój otwarty' : 'Pokój zamknięty',
            style: TextStyle(
                color: match.isRoomOpen ? scheme.tertiary : scheme.outline),
          ),
        ],
      ),
    );
  }
}

class _LatestOnSite extends StatelessWidget {
  const _LatestOnSite({required this.report});
  final Report report;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(report.kind.icon, size: 40, color: scheme.onPrimaryContainer),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Ostatnio na stadionie',
                      style: Theme.of(context).textTheme.labelMedium),
                  Text(report.kind.label,
                      style: Theme.of(context).textTheme.titleLarge),
                  Text('${report.nick} · ${timeAgo(report.createdAt)}'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({required this.report, required this.onMore});
  final Report report;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: CircleAvatar(child: Icon(report.kind.icon)),
      title: Row(
        children: [
          Flexible(
              child: Text(report.kind.label, overflow: TextOverflow.ellipsis)),
          if (report.onSite) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: scheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.place, size: 12, color: scheme.onTertiaryContainer),
                  const SizedBox(width: 2),
                  Text('na miejscu',
                      style: TextStyle(
                          fontSize: 11, color: scheme.onTertiaryContainer)),
                ],
              ),
            ),
          ],
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (report.note != null && report.note!.isNotEmpty) Text(report.note!),
          Text('${report.nick} · ${timeAgo(report.createdAt)}',
              style: TextStyle(color: scheme.outline, fontSize: 12)),
        ],
      ),
      trailing: IconButton(
        icon: const Icon(Icons.more_vert),
        onPressed: onMore,
      ),
    );
  }
}

/// Arkusz dodawania raportu: wybór rodzaju, opcjonalny komentarz i lokalizacja.
class _NewReportSheet extends StatefulWidget {
  const _NewReportSheet({required this.match});
  final SpeedwayMatch match;

  @override
  State<_NewReportSheet> createState() => _NewReportSheetState();
}

class _NewReportSheetState extends State<_NewReportSheet> {
  ReportKind? _kind;
  final _note = TextEditingController();
  bool _useLocation = true;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final kind = _kind;
    if (kind == null) {
      setState(() => _error = 'Wybierz, co się dzieje.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });

    final pos = _useLocation ? (await getCurrentLocation()).position : null;

    try {
      final note = _note.text.trim();
      await supabase.from('reports').insert({
        'match_id': widget.match.id,
        'kind': kind.code,
        'note': note.isEmpty ? null : note,
        'lat': pos?.latitude,
        'lng': pos?.longitude,
      });
      if (mounted) Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = 'Nie udało się wysłać. Sprawdź internet.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Co się dzieje na stadionie?',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ReportKind.values
                  .map((k) => ChoiceChip(
                        avatar: Icon(k.icon, size: 18),
                        label: Text(k.label),
                        selected: _kind == k,
                        onSelected: (_) => setState(() => _kind = k),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLength: 200,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Komentarz (opcjonalnie)',
                border: OutlineInputBorder(),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _useLocation,
              onChanged: (v) => setState(() => _useLocation = v),
              title: const Text('Potwierdź, że jestem na miejscu'),
              subtitle: const Text(
                  'Lokalizacja służy tylko do znaczka „na miejscu” i nie jest zapisywana.'),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            FilledButton(
              onPressed: _sending ? null : _send,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(_sending ? 'Wysyłam…' : 'Wyślij raport'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckinCard extends StatelessWidget {
  const _CheckinCard({required this.busy, required this.onPressed});
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Jesteś na stadionie? Zamelduj się i zbieraj odznaki.'),
            const SizedBox(height: 4),
            Text('Musisz być do 1 km od stadionu.',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: busy ? null : onPressed,
              icon: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.where_to_vote),
              label: Text(busy ? 'Sprawdzam lokalizację…' : 'Zamelduj się'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckinDone extends StatelessWidget {
  const _CheckinDone();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          Icon(Icons.verified, color: scheme.tertiary, size: 20),
          const SizedBox(width: 6),
          const Text('Jesteś zameldowany na tym meczu'),
        ],
      ),
    );
  }
}

class _NewBadgesDialog extends StatelessWidget {
  const _NewBadgesDialog({required this.badges});
  final List<FanBadge> badges;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      icon: Icon(Icons.emoji_events, color: scheme.primary, size: 48),
      title: Text(badges.length == 1 ? 'Nowa odznaka!' : 'Nowe odznaki!'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: badges
            .map((b) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    child: Icon(b.iconData),
                  ),
                  title: Text(b.name),
                  subtitle: Text(b.description),
                ))
            .toList(),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Super!'),
        ),
      ],
    );
  }
}
