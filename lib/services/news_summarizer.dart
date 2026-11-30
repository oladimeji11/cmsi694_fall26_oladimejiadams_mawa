import '../models/news_story.dart';
import '../models/source_fact.dart';
import 'briefing_verifier.dart';
import 'llm_service.dart';
import 'news_ring_matcher.dart';

/// What happened to one story during summarizing (for logs and tests).
class NewsSummaryOutcome {
  final NewsStory story;
  final String? rawSummary;
  final bool kept;
  final String reason;

  const NewsSummaryOutcome({
    required this.story,
    required this.rawSummary,
    required this.kept,
    required this.reason,
  });
}

class NewsSummaryResult {
  /// Stories to show and pass to the briefing, with [NewsStory.summary] set.
  final List<NewsStory> stories;
  final List<NewsSummaryOutcome> outcomes;

  const NewsSummaryResult({required this.stories, required this.outcomes});
}

/// Asks the model for one sentence per matched story, using only that story's
/// headline and description, in a single batched request. Each sentence is
/// checked against its own story; a sentence naming a place (or number, time
/// or event) that is not in the story is dropped together with its story.
class NewsSummarizer {
  static final _numberRe = RegExp(r'\d+(?:\.\d+)?');

  final LlmService _llm;
  final BriefingVerifier _verifier;
  final NewsRingMatcher _matcher;

  NewsSummarizer(this._llm, {BriefingVerifier? verifier, NewsRingMatcher? matcher})
      : _verifier = verifier ?? BriefingVerifier(),
        _matcher = matcher ?? NewsRingMatcher();

  static String buildPrompt(List<NewsStory> stories) {
    final b = StringBuffer()
      ..writeln('Summarize each local news story below in exactly ONE plain sentence.')
      ..writeln('RULES:')
      ..writeln('1. Use ONLY that story\'s headline and description. Add no other facts.')
      ..writeln('2. Do not name any place, person, number or time that is not in that story.')
      ..writeln('3. Reply with one line per story, in this exact form: [N1] Your sentence.')
      ..writeln()
      ..writeln('--- STORIES ---');
    for (var i = 0; i < stories.length; i++) {
      final s = stories[i];
      b.writeln('[N${i + 1}] Headline: ${s.title} | Description: ${s.description}');
    }
    b.writeln('--- END STORIES ---');
    return b.toString();
  }

  Future<NewsSummaryResult> summarize(List<NewsStory> stories) async {
    if (stories.isEmpty) return const NewsSummaryResult(stories: [], outcomes: []);

    final response = await _llm.sendTestPrompt(prompt: buildPrompt(stories));
    final lines = response.isSuccess ? parseLines(response.text) : <String, String>{};

    final kept = <NewsStory>[];
    final outcomes = <NewsSummaryOutcome>[];
    for (var i = 0; i < stories.length; i++) {
      final story = stories[i];
      final raw = lines['N${i + 1}'];

      if (raw == null) {
        // No sentence from the model: the headline itself is verified text.
        kept.add(story.copyWith(summary: story.title));
        outcomes.add(NewsSummaryOutcome(
          story: story,
          rawSummary: null,
          kept: true,
          reason: response.isSuccess
              ? 'model gave no sentence; headline shown'
              : 'model unavailable; headline shown',
        ));
        continue;
      }

      final problem = checkSummary(raw, story);
      if (problem != null) {
        outcomes.add(NewsSummaryOutcome(story: story, rawSummary: raw, kept: false, reason: problem));
        continue;
      }
      final sentence = _firstSentence(raw);
      kept.add(story.copyWith(summary: sentence));
      outcomes.add(NewsSummaryOutcome(story: story, rawSummary: raw, kept: true, reason: 'verified'));
    }
    return NewsSummaryResult(stories: kept, outcomes: outcomes);
  }

  /// Returns why [summary] can't be used for [story], or null if it is grounded.
  String? checkSummary(String summary, NewsStory story) {
    // Places from the fixed list must appear in the story itself.
    final storyPlaces = _matcher.placesIn(story.sourceText).toSet();
    for (final p in _matcher.placesIn(summary)) {
      if (!storyPlaces.contains(p)) return 'names "${p.name}", which is not in the story';
    }

    // Every number in the summary (acres, counts, years...) must be in the story.
    final storyNumbers = _numberRe.allMatches(story.sourceText).map((m) => double.parse(m.group(0)!)).toSet();
    for (final m in _numberRe.allMatches(summary)) {
      if (!storyNumbers.contains(double.parse(m.group(0)!))) {
        return 'states the number ${m.group(0)}, which is not in the story';
      }
    }

    // Same grounding check as the briefing, against this one story only.
    final facts = SourceFactSet.from(news: [story]);
    final result = _verifier.verify('${_firstSentence(summary)} [N1]', facts);
    if (result.issues.isNotEmpty) return result.issues.first.reason;
    if (!result.passed) return 'summary had no usable sentence';
    return null;
  }

  /// Parses `[N1] sentence` lines into a map of tag -> sentence.
  static Map<String, String> parseLines(String text) {
    final out = <String, String>{};
    final line = RegExp(r'^\s*[-*•]?\s*\[?\s*(N\d+)\s*\]?\s*[:.)\-–]?\s*(.+?)\s*$');
    for (final l in text.split(RegExp(r'\r?\n'))) {
      final m = line.firstMatch(l);
      if (m != null && m.group(2)!.isNotEmpty) out.putIfAbsent(m.group(1)!, () => m.group(2)!);
    }
    return out;
  }

  static String _firstSentence(String s) {
    final cleaned = s.replaceAll('**', '').trim();
    final m = RegExp(r'^.*?[.!?](?<!\b[A-Z]\.)(?<!\b(?:St|Mt|Dr|Ave|Blvd|Jr|Sr|Mr|Mrs|Ms|No)\.)(?=\s|$)').firstMatch(cleaned);
    return (m?.group(0) ?? cleaned).trim();
  }
}
