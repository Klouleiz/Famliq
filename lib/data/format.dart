/// Small formatting helpers with no Flutter dependency, so they are unit-tested.
library;

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String two(int n) => n.toString().padLeft(2, '0');

/// 16-character invite code shown as four groups: ABCD-EFGH-IJKL-MNOP.
String formatInviteCode(String code) {
  final clean = code.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
  final groups = <String>[];
  for (var i = 0; i < clean.length; i += 4) {
    groups.add(clean.substring(i, i + 4 > clean.length ? clean.length : i + 4));
  }
  return groups.join('-');
}

/// Wall-clock time without an offset, so Postgres applies the family's timezone.
String localWallTime(DateTime day, int hour, int minute) =>
    '${day.year}-${two(day.month)}-${two(day.day)}T${two(hour)}:${two(minute)}:00';

/// Formats the server's 'YYYY-MM-DD HH24:MI' family-local text as 'Thu 26 Nov · 15:30'.
String friendlyDue(String localDue) {
  final parsed = DateTime.tryParse(localDue.replaceFirst(' ', 'T'));
  if (parsed == null) return localDue;
  return '${_weekdays[parsed.weekday - 1]} ${parsed.day} ${_months[parsed.month - 1]} · '
      '${two(parsed.hour)}:${two(parsed.minute)}';
}

String friendlyExpiry(DateTime expires) {
  final local = expires.toLocal();
  return '${local.day} ${_months[local.month - 1]}, ${two(local.hour)}:${two(local.minute)}';
}

bool looksLikeEmail(String value) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim()) && value.trim().length <= 254;

bool looksLikeInviteCode(String value) =>
    RegExp(r'^[0-9A-F]{16}$').hasMatch(value.replaceAll(RegExp(r'[\s-]'), '').toUpperCase());
