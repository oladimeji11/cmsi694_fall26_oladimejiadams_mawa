import 'package:mawa_app/models/earthquake.dart';
import 'package:mawa_app/models/source_fact.dart';
import 'package:mawa_app/models/weather_alert.dart';
import 'package:mawa_app/models/weather_info.dart';

/// A saved model output for a sample and what the grounding check should do with it.
class SampleOutput {
  final String label;
  final String text;
  final bool expectPass;

  /// Number of sentences the check should remove (unknown place/event/news).
  final int expectRemoved;

  /// Number of fatal issues the check should find (wrong number/unknown tag).
  final int expectFatal;

  const SampleOutput({
    required this.label,
    required this.text,
    required this.expectPass,
    this.expectRemoved = 0,
    this.expectFatal = 0,
  });
}

/// One sample data set: verified facts plus saved model outputs.
class GroundingSample {
  final String name;
  final String description;
  final SourceFactSet facts;
  final List<SampleOutput> outputs;

  const GroundingSample({
    required this.name,
    required this.description,
    required this.facts,
    required this.outputs,
  });
}

Earthquake _quake(double mag, double km, String place, String ring, int hour, int minute) {
  return Earthquake(
    magnitude: mag,
    place: place,
    time: DateTime(2026, 11, 29, hour, minute),
    latitude: 34.0,
    longitude: -118.3,
    depth: 8.0,
    distanceKm: km,
    ringTag: ring,
  );
}

/// The five sample data sets used for the grounding evaluation.
final List<GroundingSample> groundingSamples = [
  // 1. Quiet day: weather only.
  GroundingSample(
    name: 'Sample 1: Quiet day',
    description: 'Weather only, no alerts or earthquakes.',
    facts: SourceFactSet.from(
      weather: const WeatherInfo(
        temperature: 68,
        shortForecast: 'Clear',
        windSpeed: '5 mph',
        windDirection: 'W',
        humidity: 50,
        precipitationChance: 0,
      ),
    ),
    outputs: const [
      SampleOutput(
        label: 'grounded answer',
        expectPass: true,
        text: '''Good morning! It is 68°F and Clear, with wind at 5 mph from the W and a 0% chance of rain. [W1]
📍 At Your Location
There is nothing to report at your location.
🏘️ In Your Nearby Area
There is nothing to report nearby.
🌆 Across Your City (for your information)
No alerts or earthquakes are reported across the city.''',
      ),
      SampleOutput(
        label: 'made-up earthquake place',
        expectPass: true,
        expectRemoved: 1,
        text: '''Good morning! It is 68°F and Clear. [W1]
📍 At Your Location
There is nothing to report at your location.
🏘️ In Your Nearby Area
A small earthquake shook Santa Monica early this morning.''',
      ),
      SampleOutput(
        label: 'made-up place at start of sentence',
        expectPass: true,
        expectRemoved: 1,
        text: '''It is 68°F and Clear. [W1] Malibu felt light shaking this morning.''',
      ),
      SampleOutput(
        label: 'wrong temperature',
        expectPass: false,
        expectFatal: 1,
        text: '''Good morning! It is 75°F and Clear. [W1]
📍 At Your Location
There is nothing to report at your location.''',
      ),
    ],
  ),

  // 2. One nearby quake and a heat warning.
  GroundingSample(
    name: 'Sample 2: Nearby quake + heat warning',
    description: 'One Nearby USGS earthquake and one NWS Excessive Heat Warning.',
    facts: SourceFactSet.from(
      weather: const WeatherInfo(
        temperature: 74,
        shortForecast: 'Sunny',
        windSpeed: '7 mph',
        windDirection: 'SW',
        humidity: 45,
        precipitationChance: 0,
      ),
      alerts: [
        WeatherAlert(
          event: 'Excessive Heat Warning',
          severity: 'Extreme',
          areaDesc: 'Los Angeles County',
          expires: DateTime(2026, 11, 29, 20, 0),
        ),
      ],
      earthquakes: [
        _quake(2.8, 5.2, '3 km NNW of Beverly Hills, CA', 'Nearby', 15, 15),
      ],
    ),
    outputs: const [
      SampleOutput(
        label: 'grounded answer',
        expectPass: true,
        text: '''Good afternoon! It is 74°F and Sunny. [W1]
📍 At Your Location
There is nothing to report at your location.
🏘️ In Your Nearby Area
A magnitude 2.8 earthquake was recorded 5.2 km away, 3 km NNW of Beverly Hills, CA, at 3:15 PM. [Q1]
🌆 Across Your City (for your information)
An Excessive Heat Warning is in effect for Los Angeles County until 8:00 PM. [A1]''',
      ),
      SampleOutput(
        label: 'wrong magnitude',
        expectPass: false,
        expectFatal: 1,
        text: '''Good afternoon! It is 74°F and Sunny. [W1]
🏘️ In Your Nearby Area
A magnitude 3.4 earthquake was recorded 5.2 km away near Beverly Hills, CA. [Q1]''',
      ),
      SampleOutput(
        label: 'wrong time',
        expectPass: false,
        expectFatal: 1,
        text: '''Good afternoon! It is 74°F and Sunny. [W1]
🌆 Across Your City (for your information)
An Excessive Heat Warning is in effect for Los Angeles County until 10:00 PM. [A1]''',
      ),
    ],
  ),

  // 3. Several quakes across all rings.
  GroundingSample(
    name: 'Sample 3: Quakes in every ring',
    description: 'Three USGS earthquakes: one Here, one Nearby, one City-wide.',
    facts: SourceFactSet.from(
      weather: const WeatherInfo(
        temperature: 65,
        shortForecast: 'Partly Cloudy',
        windSpeed: '10 mph',
        windDirection: 'NW',
        humidity: 60,
        precipitationChance: 10,
      ),
      earthquakes: [
        _quake(3.1, 1.8, '2 km E of Culver City, CA', 'Here', 9, 42),
        _quake(2.6, 9.4, '8 km SW of Glendale, CA', 'Nearby', 6, 5),
        _quake(4.0, 32.7, '10 km N of Malibu, CA', 'City-wide', 1, 30),
      ],
    ),
    outputs: const [
      SampleOutput(
        label: 'grounded answer',
        expectPass: true,
        text: '''Good morning. It is 65°F and Partly Cloudy with a 10% chance of rain. [W1]
📍 At Your Location
A magnitude 3.1 earthquake was recorded 1.8 km from you, 2 km E of Culver City, CA, at 9:42 AM. [Q1]
🏘️ In Your Nearby Area
A magnitude 2.6 earthquake occurred 9.4 km away, 8 km SW of Glendale, CA. [Q2]
🌆 Across Your City (for your information)
A magnitude 4.0 earthquake was recorded 32.7 km away, 10 km N of Malibu, CA, at 1:30 AM. [Q3]''',
      ),
      SampleOutput(
        label: 'made-up citation tag',
        expectPass: false,
        expectFatal: 1,
        text: '''Good morning. It is 65°F and Partly Cloudy. [W1]
🌆 Across Your City (for your information)
A magnitude 4.0 earthquake was recorded 32.7 km away. [Q4]''',
      ),
      SampleOutput(
        label: 'wrong earthquake count in words',
        expectPass: false,
        expectFatal: 1,
        text: '''It is 65°F. [W1]
🌆 Across Your City (for your information)
Two earthquakes were recorded across the city overnight. [Q3]''',
      ),
      SampleOutput(
        label: 'correct earthquake counts in words (allowed)',
        expectPass: true,
        text: '''Three earthquakes were recorded in total, with one earthquake at your location. [Q1, Q2, Q3]''',
      ),
      SampleOutput(
        label: 'rounded numbers (allowed)',
        expectPass: true,
        text: '''It is 65°F. [W1]
📍 At Your Location
A magnitude 3.1 earthquake was recorded about 2 km from you. [Q1]
🌆 Across Your City (for your information)
A magnitude 4 earthquake was recorded about 33 km away. [Q3]''',
      ),
    ],
  ),

  // 4. Several NWS alerts, no quakes.
  GroundingSample(
    name: 'Sample 4: Several NWS alerts',
    description: 'Two NWS alerts (Wind Advisory, Red Flag Warning) and no earthquakes.',
    facts: SourceFactSet.from(
      weather: const WeatherInfo(
        temperature: 80,
        shortForecast: 'Mostly Sunny',
        windSpeed: '15 to 25 mph',
        windDirection: 'NE',
        humidity: 12,
        precipitationChance: 0,
      ),
      alerts: [
        WeatherAlert(
          event: 'Wind Advisory',
          severity: 'Moderate',
          areaDesc: 'Santa Clarita Valley; San Fernando Valley',
          expires: DateTime(2026, 11, 29, 18, 0),
        ),
        const WeatherAlert(
          event: 'Red Flag Warning',
          severity: 'Severe',
          areaDesc: 'Los Angeles County Mountains',
        ),
      ],
    ),
    outputs: const [
      SampleOutput(
        label: 'grounded answer',
        expectPass: true,
        text: '''Hello! It is 80°F and Mostly Sunny, with NE winds of 15 to 25 mph and 12% humidity. [W1]
📍 At Your Location
There is nothing to report at your location.
🏘️ In Your Nearby Area
There is nothing to report nearby.
🌆 Across Your City (for your information)
A Wind Advisory covers the Santa Clarita Valley and San Fernando Valley until 6:00 PM. [A1] A Red Flag Warning is in effect for the Los Angeles County Mountains. [A2]''',
      ),
      SampleOutput(
        label: 'made-up alerts',
        expectPass: true,
        expectRemoved: 2,
        text: '''Hello! It is 80°F and Mostly Sunny. [W1]
🌆 Across Your City (for your information)
A Wind Advisory covers the San Fernando Valley. [A1] A Tornado Watch has also been issued. A Winter Storm Warning is expected tonight.''',
      ),
    ],
  ),

  // 5. Mixed data; outputs include a news story and a wrong distance.
  GroundingSample(
    name: 'Sample 5: Mixed data + news',
    description:
        'Weather, one Nearby quake and one NWS advisory. Bad outputs add a news story and a wrong distance.',
    facts: SourceFactSet.from(
      weather: const WeatherInfo(
        temperature: 70,
        shortForecast: 'Cloudy',
        windSpeed: '6 mph',
        windDirection: 'S',
        humidity: 70,
        precipitationChance: 30,
      ),
      alerts: [
        WeatherAlert(
          event: 'Dense Fog Advisory',
          severity: 'Minor',
          areaDesc: 'Los Angeles County Coast',
          expires: DateTime(2026, 11, 29, 10, 0),
        ),
      ],
      earthquakes: [
        _quake(2.5, 12.0, '11 km S of Pasadena, CA', 'Nearby', 7, 20),
      ],
    ),
    outputs: const [
      SampleOutput(
        label: 'grounded answer',
        expectPass: true,
        text: '''Good morning! It is 70°F and Cloudy with a 30% chance of rain. [W1]
📍 At Your Location
There is nothing to report at your location.
🏘️ In Your Nearby Area
A magnitude 2.5 earthquake was recorded 12.0 km away, 11 km S of Pasadena, CA, at 7:20 AM. [Q1]
🌆 Across Your City (for your information)
A Dense Fog Advisory covers the Los Angeles County Coast until 10:00 AM. [A1]''',
      ),
      SampleOutput(
        label: 'news story added',
        expectPass: true,
        expectRemoved: 1,
        text: '''Good morning! It is 70°F and Cloudy. [W1]
🏘️ In Your Nearby Area
A magnitude 2.5 earthquake was recorded 12.0 km away. [Q1] According to local news, a water main broke downtown overnight.''',
      ),
      SampleOutput(
        label: 'wrong distance',
        expectPass: false,
        expectFatal: 1,
        text: '''Good morning! It is 70°F and Cloudy. [W1]
🏘️ In Your Nearby Area
A magnitude 2.5 earthquake was recorded 20 km away. [Q1]''',
      ),
    ],
  ),
];
