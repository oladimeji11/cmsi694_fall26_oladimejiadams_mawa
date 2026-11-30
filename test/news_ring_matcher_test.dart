import 'package:flutter_test/flutter_test.dart';
import 'package:mawa_app/models/news_story.dart';
import 'package:mawa_app/services/news_ring_matcher.dart';

NewsStory story(String title, {String desc = '', int hour = 12}) => NewsStory(
      outlet: 'KTLA',
      title: title,
      description: desc,
      link: 'https://ktla.test/$title',
      published: DateTime.utc(2026, 11, 29, hour),
    );

void main() {
  // LMU / Westchester.
  const lat = 33.9700;
  const lng = -118.4180;
  final matcher = NewsRingMatcher();

  test('matches stories to rings by distance from the resident', () {
    final result = matcher.match([
      story('Brush fire near Playa Vista'), // ~0.4 km  -> Here
      story('Flooding closes streets in Culver City'), // ~6 km -> Nearby
      story('Power outage hits Pasadena'), // ~30 km -> City-wide
    ], lat, lng);

    expect({for (final s in result) s.matchedPlace: s.ringTag}, {
      'Playa Vista': 'Here',
      'Culver City': 'Nearby',
      'Pasadena': 'City-wide',
    });
  });

  test('stories with no place from the list are dropped', () {
    final result = matcher.match([
      story('Auburn upsets Alabama in college football'),
      story('Thanksgiving travel ends with delays nationwide'),
    ], lat, lng);
    expect(result, isEmpty);
  });

  test('places farther than 50 km are dropped', () {
    final result = matcher.match([story('Wildfire grows in Santa Clarita')], 34.4, -119.7); // Santa Barbara
    expect(result, isEmpty);
  });

  test('a longer place name wins over a shorter one inside it', () {
    expect(matcher.placesIn('Crash in West Hollywood').map((p) => p.name), ['West Hollywood']);
    expect(matcher.placesIn('Fire in East Los Angeles').map((p) => p.name), ['East Los Angeles']);
  });

  test('matching is case-sensitive so ordinary words are not places', () {
    expect(matcher.placesIn('a venice-style canal and a glendale road'), isEmpty);
  });

  test('uses the closest named place when a story names several', () {
    final result = matcher.match(
        [story('Storm hits Culver City', desc: 'Flooding reported in Westchester and Pasadena.')], lat, lng);
    expect(result.single.matchedPlace, 'Westchester');
    expect(result.single.ringTag, 'Here');
  });

  test('a specific place wins over Los Angeles as a whole, even if farther away', () {
    final result = matcher.match(
        [story('Man arrested after bicycle chase in Altadena', desc: 'Los Angeles County deputies responded.')],
        lat, lng);
    expect(result.single.matchedPlace, 'Altadena');
    expect(result.single.ringTag, 'City-wide');
  });

  test('a story naming only Los Angeles is City-wide', () {
    final result = matcher.match([story('Evacuation warnings issued for L.A. County burn areas')], lat, lng);
    expect(result.single.matchedPlace, 'Los Angeles');
    expect(result.single.ringTag, 'City-wide');
  });

  test('stories that repeat each other are kept once', () {
    final result = matcher.match([
      story('Evacuation warnings issued for L.A. County burn areas ahead of storm', hour: 11),
      story('L.A. County burn scars under evacuation warning again as SoCal prepares for rain', hour: 10),
      story('Brush fire in Culver City', hour: 9),
    ], lat, lng);
    expect(result.length, 2);
    expect(result.map((s) => s.title), contains('Brush fire in Culver City'));
  });

  test('different stories about the same place are not treated as duplicates', () {
    expect(NewsRingMatcher.isDuplicate('Brush fire in Culver City', 'Culver City council approves budget'), false);
  });

  test('sports stories naming a school are not matched to a neighborhood', () {
    expect(matcher.match([story('Washington takedown of Oregon helps Indiana, UCLA')], lat, lng), isEmpty);
  });

  test('keeps at most five stories, closest ring first', () {
    const topics = ['Fire', 'Crash', 'Flooding', 'Outage', 'Parade', 'Protest', 'Closure', 'Rescue'];
    final many = [for (var i = 0; i < 8; i++) story('${topics[i]} reported in Pasadena', hour: i)]
      ..add(story('Fire in Westchester'));
    final result = matcher.match(many, lat, lng);
    expect(result.length, NewsRingMatcher.maxStories);
    expect(result.first.matchedPlace, 'Westchester');
  });
}
