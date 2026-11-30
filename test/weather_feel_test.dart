import 'package:flutter_test/flutter_test.dart';
import 'package:mawa_app/utils/time_format.dart';
import 'package:mawa_app/utils/weather_feel.dart';

void main() {
  test('feel bands: cold, cool, mild, warm, hot', () {
    expect(WeatherFeel.feelFor(45), 'cold');
    expect(WeatherFeel.feelFor(55), 'cool');
    expect(WeatherFeel.feelFor(67), 'mild');
    expect(WeatherFeel.feelFor(78), 'warm');
    expect(WeatherFeel.feelFor(92), 'hot');
    expect(WeatherFeel.feelFor(20, unit: 'C'), 'mild'); // 68°F
  });

  test('rain detection from the NWS short forecast', () {
    expect(WeatherFeel.isRainingNow('Light Rain'), true);
    expect(WeatherFeel.isRainingNow('Chance Showers And Thunderstorms'), true);
    expect(WeatherFeel.isRainingNow('Mostly Cloudy'), false);
    expect(WeatherFeel.isRainingNow('Sunny'), false);
  });

  test('sky tint choice', () {
    expect(WeatherFeel.skyFor('Sunny'), SkyKind.clear);
    expect(WeatherFeel.skyFor('Mostly Cloudy'), SkyKind.cloudy);
    expect(WeatherFeel.skyFor('Patchy Fog'), SkyKind.cloudy);
    expect(WeatherFeel.skyFor('Rain Showers'), SkyKind.rain);
    expect(WeatherFeel.skyFor('Clear', isDaytime: false), SkyKind.night);
    expect(WeatherFeel.skyFor('Rain', isDaytime: false), SkyKind.rain);
  });

  test('header summary line', () {
    expect(WeatherFeel.summary(67, 'Mostly Cloudy'), 'Mild, no rain right now');
    expect(WeatherFeel.summary(48, 'Light Rain'), 'Cold, raining now');
  });

  test('friendly times and greetings', () {
    final now = DateTime(2026, 11, 29, 18, 0); // Sunday
    expect(friendlyTime(DateTime(2026, 11, 29, 15, 15), now: now), 'Today 3:15 PM');
    expect(friendlyTime(DateTime(2026, 11, 28, 9, 30), now: now), 'Yesterday 9:30 AM');
    expect(friendlyTime(DateTime(2026, 11, 26, 16, 31), now: now), 'Thu 4:31 PM');
    expect(greetingFor(DateTime(2026, 1, 1, 9)), 'Good morning');
    expect(greetingFor(DateTime(2026, 1, 1, 14)), 'Good afternoon');
    expect(greetingFor(DateTime(2026, 1, 1, 20)), 'Good evening');
  });
}
