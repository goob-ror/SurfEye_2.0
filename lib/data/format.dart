/// Indonesian formatting helpers (no intl dependency needed for the prototype).
library;

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

const _days = ['Senin', 'Selasa', 'Rabu', 'Kamis', "Jumat", 'Sabtu', 'Minggu'];

String _two(int v) => v.toString().padLeft(2, '0');

/// `8 Des 2026 · 09.42`
String formatCapturedAt(DateTime t) =>
    '${t.day} ${_months[t.month - 1]} ${t.year} · ${_two(t.hour)}.${_two(t.minute)}';

/// `Selasa, 8 Des 2026`
String formatLongDate(DateTime t) =>
    '${_days[t.weekday - 1]}, ${t.day} ${_months[t.month - 1]} ${t.year}';

/// `104.6°`
String deg(double v, [int digits = 1]) => '${v.toStringAsFixed(digits)}°';

/// `1.4 MB`
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB'];
  var v = bytes / 1024;
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(v < 10 ? 1 : 0)} ${units[i]}';
}
