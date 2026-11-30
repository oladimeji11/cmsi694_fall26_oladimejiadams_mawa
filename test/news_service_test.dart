import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mawa_app/services/news_service.dart';

String rss(List<String> items) => '''<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0"><channel><title>Feed</title>${items.join()}</channel></rss>''';

String item(String title, String date, {String desc = 'Desc.', String link = 'https://x.test/a'}) =>
    '<item><title>$title</title><link>$link</link><pubDate>$date</pubDate>'
    '<description><![CDATA[$desc]]></description></item>';

void main() {
  final now = DateTime.utc(2026, 11, 29, 20, 0);

  test('fetches stories from the last 24 hours, newest first, from every feed', () async {
    final client = MockClient((req) async {
      if (req.url.host == 'ktla.test') {
        return http.Response(
            rss([
              item('Fire in Venice', 'Sun, 29 Nov 2026 19:00:00 +0000', link: 'https://ktla.test/1'),
              item('Old story', 'Fri, 27 Nov 2026 10:00:00 +0000', link: 'https://ktla.test/2'),
            ]),
            200);
      }
      return http.Response(
          rss([item('Flooding in Long Beach', 'Sun, 29 Nov 2026 12:30:00 GMT', link: 'https://lat.test/1')]),
          200);
    });
    final service = NewsService(
      client: client,
      now: () => now,
      feeds: const [NewsFeed('KTLA', 'https://ktla.test/feed'), NewsFeed('LA Times', 'https://lat.test/rss')],
    );

    final result = await service.fetchRecentStories();
    expect(result.stories.map((s) => s.title), ['Fire in Venice', 'Flooding in Long Beach']);
    expect(result.stories.first.outlet, 'KTLA');
    expect(result.stories.last.outlet, 'LA Times');
    expect(result.failedOutlets, isEmpty);
  });

  test('one unreachable feed is reported but the other feed still loads', () async {
    final client = MockClient((req) async => req.url.host == 'ktla.test'
        ? http.Response('down', 503)
        : http.Response(rss([item('Story', 'Sun, 29 Nov 2026 19:00:00 GMT')]), 200));
    final service = NewsService(
      client: client,
      now: () => now,
      feeds: const [NewsFeed('KTLA', 'https://ktla.test/feed'), NewsFeed('LA Times', 'https://lat.test/rss')],
    );

    final result = await service.fetchRecentStories();
    expect(result.stories.length, 1);
    expect(result.failedOutlets, ['KTLA']);
  });

  test('all feeds unreachable throws a clear NewsUnavailableException', () async {
    final client = MockClient((req) async => throw http.ClientException('offline'));
    final service = NewsService(client: client, now: () => now);

    await expectLater(
      service.fetchRecentStories(),
      throwsA(isA<NewsUnavailableException>().having(
          (e) => e.message, 'message', allOf(contains('Local news is unavailable'), contains('KTLA')))),
    );
  });

  test('malformed XML counts as an unreachable feed instead of crashing', () async {
    final client = MockClient((req) async => http.Response('<rss><channel><item>', 200));
    final service = NewsService(client: client, now: () => now);
    await expectLater(service.fetchRecentStories(), throwsA(isA<NewsUnavailableException>()));
  });

  test('cleanText strips HTML, entities, truncation marker and WordPress footer', () {
    expect(
      NewsService.cleanText('<p>Crews &amp; residents in L.A.&#8217;s hills [&#8230;]</p>'
          '<p>The post Fire appeared first on KTLA.</p>'),
      'Crews & residents in L.A.’s hills',
    );
  });

  test('parseRfc822 handles numeric offsets and zone names', () {
    expect(NewsService.parseRfc822('Sun, 29 Nov 2026 19:14:58 +0000'), DateTime.utc(2026, 11, 29, 19, 14, 58));
    expect(NewsService.parseRfc822('Sun, 29 Nov 2026 11:00:00 -0800'), DateTime.utc(2026, 11, 29, 19));
    expect(NewsService.parseRfc822('Sun, 29 Nov 2026 18:21:46 GMT'), DateTime.utc(2026, 11, 29, 18, 21, 46));
    expect(NewsService.parseRfc822('not a date'), isNull);
  });
}
