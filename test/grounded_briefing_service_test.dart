import 'package:flutter_test/flutter_test.dart';
import 'package:mawa_app/models/source_fact.dart';
import 'package:mawa_app/services/grounded_briefing_service.dart';
import 'package:mawa_app/services/llm_service.dart';

import 'fixtures/grounding_samples.dart';

/// Returns the queued responses in order and records every prompt it receives.
class ScriptedLlmService extends LlmService {
  final List<LlmResult> responses;
  final List<String> prompts = [];

  ScriptedLlmService(this.responses);

  @override
  bool get hasApiKey => true;

  @override
  Future<LlmResult> sendTestPrompt({
    String prompt = LlmService.defaultTestPrompt,
    String? targetModel,
  }) async {
    prompts.add(prompt);
    return responses[prompts.length - 1];
  }
}

LlmResult ok(String text) =>
    LlmResult(text: text, activeModel: 'test-model', isSuccess: true);

void main() {
  final sample = groundingSamples[1]; // Nearby quake + heat warning.
  final good = sample.outputs[0].text;
  final wrongMagnitude = sample.outputs[1].text;

  test('verified answer on the first try is shown as AI text', () async {
    final llm = ScriptedLlmService([ok(good)]);
    final result = await GroundedBriefingService(llm).generate(sample.facts);

    expect(result.isFallback, false);
    expect(llm.prompts.length, 1);
    expect(result.text, contains('magnitude 2.8'));
    expect(result.activeModel, 'test-model');
  });

  test('failed check regenerates once with the problems listed, then shows the fixed answer',
      () async {
    final llm = ScriptedLlmService([ok(wrongMagnitude), ok(good)]);
    final result = await GroundedBriefingService(llm).generate(sample.facts);

    expect(result.isFallback, false);
    expect(llm.prompts.length, 2);
    expect(llm.prompts[1], contains('FAILED THE FACT CHECK'));
    expect(llm.prompts[1], contains('magnitude 3.4'));
    expect(result.attempts.length, 2);
  });

  test('check failing twice shows the plain item list instead of AI text', () async {
    final llm = ScriptedLlmService([ok(wrongMagnitude), ok(wrongMagnitude), ok(good)]);
    final result = await GroundedBriefingService(llm).generate(sample.facts);

    expect(result.isFallback, true);
    expect(llm.prompts.length, 2, reason: 'only one retry is allowed');
    expect(result.sentences, isEmpty);
    expect(result.facts.facts.map((f) => f.sourceLabel), containsAll(['USGS', 'NWS']));
    expect(result.fallbackReason, contains("couldn't verify"));
  });

  test('model error is retried once, then the verified answer is shown', () async {
    final llm = ScriptedLlmService([
      const LlmResult(
          text: 'Received empty response from model.', activeModel: 'test-model', isSuccess: false, retryable: true),
      ok(good),
    ]);
    final result = await GroundedBriefingService(llm).generate(sample.facts);

    expect(result.isFallback, false);
    expect(llm.prompts.length, 2);
  });

  test('model error twice shows the plain item list with a friendly message', () async {
    const empty = LlmResult(
        text: 'Received empty response from model.', activeModel: 'test-model', isSuccess: false, retryable: true);
    final llm = ScriptedLlmService([empty, empty, ok(good)]);
    final result = await GroundedBriefingService(llm).generate(sample.facts);

    expect(result.isFallback, true);
    expect(result.isUnavailable, true);
    expect(llm.prompts.length, 2);
    expect(result.fallbackReason, GroundedBriefingService.unavailableReason);
    expect(result.fallbackReason, isNot(contains('empty response')));
  });

  test('a timeout is not retried, so the resident does not wait twice', () async {
    final llm = ScriptedLlmService([
      const LlmResult(text: 'AI response timed out.', activeModel: 'test-model', isSuccess: false),
      ok(good),
    ]);
    final result = await GroundedBriefingService(llm).generate(sample.facts);

    expect(llm.prompts.length, 1);
    expect(result.isUnavailable, true);
  });

  test('failing the check twice is not "unavailable": the plain list is shown', () async {
    final llm = ScriptedLlmService([ok(wrongMagnitude), ok(wrongMagnitude)]);
    final result = await GroundedBriefingService(llm).generate(sample.facts);
    expect(result.isFallback, true);
    expect(result.isUnavailable, false);
  });

  test('no data at all skips the model and shows the plain list', () async {
    final llm = ScriptedLlmService([]);
    final result = await GroundedBriefingService(llm).generate(SourceFactSet([]));

    expect(result.isFallback, true);
    expect(llm.prompts, isEmpty);
  });
}
