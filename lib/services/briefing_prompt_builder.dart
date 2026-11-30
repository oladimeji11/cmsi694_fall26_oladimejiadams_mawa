import '../models/earthquake.dart';
import '../models/news_story.dart';
import '../models/source_fact.dart';
import '../models/weather_alert.dart';
import '../models/weather_info.dart';

/// Builds the grounded, privacy-safe LLM briefing prompt.
///
/// Privacy: user names, street addresses and exact GPS coordinates are NEVER
/// sent to the AI model. Only the verified NWS/USGS facts are included.
///
/// Grounding: every data line carries a tag such as `[Q1]` and the model is
/// told to use only those facts and to cite tags on every sentence, so the
/// app can check the answer and show where each statement came from.
///
/// Style: one short paragraph that leads with the bottom line and groups
/// similar items, so a resident can read it in a few seconds.
class BriefingPromptBuilder {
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
      'You write a short local safety briefing so a resident can quickly understand what is happening around them and decide whether to do anything.',
    );
    buffer.writeln('');
    buffer.writeln('STRICT GROUNDING RULES (follow every rule):');
    buffer.writeln(
        '1. Use ONLY the facts in the DATA block below. Do not add any other facts.');
    buffer.writeln(
        '2. Do not mention any place, event, alert, news story, person or organization that is not in the DATA block.');
    buffer.writeln(
        '3. Never change a number or time. You may round (5.2 km -> about 5 km) or leave numbers out, but never invent or convert them.');
    buffer.writeln(
        '4. End every sentence with the tag(s) of the data lines it uses, for example [A1] or [Q1, Q2, Q3].');
    buffer.writeln(
        '5. Items marked "News report, not official" come from local news, not official agencies. When you mention one, attribute it ("KTLA reports ...").');
    buffer.writeln('');
    buffer.writeln('HOW TO WRITE IT:');
    buffer.writeln(
        '- Write ONE paragraph of 3 to 5 sentences, at most 90 words. No headers, no bullet points, no lists, no greeting.');
    buffer.writeln(
        '- The first sentence says what it is like if the resident steps outside right now: the temperature, how it feels (cold, cool, mild, warm or hot), and whether it is raining, cloudy or clear. Use the weather line [W1].');
    buffer.writeln(
        '- The second sentence is the most important thing happening and whether they need to do anything. Priority: weather warnings or watches, then earthquakes Here or Nearby, then nearby news, then city-wide items. If nothing notable is happening, say so plainly.');
    buffer.writeln(
        '- Group similar items instead of listing them: give the count and the largest or most relevant one (for example "five small earthquakes off Manhattan Beach since Saturday, the largest magnitude 5.0"). Never list every earthquake.');
    buffer.writeln(
        '- Describe the weather in a few words. Mention wind, humidity or rain chance only if they matter.');
    buffer.writeln(
        '- Mention at most 2 news stories, and skip stories that repeat each other.');
    buffer.writeln(
        '- Use the ring labels to say where things are: Here = at your location, Nearby = in your area, City-wide = across the city.');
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
        'Write a new one-paragraph briefing that fixes these problems. Use only the DATA block and cite tags on every sentence.');
    return buffer.toString();
  }

  static String _line(SourceFact f) => '[${f.id}] (${f.sourceLabel}) ${f.displayText}';

  static String _ring(SourceFactSet facts, String ring) {
    final items = facts.whereRing(ring).map(_line).toList();
    return items.isEmpty ? 'None' : items.join('; ');
  }
}
