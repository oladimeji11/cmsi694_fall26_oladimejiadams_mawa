/// A local news story from an RSS feed.
class NewsStory {
  final String outlet;
  final String title;

  /// Plain-text description (HTML removed).
  final String description;
  final String link;
  final DateTime published;

  /// Set by the ring matcher.
  final String? matchedPlace;
  final String? ringTag;
  final double? distanceKm;

  /// One-sentence summary written by the model and checked against the story.
  final String? summary;

  const NewsStory({
    required this.outlet,
    required this.title,
    required this.description,
    required this.link,
    required this.published,
    this.matchedPlace,
    this.ringTag,
    this.distanceKm,
    this.summary,
  });

  /// Headline plus description: the only text the model may use.
  String get sourceText => '$title. $description';

  NewsStory copyWith({
    String? matchedPlace,
    String? ringTag,
    double? distanceKm,
    String? summary,
  }) {
    return NewsStory(
      outlet: outlet,
      title: title,
      description: description,
      link: link,
      published: published,
      matchedPlace: matchedPlace ?? this.matchedPlace,
      ringTag: ringTag ?? this.ringTag,
      distanceKm: distanceKm ?? this.distanceKm,
      summary: summary ?? this.summary,
    );
  }
}
