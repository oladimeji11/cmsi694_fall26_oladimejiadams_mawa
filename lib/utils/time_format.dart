import '../models/source_fact.dart';

/// "Today 3:15 PM", "Yesterday 9:02 AM" or "Sat 4:31 PM".
String friendlyTime(DateTime time, {DateTime? now}) {
  final t = time.toLocal();
  final n = (now ?? DateTime.now()).toLocal();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(t.year, t.month, t.day);
  final clock = SourceFactSet.formatTime(t);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today $clock';
  if (diff == 1) return 'Yesterday $clock';
  return '${SourceFactSet.weekdayName(t).substring(0, 3)} $clock';
}

/// "Good morning", "Good afternoon" or "Good evening".
String greetingFor(DateTime now) {
  if (now.hour < 12) return 'Good morning';
  if (now.hour < 18) return 'Good afternoon';
  return 'Good evening';
}
