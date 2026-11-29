import '../models/earthquake.dart';
import '../models/weather_alert.dart';
import '../models/weather_info.dart';

/// Helper utility that constructs a privacy-safe, resident-friendly LLM briefing prompt.
/// Guarantees that user names, street addresses, and exact GPS coordinates are NEVER sent to the AI model.
class BriefingPromptBuilder {
  static String buildPrompt({
    WeatherInfo? weather,
    List<WeatherAlert> alerts = const [],
    List<Earthquake> earthquakes = const [],
  }) {
    final hereQuakes = earthquakes.where((e) => e.ringTag == 'Here').toList();
    final nearbyQuakes = earthquakes.where((e) => e.ringTag == 'Nearby').toList();
    final cityQuakes = earthquakes.where((e) => e.ringTag == 'City-wide').toList();

    final buffer = StringBuffer();
    buffer.writeln(
      'You are a warm, articulate, and reassuring local weather and environmental safety companion.',
    );
    buffer.writeln(
      'Your job is to synthesize raw environmental data into a smooth, natural, beautifully written safety briefing for a resident. DO NOT copy-paste raw data lines or mechanical bullet points. Instead, summarize everything in fluid, easy-to-read, conversational sentences.',
    );
    buffer.writeln('');
    buffer.writeln(
      'Organize your briefing into these 3 natural sections with these exact headers:',
    );
    buffer.writeln('📍 At Your Location');
    buffer.writeln('🏘️ In Your Nearby Area');
    buffer.writeln('🌆 Across Your City (for your information)');
    buffer.writeln('');
    buffer.writeln('--- RAW DATA FOR SYNTHESIS ---');

    if (weather != null) {
      buffer.writeln(
        'Weather: ${weather.temperature}°${weather.temperatureUnit}, ${weather.shortForecast}, Wind: ${weather.windSpeed} ${weather.windDirection}, Humidity: ${weather.humidity ?? '--'}%.',
      );
    }

    buffer.writeln(
        'Here Hazards (0-2.5 km): ${hereQuakes.isEmpty ? "None" : hereQuakes.map((q) => "Magnitude ${q.magnitude.toStringAsFixed(1)} earthquake ${q.distanceKm.toStringAsFixed(1)} km away in ${q.place}").join("; ")}');

    buffer.writeln(
        'Nearby Hazards (2.5-15 km): ${nearbyQuakes.isEmpty ? "None" : nearbyQuakes.map((q) => "Magnitude ${q.magnitude.toStringAsFixed(1)} earthquake ${q.distanceKm.toStringAsFixed(1)} km away in ${q.place}").join("; ")}');

    final cityList = <String>[];
    for (final a in alerts) {
      cityList.add('${a.event} (${a.severity} severity) in ${a.areaDesc}');
    }
    for (final q in cityQuakes) {
      cityList.add(
          'Magnitude ${q.magnitude.toStringAsFixed(1)} earthquake ${q.distanceKm.toStringAsFixed(1)} km away in ${q.place}');
    }
    buffer.writeln(
        'City-wide Hazards (>15 km): ${cityList.isEmpty ? "None" : cityList.join("; ")}');
    buffer.writeln('--- END RAW DATA ---');

    buffer.writeln('');
    buffer.writeln('WRITING GUIDELINES:');
    buffer.writeln(
        '1. Start with a warm greeting and brief summary of the weather.');
    buffer.writeln(
        '2. Under "📍 At Your Location", if there are no hazards, state warmly that their immediate location is safe and quiet.');
    buffer.writeln(
        '3. Under "🏘️ In Your Nearby Area", summarize nearby seismic or weather activity in smooth, natural sentences.');
    buffer.writeln(
        '4. Under "🌆 Across Your City (for your information)", mention city-wide alerts as general helpful awareness.');
    buffer.writeln(
        '5. Write naturally in complete, engaging sentences. Keep it under 130 words.');

    return buffer.toString();
  }
}
