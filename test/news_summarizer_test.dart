import 'package:flutter_test/flutter_test.dart';
import 'package:mawa_app/models/news_story.dart';
import 'package:mawa_app/services/llm_service.dart';
import 'package:mawa_app/services/news_summarizer.dart';

class OneShotLlm extends LlmService {
  final LlmResult result;
  final List<String> prompts = [];
  OneShotLlm(this.result);

  @override
  bool get hasApiKey => true;

  @override
  Future<LlmResult> sendTestPrompt({String prompt = LlmService.defaultTestPrompt, String? targetModel}) async {
    prompts.add(prompt);
    return result;
  }
}

LlmResult ok(String text) => LlmResult(text: text, activeModel: 'm', isSuccess: true);

final fire = NewsStory(
  outlet: 'KTLA',
  title: 'Brush fire forces evacuations in Playa Vista',
  description: 'Firefighters responded to a 3-acre brush fire near the Ballona Wetlands on Sunday afternoon.',
  link: 'https://ktla.test/fire',
  published: DateTime.utc(2026, 11, 29, 21),
  matchedPlace: 'Playa Vista',
  ringTag: 'Here',
);

final storm = NewsStory(
  outlet: 'LA Times',
  title: 'L.A. County burn scars under evacuation warning as storm nears',
  description: 'L.A. County residents in areas affected by recent fires are under an evacuation warning.',
  link: 'https://lat.test/storm',
  published: DateTime.utc(2026, 11, 29, 18),
  matchedPlace: 'Los Angeles',
  ringTag: 'City-wide',
);

void main() {
  test('one batched request asks for one sentence per story using only headline and description', () async {
    final llm = OneShotLlm(ok('[N1] A brush fire forced evacuations in Playa Vista.\n'
        '[N2] L.A. County burn scar areas are under an evacuation warning.'));
    final result = await NewsSummarizer(llm).summarize([fire, storm]);

    expect(llm.prompts.length, 1);
    expect(llm.prompts.single, contains('exactly ONE plain sentence'));
    expect(llm.prompts.single, contains('Use ONLY that story\'s headline and description'));
    expect(llm.prompts.single, contains('[N1] Headline: Brush fire forces evacuations in Playa Vista'));
    expect(result.stories.map((s) => s.summary), [
      'A brush fire forced evacuations in Playa Vista.',
      'L.A. County burn scar areas are under an evacuation warning.',
    ]);
  });

  test('a summary naming a place that is not in the story drops that story', () async {
    final llm = OneShotLlm(ok('[N1] A brush fire in Playa Vista also spread to Marina del Rey.\n'
        '[N2] L.A. County burn scar areas are under an evacuation warning.'));
    final result = await NewsSummarizer(llm).summarize([fire, storm]);

    expect(result.stories.map((s) => s.outlet), ['LA Times']);
    expect(result.outcomes.first.kept, false);
    expect(result.outcomes.first.reason, contains('Marina del Rey'));
  });

  test('a summary naming a place outside the fixed list that is not in the story is dropped', () async {
    final llm = OneShotLlm(ok('[N1] A brush fire near Ballona Wetlands reached Lincoln Heights.'));
    final result = await NewsSummarizer(llm).summarize([fire]);
    expect(result.stories, isEmpty);
    expect(result.outcomes.single.reason, contains('Lincoln'));
  });

  test('a summary with a number not in the story is dropped', () async {
    final llm = OneShotLlm(ok('[N1] A 30-acre brush fire burned in Playa Vista.'));
    final result = await NewsSummarizer(llm).summarize([fire]);
    expect(result.stories, isEmpty);
  });

  test('only the first sentence is kept, and "L.A." does not end a sentence', () async {
    final llm = OneShotLlm(ok('[N1] L.A. County burn scar areas are under an evacuation warning. Stay alert.'));
    final result = await NewsSummarizer(llm).summarize([storm]);
    expect(result.stories.single.summary, 'L.A. County burn scar areas are under an evacuation warning.');
  });

  test('when the model is unavailable the headline itself is used', () async {
    final llm = OneShotLlm(const LlmResult(text: 'offline', activeModel: 'm', isSuccess: false));
    final result = await NewsSummarizer(llm).summarize([fire]);
    expect(result.stories.single.summary, fire.title);
    expect(result.outcomes.single.reason, contains('model unavailable'));
  });

  test('no stories makes no request', () async {
    final llm = OneShotLlm(ok(''));
    await NewsSummarizer(llm).summarize([]);
    expect(llm.prompts, isEmpty);
  });
}
