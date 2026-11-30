import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../models/news_story.dart';

/// A local news RSS feed and the outlet name shown next to its stories.
class NewsFeed {
  final String outlet;
  final String url;
  const NewsFeed(this.outlet, this.url);
}

/// Result of fetching all feeds. Some feeds may fail while others succeed.
class NewsFetchResult {
  final List<NewsStory> stories;

  /// Outlets whose feed could not be reached or read.
  final List<String> failedOutlets;

  const NewsFetchResult({required this.stories, this.failedOutlets = const []});
}

/// Thrown when no news feed could be reached.
class NewsUnavailableException implements Exception {
  final List<String> outlets;
  const NewsUnavailableException(this.outlets);

  String get message =>
      "Local news is unavailable right now (couldn't reach ${outlets.join(' or ')}). "
      'Official weather and earthquake data are still shown.';

  @override
  String toString() => message;
}

/// Fetches local news stories from the last 24 hours from RSS feeds.
class NewsService {
  static const List<NewsFeed> defaultFeeds = [
    NewsFeed('KTLA', 'https://ktla.com/feed/'),
    NewsFeed('LA Times', 'https://www.latimes.com/california/rss2.0.xml'),
  ];

  static const Duration maxAge = Duration(hours: 24);

  final http.Client _client;
  final List<NewsFeed> feeds;
  final DateTime Function() _now;

  NewsService({
    http.Client? client,
    this.feeds = defaultFeeds,
    DateTime Function()? now,
  })  : _client = client ?? http.Client(),
        _now = now ?? DateTime.now;

  /// Fetches every feed and returns stories published in the last 24 hours,
  /// newest first. Throws [NewsUnavailableException] if every feed fails.
  Future<NewsFetchResult> fetchRecentStories() async {
    final results = await Future.wait(feeds.map(_fetchFeed));
    final stories = <NewsStory>[];
    final failed = <String>[];
    for (var i = 0; i < feeds.length; i++) {
      final r = results[i];
      if (r == null) {
        failed.add(feeds[i].outlet);
      } else {
        stories.addAll(r);
      }
    }
    if (failed.length == feeds.length) {
      throw NewsUnavailableException(failed);
    }

    final cutoff = _now().subtract(maxAge);
    final seen = <String>{};
    final recent = stories
        .where((s) => s.published.isAfter(cutoff))
        .where((s) => seen.add(s.link.isNotEmpty ? s.link : s.title))
        .toList()
      ..sort((a, b) => b.published.compareTo(a.published));
    return NewsFetchResult(stories: recent, failedOutlets: failed);
  }

  /// Returns the feed's stories, or null if it couldn't be reached or parsed.
  Future<List<NewsStory>?> _fetchFeed(NewsFeed feed) async {
    try {
      final response = await _client.get(Uri.parse(feed.url), headers: {
        'Accept': 'application/rss+xml, application/xml, text/xml',
        'User-Agent': 'MAWA/1.0 (Flutter)',
      }).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      return parseRss(response.body, feed.outlet);
    } catch (e) {
      debugPrint('MAWA News feed error (${feed.outlet}): $e');
      return null;
    }
  }

  /// Parses an RSS 2.0 document into stories. Items without a title or a
  /// readable date are skipped.
  static List<NewsStory> parseRss(String body, String outlet) {
    final doc = XmlDocument.parse(body);
    final stories = <NewsStory>[];
    for (final item in doc.findAllElements('item')) {
      final title = cleanText(_child(item, 'title'));
      final published = parseRfc822(_child(item, 'pubDate'));
      if (title.isEmpty || published == null) continue;
      stories.add(NewsStory(
        outlet: outlet,
        title: title,
        description: cleanText(_child(item, 'description')),
        link: _child(item, 'link').trim(),
        published: published,
      ));
    }
    return stories;
  }

  static String _child(XmlElement item, String name) =>
      item.getElement(name)?.innerText ?? '';

  /// Removes HTML tags and entities, the "[...]" truncation marker and the
  /// WordPress "The post ... appeared first on ..." footer.
  static String cleanText(String raw) {
    var s = raw
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'The post .* appeared first on .*', dotAll: true), '')
        .replaceAll('[&#8230;]', '')
        .replaceAll('[…]', '')
        .replaceAll('[...]', '');
    const entities = {
      '&amp;': '&', '&quot;': '"', '&#39;': "'", '&apos;': "'", '&lt;': '<',
      '&gt;': '>', '&nbsp;': ' ', '&#8217;': '’', '&#8216;': '‘', '&#8220;': '“',
      '&#8221;': '”', '&#8211;': '–', '&#8212;': '—', '&#8230;': '…',
    };
    entities.forEach((k, v) => s = s.replaceAll(k, v));
    s = s.replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m.group(1)!)));
    return s.replaceAll(' ', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static const _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };
  static const _zones = {
    'gmt': 0, 'ut': 0, 'utc': 0, 'z': 0, 'est': -5, 'edt': -4, 'cst': -6,
    'cdt': -5, 'mst': -7, 'mdt': -6, 'pst': -8, 'pdt': -7,
  };

  /// Parses RSS dates like `Sun, 29 Nov 2026 19:14:58 +0000` or `... GMT`.
  /// Returns the time in UTC, or null if the date can't be read.
  static DateTime? parseRfc822(String raw) {
    final m = RegExp(
      r'(\d{1,2})\s+([A-Za-z]{3})[a-z]*\s+(\d{4})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([+-]\d{4}|[A-Za-z]+)?',
    ).firstMatch(raw.trim());
    if (m == null) return null;
    final month = _months[m.group(2)!.toLowerCase()];
    if (month == null) return null;
    final utc = DateTime.utc(
      int.parse(m.group(3)!),
      month,
      int.parse(m.group(1)!),
      int.parse(m.group(4)!),
      int.parse(m.group(5)!),
      int.parse(m.group(6) ?? '0'),
    );
    final zone = m.group(7) ?? 'GMT';
    Duration offset;
    if (zone.startsWith('+') || zone.startsWith('-')) {
      final sign = zone.startsWith('-') ? -1 : 1;
      offset = Duration(
        hours: sign * int.parse(zone.substring(1, 3)),
        minutes: sign * int.parse(zone.substring(3, 5)),
      );
    } else {
      offset = Duration(hours: _zones[zone.toLowerCase()] ?? 0);
    }
    return utc.subtract(offset);
  }
}
