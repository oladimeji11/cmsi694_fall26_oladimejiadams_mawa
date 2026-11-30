import '../utils/weather_feel.dart';
import 'earthquake.dart';
import 'news_story.dart';
import 'weather_alert.dart';
import 'weather_info.dart';

/// Where a verified fact came from.
enum FactSource { usgs, nws, news }

/// What kind of item a fact describes.
enum FactKind { weather, alert, earthquake, news }

/// Number categories the grounding check knows how to verify.
enum NumberKind { magnitude, distance, temperature, percent, wind }

/// One verified item of source data (a weather reading, an NWS alert, a USGS
/// earthquake or a news story) with everything the grounding check needs to
/// compare AI text against it.
class SourceFact {
  /// Short tag the model cites, e.g. `W1`, `A1`, `Q1`, `N1`.
  final String id;
  final FactSource source;

  /// Name of the news outlet when [source] is [FactSource.news].
  final String? outletName;
  final FactKind kind;

  /// Human-readable line shown in the prompt and in the plain item list.
  final String displayText;

  /// Ring the item belongs to: `Here`, `Nearby`, `City-wide`, or null for weather.
  final String? ringTag;

  /// Numbers that may be stated about this fact, grouped by kind.
  final Map<NumberKind, Set<double>> numbers;

  /// Clock times (normalized `h:mm AM`) that may be stated about this fact.
  final Set<String> times;

  /// Place names, event names and other words that may be stated about this fact.
  final Set<String> names;

  /// News only: link to the story, publish time, and the headline plus
  /// description (lowercase) that the model was allowed to use.
  final String? link;
  final DateTime? publishedAt;
  final String sourceText;

  const SourceFact({
    required this.id,
    required this.source,
    this.outletName,
    required this.kind,
    required this.displayText,
    this.ringTag,
    this.numbers = const {},
    this.times = const {},
    this.names = const {},
    this.link,
    this.publishedAt,
    this.sourceText = '',
  });

  static const String newsDisclaimer = 'News report, not official';

  /// Label shown next to the item, e.g. `USGS`, `NWS` or the outlet name.
  String get sourceLabel {
    switch (source) {
      case FactSource.usgs:
        return 'USGS';
      case FactSource.nws:
        return 'NWS';
      case FactSource.news:
        return '${outletName ?? 'News'} · $newsDisclaimer';
    }
  }
}

/// The full set of verified facts for one briefing. The prompt, the grounding
/// check and the plain-list fallback are all built from this same object, so
/// they always use identical wording and numbers.
class SourceFactSet {
  final List<SourceFact> facts;

  SourceFactSet(this.facts);

  factory SourceFactSet.from({
    WeatherInfo? weather,
    List<WeatherAlert> alerts = const [],
    List<Earthquake> earthquakes = const [],
    List<NewsStory> news = const [],
  }) {
    final facts = <SourceFact>[];

    if (weather != null) {
      final windNumbers = _numbersIn(weather.windSpeed);
      // Plain-code feel and rain status so the briefing can say what it is
      // like to step outside, using grounded words.
      final feel = WeatherFeel.feelFor(weather.temperature, unit: weather.temperatureUnit);
      final rainNow = WeatherFeel.isRainingNow(weather.shortForecast)
          ? 'raining right now'
          : 'not raining right now';
      final parts = <String>[
        '${weather.temperature}°${weather.temperatureUnit} (feels $feel)',
        weather.shortForecast,
        rainNow,
        'wind ${weather.windSpeed} ${weather.windDirection}'.trim(),
        if (weather.humidity != null) 'humidity ${weather.humidity}%',
        if (weather.precipitationChance != null)
          'chance of rain ${weather.precipitationChance}%',
      ];
      facts.add(SourceFact(
        id: 'W1',
        source: FactSource.nws,
        kind: FactKind.weather,
        displayText: 'Current weather: ${parts.join(', ')}',
        numbers: {
          NumberKind.temperature: {weather.temperature.toDouble()},
          NumberKind.wind: windNumbers,
          NumberKind.percent: {
            if (weather.humidity != null) weather.humidity!.toDouble(),
            if (weather.precipitationChance != null)
              weather.precipitationChance!.toDouble(),
          },
        },
        names: _wordsIn('${weather.shortForecast} ${weather.windDirection} feels $feel $rainNow'),
      ));
    }

    for (var i = 0; i < alerts.length; i++) {
      final a = alerts[i];
      final until = a.expires != null ? ', until ${formatTime(a.expires!.toLocal())}' : '';
      facts.add(SourceFact(
        id: 'A${i + 1}',
        source: FactSource.nws,
        kind: FactKind.alert,
        ringTag: 'City-wide',
        displayText: '${a.event} (${a.severity} severity) for ${shortAreas(a.areaDesc)}$until',
        times: {if (a.expires != null) formatTime(a.expires!.toLocal())},
        names: _wordsIn('${a.event} ${a.severity} ${a.areaDesc}'),
      ));
    }

    for (var i = 0; i < earthquakes.length; i++) {
      final q = earthquakes[i];
      final mag = q.magnitude.toStringAsFixed(1);
      final dist = q.distanceKm.toStringAsFixed(1);
      final time = formatTime(q.time);
      final day = weekdayName(q.time);
      facts.add(SourceFact(
        id: 'Q${i + 1}',
        source: FactSource.usgs,
        kind: FactKind.earthquake,
        ringTag: q.ringTag,
        displayText:
            'Magnitude $mag earthquake, $dist km away, ${q.place}, at $time on $day',
        numbers: {
          NumberKind.magnitude: {double.parse(mag)},
          // Distance from the user, plus any distance in the USGS place text
          // (e.g. "5 km NNW of Beverly Hills, CA").
          NumberKind.distance: {double.parse(dist), ..._numbersIn(q.place)},
        },
        times: {time},
        names: {..._wordsIn(q.place), day.toLowerCase()},
      ));
    }

    for (var i = 0; i < news.length; i++) {
      final n = news[i];
      final numbers = _numbersIn(n.sourceText);
      final local = n.published.toLocal();
      facts.add(SourceFact(
        id: 'N${i + 1}',
        source: FactSource.news,
        outletName: n.outlet,
        kind: FactKind.news,
        ringTag: n.ringTag,
        displayText: n.summary ?? n.title,
        // Any number in the story may be repeated, whatever its kind.
        numbers: {for (final k in NumberKind.values) k: numbers},
        times: {formatTime(local), ..._timesIn(n.sourceText)},
        names: {
          ..._wordsIn('${n.sourceText} ${n.matchedPlace ?? ''} ${n.outlet}'),
          weekdayName(local).toLowerCase(),
        },
        link: n.link,
        publishedAt: n.published,
        sourceText: n.sourceText.toLowerCase(),
      ));
    }

    return SourceFactSet(facts);
  }

  bool get isEmpty => facts.isEmpty;

  SourceFact? byId(String id) {
    for (final f in facts) {
      if (f.id == id) return f;
    }
    return null;
  }

  Iterable<SourceFact> whereRing(String ring) => facts.where((f) => f.ringTag == ring);

  /// Every word (lowercase) that appears in any fact's names.
  Set<String> get allNames => {for (final f in facts) ...f.names};

  /// Every allowed number of the given kind across all facts.
  Set<double> numbersOf(NumberKind kind) => {
        for (final f in facts) ...?f.numbers[kind],
      };

  Set<String> get allTimes => {for (final f in facts) ...f.times};

  /// Distinct source labels in this set, e.g. `{NWS, USGS}`.
  Set<String> get sourceLabels => {for (final f in facts) f.sourceLabel};

  /// NWS alerts can list dozens of zones. Show at most [max], Los Angeles
  /// zones first, then "+ N more areas".
  static String shortAreas(String areaDesc, {int max = 3}) {
    final areas = areaDesc
        .split(';')
        .map((a) => a.trim())
        .where((a) => a.isNotEmpty)
        .toList();
    if (areas.length <= max) return areas.join('; ');
    final la = areas.where((a) => a.contains('Los Angeles')).toList();
    final shown = [...la, ...areas.where((a) => !la.contains(a))].take(max).toList();
    final more = areas.length - shown.length;
    return '${shown.join('; ')} + $more more area${more == 1 ? '' : 's'}';
  }

  /// Formats a time as `h:mm AM` (e.g. `3:15 PM`). Shared by the prompt and the check.
  static String formatTime(DateTime t) {
    final hour12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final period = t.hour < 12 ? 'AM' : 'PM';
    return '$hour12:${t.minute.toString().padLeft(2, '0')} $period';
  }

  static String weekdayName(DateTime t) => const [
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
        'Sunday',
      ][t.weekday - 1];

  static Set<double> _numbersIn(String text) => RegExp(r'\d+(?:\.\d+)?')
      .allMatches(text)
      .map((m) => double.parse(m.group(0)!))
      .toSet();

  static Set<String> _timesIn(String text) => RegExp(r'\b(\d{1,2})(?::(\d{2}))?\s*([AaPp])\.?\s?[Mm]\b')
      .allMatches(text)
      .map((m) => '${int.parse(m.group(1)!)}:${m.group(2) ?? '00'} ${m.group(3)!.toUpperCase()}M')
      .toSet();

  static Set<String> _wordsIn(String text) => RegExp(r"[A-Za-z][A-Za-z'.-]*")
      .allMatches(text)
      .map((m) => m.group(0)!.toLowerCase().replaceAll(RegExp(r'[.]+$'), ''))
      .toSet();
}
