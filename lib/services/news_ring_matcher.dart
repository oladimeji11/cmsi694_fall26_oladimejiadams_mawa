import 'package:geolocator/geolocator.dart';

import '../data/la_places.dart';
import '../models/news_story.dart';

/// Matches news stories to closeness rings with plain code (no AI).
///
/// A story is matched when its headline or description names a place from a
/// fixed list. Its ring comes from the distance between that place and the
/// resident: Here ≤ 2.5 km, Nearby ≤ 15 km, City-wide ≤ 50 km. Stories with
/// no matching place, or whose place is farther than 50 km, are dropped.
class NewsRingMatcher {
  static const double hereKm = 2.5;
  static const double nearbyKm = 15.0;
  static const double maxKm = 50.0;
  static const int maxStories = 5;

  final List<NearbyPlace> places;

  /// Every name/alias, longest first, so "West Hollywood" wins over "Hollywood"
  /// and "East Los Angeles" over "Los Angeles".
  late final List<MapEntry<String, NearbyPlace>> _names = [
    for (final p in places)
      for (final n in p.allNames) MapEntry(n, p),
  ]..sort((a, b) => b.key.length.compareTo(a.key.length));

  NewsRingMatcher({this.places = laPlaces});

  /// Places named in [text]. Matching is case-sensitive on whole words, and a
  /// longer name hides the shorter names inside it.
  List<NearbyPlace> placesIn(String text) {
    var masked = text;
    final found = <NearbyPlace>[];
    for (final entry in _names) {
      final pattern = RegExp('(?<![A-Za-z])${RegExp.escape(entry.key)}(?![A-Za-z])');
      if (pattern.hasMatch(masked)) {
        if (!found.contains(entry.value)) found.add(entry.value);
        masked = masked.replaceAll(pattern, '#' * entry.key.length);
      }
    }
    return found;
  }

  /// Returns the matched stories with ring, place and distance set, closest
  /// ring first and newest first within a ring, capped at [maxStories].
  List<NewsStory> match(List<NewsStory> stories, double userLat, double userLong) {
    final matched = <NewsStory>[];
    for (final story in stories) {
      var found = placesIn(story.sourceText);
      if (found.isEmpty) continue;
      // A specific place ("Altadena") beats Los Angeles as a whole.
      if (found.any((p) => !p.isGeneric)) {
        found = found.where((p) => !p.isGeneric).toList();
      }

      // Among the specific places named, use the one closest to the resident.
      NearbyPlace? best;
      var bestKm = double.infinity;
      for (final p in found) {
        final km = Geolocator.distanceBetween(userLat, userLong, p.latitude, p.longitude) / 1000.0;
        if (km < bestKm) {
          best = p;
          bestKm = km;
        }
      }
      if (best == null || bestKm > maxKm) continue;

      matched.add(story.copyWith(
        matchedPlace: best.name,
        distanceKm: bestKm,
        ringTag: ringFor(bestKm),
      ));
    }

    const order = {'Here': 0, 'Nearby': 1, 'City-wide': 2};
    matched.sort((a, b) {
      final ring = order[a.ringTag]!.compareTo(order[b.ringTag]!);
      return ring != 0 ? ring : b.published.compareTo(a.published);
    });
    return matched.take(maxStories).toList();
  }

  static String ringFor(double km) {
    if (km <= hereKm) return 'Here';
    if (km <= nearbyKm) return 'Nearby';
    return 'City-wide';
  }
}
