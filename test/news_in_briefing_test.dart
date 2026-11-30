import 'package:flutter_test/flutter_test.dart';
import 'package:mawa_app/models/earthquake.dart';
import 'package:mawa_app/models/news_story.dart';
import 'package:mawa_app/models/source_fact.dart';
import 'package:mawa_app/models/weather_info.dart';
import 'package:mawa_app/services/briefing_prompt_builder.dart';
import 'package:mawa_app/services/briefing_verifier.dart';

final storm = NewsStory(
  outlet: 'KTLA',
  title: 'Evacuation warnings issued for L.A. County burn areas ahead of storm',
  description: 'Residents near burn scars in Pacific Palisades are being warned to prepare for possible evacuations.',
  link: 'https://ktla.test/storm',
  published: DateTime(2026, 11, 29, 11, 14),
  matchedPlace: 'Pacific Palisades',
  ringTag: 'Nearby',
  summary: 'Evacuation warnings were issued for burn areas in Pacific Palisades ahead of a storm.',
);

SourceFactSet facts() => SourceFactSet.from(
      weather: const WeatherInfo(temperature: 64, shortForecast: 'Cloudy', windSpeed: '8 mph', windDirection: 'W'),
      earthquakes: [
        Earthquake(
          magnitude: 3.2,
          place: '6 km N of Malibu, CA',
          time: DateTime(2026, 11, 29, 4, 20),
          latitude: 34.08,
          longitude: -118.78,
          depth: 7,
          distanceKm: 33.1,
          ringTag: 'City-wide',
        ),
      ],
      news: [storm],
    );

void main() {
  final verifier = BriefingVerifier();

  test('matched news is passed to the briefing as another source, by ring', () {
    final f = facts();
    final news = f.byId('N1')!;
    expect(news.source, FactSource.news);
    expect(news.ringTag, 'Nearby');
    expect(news.sourceLabel, 'KTLA · News report, not official');
    expect(news.displayText, storm.summary);
    expect(news.link, 'https://ktla.test/storm');

    final prompt = BriefingPromptBuilder.buildGroundedPrompt(f);
    expect(prompt, contains('Nearby Hazards (2.5-15 km): [N1] (KTLA · News report, not official) Evacuation warnings'));
    expect(prompt, contains('City-wide Hazards (>15 km): [Q1] (USGS)'));
    expect(prompt, contains('say it is a news report from that outlet'));
  });

  test('a briefing sentence grounded in a news story passes and carries the news label', () {
    final result = verifier.verify(
      'It is 64°F and Cloudy. [W1]\n'
      '🏘️ In Your Nearby Area\n'
      'KTLA reports evacuation warnings for burn areas in Pacific Palisades ahead of a storm. [N1]\n'
      '🌆 Across Your City (for your information)\n'
      'A magnitude 3.2 earthquake was recorded 33.1 km away, 6 km N of Malibu, CA. [Q1]',
      facts(),
    );
    expect(result.passed, true, reason: result.issues.join('\n'));
    final newsSentence = result.sentences.firstWhere((s) => s.factIds.contains('N1'));
    expect(newsSentence.sources, {'KTLA · News report, not official'});
  });

  test('a briefing sentence naming a place that is in no story or official data is removed', () {
    final result = verifier.verify(
      'It is 64°F and Cloudy. [W1] KTLA reports flooding in Topanga Canyon too. [N1]',
      facts(),
    );
    expect(result.removed.single.reason, contains('Topanga'));
  });

  test('a news story mentioned without citing it is removed', () {
    final noNews = SourceFactSet.from(
      weather: const WeatherInfo(temperature: 64, shortForecast: 'Cloudy', windSpeed: '8 mph', windDirection: 'W'),
    );
    final result = verifier.verify('It is 64°F and Cloudy. [W1] According to local news, roads are closed.', noNews);
    expect(result.removed.single.reason, contains('news'));
  });
}
