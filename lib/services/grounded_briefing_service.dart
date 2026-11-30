import 'package:flutter/foundation.dart';

import '../models/source_fact.dart';
import 'briefing_prompt_builder.dart';
import 'briefing_verifier.dart';
import 'llm_service.dart';

/// One call to the model and the result of checking its answer.
class BriefingAttempt {
  final String prompt;
  final String rawText;
  final VerificationResult verification;

  const BriefingAttempt({
    required this.prompt,
    required this.rawText,
    required this.verification,
  });
}

/// Outcome of a grounded briefing: either verified AI sentences, or the plain
/// item list when the AI text could not be verified.
class GroundedBriefingResult {
  final bool isFallback;
  final List<VerifiedSentence> sentences;
  final SourceFactSet facts;
  final List<BriefingAttempt> attempts;
  final String activeModel;

  /// Why the plain list is shown instead of AI text (null when [isFallback] is false).
  final String? fallbackReason;

  /// True when the model could not be reached at all (as opposed to answering
  /// and failing the check). The app then shows a short message, not the list.
  final bool isUnavailable;

  const GroundedBriefingResult({
    required this.isFallback,
    required this.sentences,
    required this.facts,
    required this.attempts,
    required this.activeModel,
    this.fallbackReason,
    this.isUnavailable = false,
  });

  String get text => sentences.map((s) => s.text).join(' ');

  /// Every issue found across all attempts, for logging and the sample report.
  List<GroundingIssue> get allIssues =>
      [for (final a in attempts) ...a.verification.issues];
}

/// Generates the briefing, checks it against the source data, regenerates
/// once if the check fails, and falls back to the plain item list if the
/// check fails twice or the model can't be reached.
class GroundedBriefingService {
  static const int maxAttempts = 2;

  static const String unverifiedReason =
      "We couldn't verify the AI summary against the source data, so here is the data itself.";
  static const String unavailableReason =
      "Your AI briefing isn't available right now. The AI service is busy or slow, "
      'so your weather, alerts, earthquakes and local news are shown below.';

  final LlmService _llm;
  final BriefingVerifier _verifier;

  GroundedBriefingService(this._llm, {BriefingVerifier? verifier})
      : _verifier = verifier ?? BriefingVerifier();

  Future<GroundedBriefingResult> generate(SourceFactSet facts) async {
    final attempts = <BriefingAttempt>[];
    if (facts.isEmpty) {
      return _fallback(facts, attempts, LlmService.modelName,
          'No environmental data is available yet, so there is nothing to summarize.');
    }
    var model = LlmService.modelName;
    var prompt = BriefingPromptBuilder.buildGroundedPrompt(facts);

    String? lastModelError;
    for (var i = 0; i < maxAttempts; i++) {
      final result = await _llm.sendTestPrompt(prompt: prompt);
      model = result.activeModel;

      if (!result.isSuccess) {
        // Model error. Try once more only if that can help (empty reply,
        // busy). After a timeout the resident has already waited long enough.
        lastModelError = result.text;
        debugPrint('MAWA Briefing model error (attempt ${i + 1}): ${result.text}');
        if (result.retryable) continue;
        break;
      }
      lastModelError = null;

      final verification = _verifier.verify(result.text, facts);
      attempts.add(BriefingAttempt(
        prompt: prompt,
        rawText: result.text,
        verification: verification,
      ));

      if (verification.passed) {
        return GroundedBriefingResult(
          isFallback: false,
          sentences: verification.sentences,
          facts: facts,
          attempts: attempts,
          activeModel: model,
        );
      }

      final problems = verification.issues.map((i) => i.reason).toList();
      if (problems.isEmpty) problems.add('the answer had no usable sentences');
      prompt = BriefingPromptBuilder.buildRetryPrompt(facts, problems);
    }

    return _fallback(
      facts,
      attempts,
      model,
      lastModelError != null ? unavailableReason : unverifiedReason,
      unavailable: lastModelError != null,
    );
  }

  GroundedBriefingResult _fallback(
    SourceFactSet facts,
    List<BriefingAttempt> attempts,
    String model,
    String reason, {
    bool unavailable = false,
  }) {
    return GroundedBriefingResult(
      isFallback: true,
      isUnavailable: unavailable,
      sentences: const [],
      facts: facts,
      attempts: attempts,
      activeModel: model,
      fallbackReason: reason,
    );
  }
}
