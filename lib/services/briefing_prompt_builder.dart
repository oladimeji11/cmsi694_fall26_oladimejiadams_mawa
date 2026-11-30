import '../models/earthquake.dart';
import '../models/news_story.dart';
import '../models/source_fact.dart';
import '../models/weather_alert.dart';
import '../models/weather_info.dart';
import 'briefing_verifier.dart';

/// Builds the grounded, privacy-safe LLM briefing prompt.
///
/// Privacy: user names, street addresses and exact GPS coordinates are NEVER
/// sent to the AI model. Only the verified NWS/USGS facts are included.
///
/// Grounding: every data line carries a tag such as `[Q1]` and the model is
/// told to use only those facts and to cite the tag on every sentence, so the
/// app can check the answer and show where each statement came from.
class BriefingPromptBuilder {
  static const String headerHere = BriefingHeaders.here;
  static const String headerNearby = BriefingHeaders.nearby;
  static const String headerCity = BriefingHeaders.city;

  /// Convenience wrapper that builds the fact set from raw API models.
  static String buildPrompt({
    WeatherInfo? weather,
    List<WeatherAlert> alerts = const [],
    List<Earthquake> earthquakes = const [],
    List<NewsStory> news = const [],
  }) {
    return buildGroundedPrompt(
      SourceFactSet.from(
          weather: weather, alerts: alerts, earthquakes: earthquakes, news: news),
    );
  }

  static String buildGroundedPrompt(SourceFactSet facts) {
    final buffer = StringBuffer();
    buffer.writeln(
      'You are a warm, reassuring local weather and environmental safety companion writing a short briefing for a resident.',
    );
    buffer.writeln('');
    buffer.writeln('STRICT GROUNDING RULES (follow every rule):');
    buffer.writeln(
        '1. Use ONLY the facts in the DATA block below. Do not add any other facts.');
    buffer.writeln(
        '2. Do not mention any place, event, alert, news story, person or organization that is not in the DATA block.');
    buffer.writeln(
        '3. Copy every magnitude, distance, temperature, percentage and time exactly as written in the DATA block. Do not convert units or estimate.');
    buffer.writeln(
        '4. End every sentence that states a fact with the tag of the data line it came from, for example [Q1] or [W1, A1].');
    buffer.writeln(
        '5. If a section has no data, say there is nothing to report there. Do not guess.');
    buffer.writeln(
        '6. Items marked "News report, not official" come from local news, not official agencies. When you mention one, say it is a news report from that outlet.');
    buffer.writeln('');
    buffer.writeln('Organize the briefing under these 3 headers, exactly as written:');
    buffer.writeln(headerHere);
    buffer.writeln(headerNearby);
    buffer.writeln(headerCity);
    buffer.writeln('');
    buffer.writeln('--- DATA ---');

    final weather = facts.facts.where((f) => f.kind == FactKind.weather);
    for (final f in weather) {
      buffer.writeln(_line(f));
    }
    buffer.writeln('Here Hazards (0-2.5 km): ${_ring(facts, 'Here')}');
    buffer.writeln('Nearby Hazards (2.5-15 km): ${_ring(facts, 'Nearby')}');
    buffer.writeln('City-wide Hazards (>15 km): ${_ring(facts, 'City-wide')}');
    buffer.writeln('--- END DATA ---');
    buffer.writeln('');
    buffer.writeln('WRITING GUIDELINES:');
    buffer.writeln('- Start with a short, warm greeting and a one-sentence weather summary.');
    buffer.writeln('- Write in natural, complete sentences, not raw data lines.');
    buffer.writeln('- Keep it under 130 words.');

    return buffer.toString();
  }

  /// Rebuilds the prompt with the problems found in the previous answer, so
  /// the model can fix them on its second (and last) attempt.
  static String buildRetryPrompt(SourceFactSet facts, List<String> problems) {
    final buffer = StringBuffer(buildGroundedPrompt(facts));
    buffer.writeln('');
    buffer.writeln('YOUR PREVIOUS ANSWER FAILED THE FACT CHECK:');
    for (final p in problems) {
      buffer.writeln('- $p');
    }
    buffer.writeln(
        'Write a new briefing that fixes these problems. Use only the DATA block and cite a tag on every fact.');
    return buffer.toString();
  }

  static String _line(SourceFact f) => '[${f.id}] (${f.sourceLabel}) ${f.displayText}';

  static String _ring(SourceFactSet facts, String ring) {
    final items = facts.whereRing(ring).map(_line).toList();
    return items.isEmpty ? 'None' : items.join('; ');
  }
}
