String _two(int n) => n.toString().padLeft(2, '0');

const _days = ['pon.', 'wt.', 'śr.', 'czw.', 'pt.', 'sob.', 'niedz.'];

/// np. "sob. 12.04 · 19:15"
String formatMatchTime(DateTime d) =>
    '${_days[d.weekday - 1]} ${_two(d.day)}.${_two(d.month)} · ${_two(d.hour)}:${_two(d.minute)}';

/// np. "5 min temu"
String timeAgo(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'przed chwilą';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min temu';
  if (diff.inHours < 24) return '${diff.inHours} godz. temu';
  return formatMatchTime(d);
}
