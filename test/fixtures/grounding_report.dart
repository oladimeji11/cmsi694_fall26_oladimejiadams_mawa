import 'package:mawa_app/services/briefing_verifier.dart';

/// One row of the grounding evaluation report.
class ReportRow {
  final String sample;
  final String output;
  final String expected;
  final VerificationResult result;
  final String? note;

  const ReportRow({
    required this.sample,
    required this.output,
    required this.expected,
    required this.result,
    this.note,
  });

  String get actual => result.passed ? 'PASS' : 'FAIL';
}

/// Renders evaluation rows as a markdown report.
String renderGroundingReport({
  required String title,
  required String intro,
  required List<ReportRow> rows,
}) {
  final b = StringBuffer()
    ..writeln('# $title')
    ..writeln()
    ..writeln(intro)
    ..writeln()
    ..writeln('| Sample | Output | Expected | Check result | Removed | Fatal | Matches expected |')
    ..writeln('|---|---|---|---|---|---|---|');
  for (final r in rows) {
    final ok = r.expected == '-' ? '-' : (r.expected == r.actual ? 'yes' : 'NO');
    b.writeln('| ${r.sample} | ${r.output} | ${r.expected} | ${r.actual} | '
        '${r.result.removed.length} | ${r.result.fatalIssues.length} | $ok |');
  }
  b
    ..writeln()
    ..writeln('## Issues found')
    ..writeln();
  for (final r in rows) {
    b.writeln('### ${r.sample}: ${r.output}');
    if (r.note != null) b.writeln(r.note);
    if (r.result.issues.isEmpty) {
      b.writeln('- No issues.');
    } else {
      for (final i in r.result.issues) {
        b.writeln('- ${i.fatal ? '**FAIL**' : 'Removed'}: ${i.reason}. Sentence: "${i.sentence}"');
      }
    }
    b.writeln();
  }
  return b.toString();
}
