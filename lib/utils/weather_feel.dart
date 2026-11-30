/// Plain-code descriptions of the weather outside, so the briefing and the
/// header can say what it is like to step out (no AI involved).
enum SkyKind { clear, cloudy, rain, night }

class WeatherFeel {
  /// How the temperature feels: cold, cool, mild, warm or hot.
  static String feelFor(int temperature, {String unit = 'F'}) {
    final f = unit.toUpperCase() == 'C' ? temperature * 9 / 5 + 32 : temperature.toDouble();
    if (f < 50) return 'cold';
    if (f < 62) return 'cool';
    if (f < 73) return 'mild';
    if (f < 85) return 'warm';
    return 'hot';
  }

  static final _rain = RegExp(r'rain|shower|drizzle|thunder|storm|sleet', caseSensitive: false);
  static final _cloud = RegExp(r'cloud|overcast|fog|haze|smoke|mist', caseSensitive: false);

  /// True when the NWS short forecast says it is raining (or storming) now.
  static bool isRainingNow(String shortForecast) => _rain.hasMatch(shortForecast);

  /// What the sky looks like, used to tint the header.
  static SkyKind skyFor(String shortForecast, {bool isDaytime = true}) {
    if (isRainingNow(shortForecast)) return SkyKind.rain;
    if (!isDaytime) return SkyKind.night;
    if (_cloud.hasMatch(shortForecast)) return SkyKind.cloudy;
    return SkyKind.clear;
  }

  /// One plain line for the header, e.g. "Mild, no rain right now".
  static String summary(int temperature, String shortForecast, {String unit = 'F'}) {
    final feel = feelFor(temperature, unit: unit);
    final rain = isRainingNow(shortForecast) ? 'raining now' : 'no rain right now';
    return '${feel[0].toUpperCase()}${feel.substring(1)}, $rain';
  }
}
