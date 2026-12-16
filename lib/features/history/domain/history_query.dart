import '../../scanner/domain/code_format.dart';
import 'scan_record.dart';

class HistoryFilter {
  const HistoryFilter({
    this.query = '',
    this.favoritesOnly = false,
    this.formats = const {},
  });

  final String query;
  final bool favoritesOnly;

  /// Empty means every format.
  final Set<CodeFormat> formats;

  bool get isActive => query.isNotEmpty || favoritesOnly || formats.isNotEmpty;

  HistoryFilter copyWith({
    String? query,
    bool? favoritesOnly,
    Set<CodeFormat>? formats,
  }) => HistoryFilter(
    query: query ?? this.query,
    favoritesOnly: favoritesOnly ?? this.favoritesOnly,
    formats: formats ?? this.formats,
  );

  /// Case-insensitive match on the value, the custom label, or an
  /// imported product name.
  bool matches(ScanRecord r, {String? productName}) {
    if (favoritesOnly && !r.favorite) return false;
    if (formats.isNotEmpty && !formats.contains(r.format)) return false;
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return r.value.toLowerCase().contains(q) ||
        (r.label?.toLowerCase().contains(q) ?? false) ||
        (productName?.toLowerCase().contains(q) ?? false);
  }
}

class DayGroup {
  const DayGroup(this.day, this.records);
  final DateTime day;
  final List<ScanRecord> records;
}

/// Groups records (newest first) by *local* calendar day.
List<DayGroup> groupByLocalDay(List<ScanRecord> records) {
  final sorted = [...records]
    ..sort((a, b) => b.scannedAt.compareTo(a.scannedAt));
  final groups = <DayGroup>[];
  for (final r in sorted) {
    final l = r.scannedAt.toLocal();
    final day = DateTime(l.year, l.month, l.day);
    if (groups.isEmpty || groups.last.day != day) {
      groups.add(DayGroup(day, [r]));
    } else {
      groups.last.records.add(r);
    }
  }
  return groups;
}

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String dayTitle(DateTime day, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  final base =
      '${_weekdays[day.weekday - 1]}, ${day.day} ${_months[day.month - 1]}';
  return day.year == now.year ? base : '$base ${day.year}';
}

String timeOfDay(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

String fullTimestamp(DateTime t) {
  final l = t.toLocal();
  return '${l.day} ${_months[l.month - 1]} ${l.year}, ${timeOfDay(l)}:'
      '${l.second.toString().padLeft(2, '0')}';
}
