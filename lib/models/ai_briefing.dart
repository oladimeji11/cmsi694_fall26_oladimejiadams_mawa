/// Represents a plain-language AI environmental safety briefing generated for a resident.
class AiBriefing {
  final String text;
  final String activeModel;
  final DateTime timestamp;
  final String locationDisplay;

  const AiBriefing({
    required this.text,
    required this.activeModel,
    required this.timestamp,
    required this.locationDisplay,
  });
}
