import '../services/briefing_verifier.dart';
import 'source_fact.dart';

/// A plain-language environmental safety briefing for a resident.
///
/// When [isFallback] is false, [sentences] holds AI text that passed the
/// grounding check, each with its sources. When [isFallback] is true, the AI
/// text could not be verified and the app shows the plain [facts] list instead.
class AiBriefing {
  final List<VerifiedSentence> sentences;
  final SourceFactSet facts;
  final bool isFallback;
  final String? fallbackReason;

  /// The model could not be reached: show a short message and Try again,
  /// not the item list (the data cards below already show everything).
  final bool isUnavailable;
  final String activeModel;
  final DateTime timestamp;
  final String locationDisplay;

  const AiBriefing({
    required this.sentences,
    required this.facts,
    required this.isFallback,
    this.fallbackReason,
    this.isUnavailable = false,
    required this.activeModel,
    required this.timestamp,
    required this.locationDisplay,
  });

  /// Plain text of the verified AI sentences.
  String get text => sentences.map((s) => s.text).join(' ');
}
