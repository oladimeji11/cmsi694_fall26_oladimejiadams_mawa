import 'package:flutter_test/flutter_test.dart';
import 'package:mawa_app/models/earthquake.dart';
import 'package:mawa_app/models/source_fact.dart';
import 'package:mawa_app/models/weather_alert.dart';
import 'package:mawa_app/models/weather_info.dart';
import 'package:mawa_app/services/briefing_prompt_builder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BriefingPromptBuilder Privacy & Ring Tests', () {
    test('buildPrompt asks for one short synthesized paragraph and keeps the ring data', () {
      const weather = WeatherInfo(
        temperature: 74,
        temperatureUnit: 'F',
        shortForecast: 'Sunny',
        windSpeed: '7 mph',
        windDirection: 'SW',
        humidity: 45,
        precipitationChance: 0,
      );

      final prompt = BriefingPromptBuilder.buildPrompt(
        weather: weather,
        alerts: [
          const WeatherAlert(
            event: 'Excessive Heat Warning',
            severity: 'Extreme',
            areaDesc: 'Los Angeles County',
          )
        ],
        earthquakes: [
          Earthquake(
            magnitude: 2.8,
            place: 'Beverly Hills, CA',
            time: DateTime.now(),
            latitude: 34.07,
            longitude: -118.40,
            depth: 5.0,
            distanceKm: 5.2,
            ringTag: 'Nearby',
          ),
        ],
      );

      // One short paragraph that leads with the bottom line and groups items.
      expect(prompt, contains('ONE paragraph of 3 to 5 sentences, at most 90 words'));
      expect(prompt, contains('No headers, no bullet points'));
      expect(prompt, contains('The second sentence is the most important thing happening'));
      expect(prompt, contains('Never list every earthquake'));
      expect(prompt, isNot(contains('📍 At Your Location')));
      expect(prompt, contains('The first sentence says what it is like if the resident steps outside right now'));
      expect(prompt, contains('74°F (feels warm), Sunny, not raining right now'));

      expect(prompt, contains('Here Hazards (0-2.5 km): None'));
      expect(prompt, contains('Beverly Hills, CA'));
      expect(prompt, contains('Excessive Heat Warning'));
      expect(prompt, contains('74°F'));
    });

    test('buildPrompt tells the model to use only the data provided and add no other facts', () {
      final prompt = BriefingPromptBuilder.buildPrompt(
        weather: const WeatherInfo(
          temperature: 74,
          shortForecast: 'Sunny',
          windSpeed: '7 mph',
          windDirection: 'SW',
        ),
        alerts: [
          const WeatherAlert(
            event: 'Excessive Heat Warning',
            severity: 'Extreme',
            areaDesc: 'Los Angeles County',
          )
        ],
        earthquakes: [
          Earthquake(
            magnitude: 2.8,
            place: 'Beverly Hills, CA',
            time: DateTime(2026, 11, 29, 15, 15),
            latitude: 34.07,
            longitude: -118.40,
            depth: 5.0,
            distanceKm: 5.2,
            ringTag: 'Nearby',
          ),
        ],
      );

      expect(prompt, contains('Use ONLY the facts in the DATA block'));
      expect(prompt, contains('Do not add any other facts'));
      expect(prompt, contains('news story'));
      expect(prompt, contains('[W1] (NWS)'));
      expect(prompt, contains('[A1] (NWS) Excessive Heat Warning'));
      expect(prompt,
          contains('[Q1] (USGS) Magnitude 2.8 earthquake, 5.2 km away, Beverly Hills, CA, at 3:15 PM'));
    });

    test('buildRetryPrompt lists the problems from the failed check', () {
      final facts = SourceFactSet.from(
        weather: const WeatherInfo(
          temperature: 74,
          shortForecast: 'Sunny',
          windSpeed: '7 mph',
          windDirection: 'SW',
        ),
      );
      final prompt = BriefingPromptBuilder.buildRetryPrompt(
          facts, ['names "Malibu", which is not in the data']);
      expect(prompt, contains('Use ONLY the facts in the DATA block'));
      expect(prompt, contains('FAILED THE FACT CHECK'));
      expect(prompt, contains('Malibu'));
    });

    test('buildPrompt guarantees zero personal data (no name, no street address, no GPS coords)', () {
      final prompt = BriefingPromptBuilder.buildPrompt(
        weather: const WeatherInfo(
          temperature: 72,
          shortForecast: 'Clear',
          windSpeed: '5 mph',
          windDirection: 'W',
        ),
      );

      // Verify privacy constraints
      expect(prompt, isNot(contains('Oladimeji')));
      expect(prompt, isNot(contains('1 LMU Drive')));
      expect(prompt, isNot(contains('34.0522')));
      expect(prompt, isNot(contains('-118.2437')));
    });
  });
}
