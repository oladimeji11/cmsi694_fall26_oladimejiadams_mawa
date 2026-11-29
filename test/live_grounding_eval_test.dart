// Live grounding evaluation against the real OpenRouter model.
//
// Skipped unless an API key is passed. Run with:
//   flutter test test/live_grounding_eval_test.dart --dart-define=OPENROUTER_API_KEY=sk-or-...
//
// Sends the five sample data sets through the full grounded pipeline
// (prompt -> model -> check -> one retry -> fallback) and records the results
// in docs/grounding_check_live_results.md.
//
// Note: TestWidgetsFlutterBinding is deliberately not initialized here,
// because it blocks real HTTP calls.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mawa_app/services/grounded_briefing_service.dart';
import 'package:mawa_app/services/llm_service.dart';

import 'fixtures/grounding_report.dart';
import 'fixtures/grounding_samples.dart';

void main() {
  final llm = LlmService();

  test(
    'live: run the five sample data sets through the model and the check',
    () async {
      final service = GroundedBriefingService(llm);
      final rows = <ReportRow>[];
      final finals = StringBuffer();

      for (final sample in groundingSamples) {
        final result = await service.generate(sample.facts);
        for (var i = 0; i < result.attempts.length; i++) {
          rows.add(ReportRow(
            sample: sample.name,
            output: 'live attempt ${i + 1} (${result.activeModel})',
            expected: '-',
            result: result.attempts[i].verification,
          ));
        }
        finals
          ..writeln('### ${sample.name}')
          ..writeln('- Attempts: ${result.attempts.length}')
          ..writeln('- Shown to resident: ${result.isFallback ? 'plain item list (fallback)' : 'verified AI text'}');
        if (result.isFallback) {
          finals.writeln('- Reason: ${result.fallbackReason}');
        } else {
          finals.writeln();
          for (final s in result.sentences) {
            finals.writeln(s.isHeader
                ? '> **${s.text}**'
                : '> ${s.text}${s.sources.isEmpty ? '' : ' _(${s.sources.join(', ')})_'}');
            finals.writeln('>');
          }
        }
        if (result.attempts.isNotEmpty) {
          finals
            ..writeln()
            ..writeln('<details><summary>Raw model output (last attempt)</summary>')
            ..writeln()
            ..writeln('```')
            ..writeln(result.attempts.last.rawText)
            ..writeln('```')
            ..writeln('</details>');
        }
        finals.writeln();
      }

      final report = renderGroundingReport(
        title: 'Briefing Grounding Check: Live Model Results',
        intro: 'Run on ${DateTime.now().toIso8601String().substring(0, 16)} by '
            '`test/live_grounding_eval_test.dart` against OpenRouter. Each row is one model '
            'answer checked against the source data. PASS means it was shown; FAIL means it was '
            'regenerated, and two FAILs mean the plain item list was shown.',
        rows: rows,
      );
      File('docs/grounding_check_live_results.md')
          .writeAsStringSync('$report\n## What the resident saw\n\n$finals');
    },
    skip: llm.hasApiKey ? false : 'Pass --dart-define=OPENROUTER_API_KEY=... to run.',
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
