import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/ai_briefing.dart';
import '../models/earthquake.dart';
import '../models/news_story.dart';
import '../models/source_fact.dart';
import '../models/user_profile.dart';
import '../models/weather_alert.dart';
import '../models/weather_info.dart';
import '../services/auth_service.dart';
import '../services/grounded_briefing_service.dart';
import '../services/earthquake_service.dart';
import '../services/llm_service.dart';
import '../services/news_ring_matcher.dart';
import '../services/news_service.dart';
import '../services/news_summarizer.dart';
import '../services/location_service.dart';
import '../services/weather_service.dart';
import 'llm_test_screen.dart';
import 'login_screen.dart';

/// The Home landing screen dashboard displaying user greeting, AI daily safety briefing card,
/// current weather metrics, active weather alerts, recent earthquakes, local news by ring, and account profile details.
class HomeScreen extends StatefulWidget {
  final UserProfile userProfile;
  final AuthService authService;
  final LocationService? locationService;
  final WeatherService? weatherService;
  final EarthquakeService? earthquakeService;
  final NewsService? newsService;
  final LlmService? llmService;

  const HomeScreen({
    super.key,
    required this.userProfile,
    required this.authService,
    this.locationService,
    this.weatherService,
    this.earthquakeService,
    this.newsService,
    this.llmService,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final LocationService _locationService;
  late final WeatherService _weatherService;
  late final EarthquakeService _earthquakeService;
  late final LlmService _llmService;
  late final GroundedBriefingService _briefingService;
  late final NewsService _newsService;
  late final NewsSummarizer _newsSummarizer;
  final NewsRingMatcher _newsMatcher = NewsRingMatcher();

  bool _isPermanentlyDenied = false;
  String? _geocodedAddress;

  WeatherInfo? _weatherInfo;
  bool _isWeatherLoading = false;
  String? _weatherError;

  List<WeatherAlert> _activeAlerts = [];
  bool _isAlertsLoading = false;
  String? _alertsError;

  List<Earthquake> _earthquakes = [];

  /// The card and the briefing use only the closest quakes
  /// (the service already sorts closest first).
  static const int maxEarthquakesShown = 5;
  List<Earthquake> get _closestQuakes => _earthquakes.take(maxEarthquakesShown).toList();
  bool _isEarthquakesLoading = false;
  String? _earthquakesError;

  /// Matched stories (ring set). Summaries are added once, before the first briefing.
  List<NewsStory> _newsStories = [];
  bool _newsSummarized = false;
  bool _isNewsLoading = false;
  String? _newsError;
  List<String> _newsFailedOutlets = [];

  AiBriefing? _aiBriefing;
  bool _isBriefingLoading = false;
  String? _briefingError;

  @override
  void initState() {
    super.initState();
    _locationService = widget.locationService ?? LocationService();
    _weatherService = widget.weatherService ?? WeatherService();
    _earthquakeService = widget.earthquakeService ?? EarthquakeService();
    _newsService = widget.newsService ?? NewsService();
    _llmService = widget.llmService ?? LlmService();
    _briefingService = GroundedBriefingService(_llmService);
    _newsSummarizer = NewsSummarizer(_llmService);

    // Register lifecycle observer to listen for app resume events
    WidgetsBinding.instance.addObserver(this);

    // Trigger location permission check and environmental data fetches
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndRequestLocationPermission();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-check location permission when returning from System Settings to the app foreground
    if (state == AppLifecycleState.resumed) {
      _checkAndRequestLocationPermission();
    }
  }

  Future<void> _generateAiBriefing() async {
    setState(() {
      _isBriefingLoading = true;
      _briefingError = null;
    });

    try {
      // One sentence per matched news story, checked against that story.
      // Stories whose summary names a place not in the story are dropped.
      if (!_newsSummarized && _newsStories.isNotEmpty) {
        final summaries = await _newsSummarizer.summarize(_newsStories);
        for (final o in summaries.outcomes.where((o) => !o.kept)) {
          debugPrint('MAWA News summary dropped (${o.story.title}): ${o.reason}');
        }
        if (mounted) {
          setState(() {
            _newsStories = summaries.stories;
            _newsSummarized = true;
          });
        }
      }

      final facts = SourceFactSet.from(
        weather: _weatherInfo,
        alerts: _activeAlerts,
        earthquakes: _closestQuakes,
        news: _newsSummarized ? _newsStories : const [],
      );

      // Generate, check against the source data, retry once, or fall back to
      // the plain item list.
      final result = await _briefingService.generate(facts);
      for (final issue in result.allIssues) {
        debugPrint('MAWA Briefing grounding check: $issue');
      }

      if (mounted) {
        setState(() {
          _aiBriefing = AiBriefing(
            sentences: result.sentences,
            facts: result.facts,
            isFallback: result.isFallback,
            fallbackReason: result.fallbackReason,
            activeModel: result.activeModel,
            timestamp: DateTime.now(),
            locationDisplay: _geocodedAddress ??
                '${widget.userProfile.city}, ${widget.userProfile.state}',
          );
          _isBriefingLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _briefingError =
              'AI Briefing unavailable. Raw environmental data displayed below.';
          _isBriefingLoading = false;
        });
      }
    }
  }

  Future<void> _fetchWeather(double latitude, double longitude) async {
    setState(() {
      _isWeatherLoading = true;
      _weatherError = null;
    });

    try {
      final info = await _weatherService.fetchCurrentWeather(latitude, longitude);
      if (mounted) {
        setState(() {
          _weatherInfo = info;
          _isWeatherLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _weatherError = 'Unable to fetch weather';
          _isWeatherLoading = false;
        });
      }
    }
  }

  Future<void> _fetchAlerts(double latitude, double longitude) async {
    setState(() {
      _isAlertsLoading = true;
      _alertsError = null;
    });

    try {
      final alerts = await _weatherService.fetchActiveAlerts(latitude, longitude);
      if (mounted) {
        setState(() {
          _activeAlerts = alerts;
          _isAlertsLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _alertsError = 'Unable to fetch active alerts';
          _isAlertsLoading = false;
        });
      }
    }
  }

  Future<void> _fetchEarthquakes(double latitude, double longitude) async {
    setState(() {
      _isEarthquakesLoading = true;
      _earthquakesError = null;
    });

    try {
      final quakes = await _earthquakeService.fetchRecentEarthquakes(latitude, longitude);
      if (mounted) {
        setState(() {
          _earthquakes = quakes;
          _isEarthquakesLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _earthquakesError = 'Unable to fetch earthquake data';
          _isEarthquakesLoading = false;
        });
      }
    }
  }

  Future<void> _fetchNews(double latitude, double longitude) async {
    setState(() {
      _isNewsLoading = true;
      _newsError = null;
    });

    try {
      final result = await _newsService.fetchRecentStories();
      final matched = _newsMatcher.match(result.stories, latitude, longitude);
      if (mounted) {
        setState(() {
          _newsStories = matched;
          _newsSummarized = false;
          _newsFailedOutlets = result.failedOutlets;
          _isNewsLoading = false;
        });
      }
    } on NewsUnavailableException catch (e) {
      if (mounted) {
        setState(() {
          _newsStories = [];
          _newsError = e.message;
          _isNewsLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _newsStories = [];
          _newsError = 'Local news is unavailable right now. '
              'Official weather and earthquake data are still shown.';
          _isNewsLoading = false;
        });
      }
    }
  }

  Future<void> _openStory(String link) async {
    final uri = Uri.tryParse(link);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('MAWA could not open news link: $e');
    }
  }

  Future<void> _fetchAndReverseGeocodeLocation(Position position) async {
    debugPrint(
      'MAWA GPS Location: Latitude ${position.latitude}, Longitude ${position.longitude}',
    );

    // Trigger NWS Weather API, Active Alerts, and USGS Earthquake fetches
    await Future.wait([
      _fetchWeather(position.latitude, position.longitude),
      _fetchAlerts(position.latitude, position.longitude),
      _fetchEarthquakes(position.latitude, position.longitude),
      _fetchNews(position.latitude, position.longitude),
    ]);

    try {
      final placemark = await _locationService.getPlacemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (mounted && placemark != null) {
        final subThoroughfare = placemark.subThoroughfare ?? '';
        final thoroughfare = placemark.thoroughfare ?? placemark.street ?? '';
        final name = (placemark.name != null &&
                placemark.name != placemark.locality &&
                placemark.name != placemark.subAdministrativeArea &&
                placemark.name != placemark.country)
            ? placemark.name!
            : '';

        String street = (subThoroughfare.isNotEmpty &&
                !thoroughfare.contains(subThoroughfare))
            ? '$subThoroughfare $thoroughfare'
            : thoroughfare;

        if (street.isEmpty && name.isNotEmpty) {
          street = name;
        }

        final subLocality = (placemark.subLocality != null &&
                placemark.subLocality != placemark.locality)
            ? placemark.subLocality!
            : '';
        final city = placemark.locality ??
            placemark.subAdministrativeArea ??
            widget.userProfile.city;
        final state = placemark.administrativeArea ?? widget.userProfile.state;
        final postalCode = placemark.postalCode ?? '';

        final formattedParts = [
          if (street.isNotEmpty) street,
          if (subLocality.isNotEmpty) subLocality,
          if (city.isNotEmpty) city,
          if (state.isNotEmpty) state,
          if (postalCode.isNotEmpty) postalCode,
        ];

        if (formattedParts.isNotEmpty) {
          final exactAddress = formattedParts.join(', ');
          debugPrint('MAWA Exact Address Obtained: $exactAddress');
          setState(() {
            _geocodedAddress = exactAddress;
          });
        }
      }
    } catch (e) {
      debugPrint('MAWA Reverse Geocoding Exception: $e');
    }

    // Generate AI Safety Briefing automatically once environmental data is loaded
    _generateAiBriefing();
  }

  Future<void> _checkAndRequestLocationPermission() async {
    try {
      final isGpsEnabled = await _locationService.isLocationServiceEnabled();
      if (!isGpsEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Location services are disabled. Please enable GPS in device settings.',
              ),
              backgroundColor: Colors.orange,
              duration: Duration(seconds: 4),
            ),
          );
        }
        return;
      }

      final currentStatus = await _locationService.checkPermission();

      if (_locationService.isGranted(currentStatus)) {
        if (mounted && _isPermanentlyDenied) {
          setState(() {
            _isPermanentlyDenied = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Location permission granted.'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 3),
            ),
          );
        } else {
          setState(() {
            _isPermanentlyDenied = false;
          });
        }

        final position = await _locationService.getCurrentPosition();
        if (position != null) {
          await _fetchAndReverseGeocodeLocation(position);
        }
        return;
      }

      if (_locationService.isPermanentlyDenied(currentStatus)) {
        if (mounted) {
          setState(() {
            _isPermanentlyDenied = true;
          });
        }
        return;
      }

      final requestedStatus = await _locationService.requestPermission();

      if (!mounted) return;

      if (_locationService.isGranted(requestedStatus)) {
        setState(() {
          _isPermanentlyDenied = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Location permission granted.'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 3),
          ),
        );

        final position = await _locationService.getCurrentPosition();
        if (position != null) {
          await _fetchAndReverseGeocodeLocation(position);
        }
      } else if (_locationService.isPermanentlyDenied(requestedStatus)) {
        setState(() {
          _isPermanentlyDenied = true;
        });
      } else if (_locationService.isDenied(requestedStatus)) {
        setState(() {
          _isPermanentlyDenied = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Location permission is needed to show local hazard briefings for your area.',
            ),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 4),
          ),
        );
      }
    } catch (_) {
      // Gracefully handle permission errors
    }
  }

  Widget _buildBadge(String text, {Color? backgroundColor, Color? textColor}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      decoration: BoxDecoration(
        color: backgroundColor ?? const Color(0xFFE6F0FB),
        borderRadius: BorderRadius.circular(6.0),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11.0,
          fontWeight: FontWeight.w600,
          color: textColor ?? Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }

  /// AI text that passed the grounding check, with source chips after each sentence.
  Widget _buildVerifiedBriefing(AiBriefing briefing) {
    final bodyStyle =
        Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.45);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final s in briefing.sentences)
          Padding(
            padding: EdgeInsets.only(top: s.isHeader ? 10.0 : 2.0, bottom: 2.0),
            child: s.isHeader
                ? Text(s.text, style: bodyStyle?.copyWith(fontWeight: FontWeight.bold))
                : Text.rich(
                    TextSpan(
                      style: bodyStyle,
                      children: [
                        TextSpan(text: s.text),
                        for (final source in s.sources.where((l) =>
                            !l.endsWith(SourceFact.newsDisclaimer))) ...[
                          const TextSpan(text: ' '),
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: _buildSourceChip(source),
                          ),
                        ],
                        // News items: outlet, time and link, labeled not official.
                        for (final fact in s.factIds
                            .map(briefing.facts.byId)
                            .whereType<SourceFact>()
                            .where((f) => f.kind == FactKind.news)) ...[
                          const TextSpan(text: ' '),
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: InkWell(
                              onTap: fact.link == null ? null : () => _openStory(fact.link!),
                              child: _buildBadge(
                                '${fact.outletName} · ${fact.publishedAt != null ? _formatNewsTime(fact.publishedAt!) : ''} · ${SourceFact.newsDisclaimer} ↗',
                                backgroundColor: const Color(0xFFFFF3E0),
                                textColor: const Color(0xFFE65100),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        const SizedBox(height: 8),
        Text(
          'Sources: ${briefing.facts.sourceLabels.join(' · ')}',
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: Colors.grey.shade700),
        ),
      ],
    );
  }

  /// Plain item list shown when the AI text could not be verified.
  Widget _buildBriefingFallbackList(AiBriefing briefing) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          briefing.fallbackReason ??
              "We couldn't verify the AI summary, so here is the data itself.",
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: Colors.grey.shade700),
        ),
        const SizedBox(height: 8),
        if (briefing.facts.isEmpty)
          const Text('No hazards or weather data reported.')
        else
          for (final fact in briefing.facts.facts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(
                    child: fact.kind == FactKind.news
                        ? _buildNewsText(fact.displayText, fact.outletName ?? 'News',
                            fact.publishedAt, fact.link)
                        : Text(fact.displayText),
                  ),
                  const SizedBox(width: 8),
                  if (fact.kind != FactKind.news) _buildSourceChip(fact.sourceLabel),
                ],
              ),
            ),
      ],
    );
  }

  /// A news item: text, outlet · time, link, and the "not official" label.
  Widget _buildNewsText(String text, String outlet, DateTime? published, String? link) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _buildBadge(
              SourceFact.newsDisclaimer,
              backgroundColor: const Color(0xFFFFF3E0),
              textColor: const Color(0xFFE65100),
            ),
            Text(
              published != null
                  ? '$outlet · ${_formatNewsTime(published)}'
                  : outlet,
              style: small?.copyWith(color: Colors.grey.shade700),
            ),
            if (link != null && link.isNotEmpty)
              InkWell(
                onTap: () => _openStory(link),
                child: Text(
                  'Read story',
                  style: small?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  String _formatNewsTime(DateTime published) {
    final local = published.toLocal();
    final today = DateTime.now();
    final sameDay = local.year == today.year && local.month == today.month && local.day == today.day;
    final time = SourceFactSet.formatTime(local);
    return sameDay ? 'Today $time' : '${SourceFactSet.weekdayName(local)} $time';
  }

  Widget _buildSourceChip(String source) {
    return _buildBadge(
      source,
      backgroundColor: const Color(0xFFE6F0FB),
      textColor: Theme.of(context).colorScheme.primary,
    );
  }

  Widget _buildRingBadge(String ringTag) {
    Color bg;
    Color text;
    if (ringTag == 'Here') {
      bg = const Color(0xFFFFEBEE);
      text = const Color(0xFFD32F2F);
    } else if (ringTag == 'Nearby') {
      bg = const Color(0xFFFFF3E0);
      text = const Color(0xFFE65100);
    } else {
      bg = const Color(0xFFE6F0FB);
      text = Theme.of(context).colorScheme.primary;
    }
    return _buildBadge(ringTag, backgroundColor: bg, textColor: text);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('MAWA'),
        actions: [
          IconButton(
            icon: const Icon(Icons.smart_toy_outlined),
            tooltip: 'AI Model Connection Test',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => LlmTestScreen(llmService: _llmService),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Log Out',
            onPressed: () async {
              await widget.authService.logout();
              if (context.mounted) {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => LoginScreen(authService: widget.authService),
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Greeting Header
            Text(
              'Hello, ${widget.userProfile.firstName}!',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Dashboard',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),

            // Location Access Blocked Banner
            if (_isPermanentlyDenied) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.location_off_outlined,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Location Access Blocked',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Location access is blocked. Please enable location permissions in system settings.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () async {
                          await _locationService.openAppSettings();
                        },
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.settings_outlined, size: 18),
                            SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Open App Settings',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],

            // 🤖 PROMINENT TOP CARD: AI Daily Safety Briefing
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16.0),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                  width: 1.5,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Icon(
                                Icons.smart_toy_outlined,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'AI Daily Safety Briefing',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.refresh, size: 20),
                          tooltip: 'Refresh Briefing',
                          onPressed:
                              _isBriefingLoading ? null : _generateAiBriefing,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 15,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            _geocodedAddress ??
                                '${widget.userProfile.city}, ${widget.userProfile.state}',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    if (_isBriefingLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24.0),
                        child: Center(
                          child: Column(
                            children: [
                              CircularProgressIndicator(),
                              SizedBox(height: 12),
                              Text('Generating AI Safety Briefing...'),
                            ],
                          ),
                        ),
                      )
                    else if (_briefingError != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12.0),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(8.0),
                          border: Border.all(color: Colors.orange.shade200),
                        ),
                        child: Text(
                          _briefingError!,
                          style: TextStyle(color: Colors.orange.shade900),
                        ),
                      )
                    else if (_aiBriefing != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14.0),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F9FF),
                          borderRadius: BorderRadius.circular(10.0),
                          border: Border.all(color: const Color(0xFFCFE3F7)),
                        ),
                        child: _aiBriefing!.isFallback
                            ? _buildBriefingFallbackList(_aiBriefing!)
                            : _buildVerifiedBriefing(_aiBriefing!),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: _aiBriefing!.isFallback
                                ? _buildBadge(
                                    'Source data only',
                                    backgroundColor: const Color(0xFFFFF3E0),
                                    textColor: const Color(0xFFE65100),
                                  )
                                : _buildBadge(
                                    'Verified against source data · ${_aiBriefing!.activeModel}',
                                    backgroundColor: const Color(0xFFE8F5E9),
                                    textColor: const Color(0xFF2E7D32),
                                  ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Updated ${_aiBriefing!.timestamp.hour}:${_aiBriefing!.timestamp.minute.toString().padLeft(2, '0')}',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ] else
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _generateAiBriefing,
                          icon: const Icon(Icons.auto_awesome, size: 18),
                          label: const Text('Generate Safety Briefing'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Current Weather Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.thermostat_outlined,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Current Weather',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ],
                        ),
                        if (_isWeatherLoading)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const Divider(height: 20),
                    if (_isWeatherLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24.0),
                        child: Center(
                          child: CircularProgressIndicator(),
                        ),
                      )
                    else if (_weatherError != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12.0),
                        child: Text(
                          _weatherError!,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: Colors.orange.shade800,
                              ),
                        ),
                      )
                    else if (_weatherInfo != null) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '${_weatherInfo!.temperature}°${_weatherInfo!.temperatureUnit}',
                            style: Theme.of(context)
                                .textTheme
                                .headlineLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _weatherInfo!.shortForecast,
                              style: Theme.of(context).textTheme.titleMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.air_outlined,
                                  size: 16, color: Colors.grey),
                              const SizedBox(width: 4),
                              Text(
                                '${_weatherInfo!.windSpeed} ${_weatherInfo!.windDirection}'
                                    .trim(),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                          if (_weatherInfo!.humidity != null)
                            Row(
                              children: [
                                const Icon(Icons.water_drop_outlined,
                                    size: 16, color: Colors.grey),
                                const SizedBox(width: 4),
                                Text(
                                  '${_weatherInfo!.humidity}%',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          if (_weatherInfo!.precipitationChance != null)
                            Row(
                              children: [
                                const Icon(Icons.umbrella_outlined,
                                    size: 16, color: Colors.grey),
                                const SizedBox(width: 4),
                                Text(
                                  '${_weatherInfo!.precipitationChance}%',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Active Weather Alerts Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: Colors.orange.shade800,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Active Weather Alerts',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ],
                        ),
                        if (_isAlertsLoading)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const Divider(height: 20),
                    if (_isAlertsLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24.0),
                        child: Center(
                          child: CircularProgressIndicator(),
                        ),
                      )
                    else if (_alertsError != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12.0),
                        child: Text(
                          _alertsError!,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: Colors.orange.shade800,
                              ),
                        ),
                      )
                    else if (_activeAlerts.isEmpty)
                      Row(
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            color: Colors.green.shade700,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'No active alerts for your area',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _activeAlerts.length,
                        separatorBuilder: (_, __) => const Divider(height: 24),
                        itemBuilder: (context, index) {
                          final alert = _activeAlerts[index];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8.0,
                                runSpacing: 4.0,
                                children: [
                                  _buildBadge(
                                    'City-wide',
                                    backgroundColor: const Color(0xFFE6F0FB),
                                    textColor:
                                        Theme.of(context).colorScheme.primary,
                                  ),
                                  _buildBadge(
                                    'for your information',
                                    backgroundColor: const Color(0xFFF4F9FF),
                                    textColor: const Color(0xFF5B7A99),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      alert.event,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                  ),
                                  _buildBadge(
                                    alert.severity,
                                    backgroundColor: Colors.orange.shade100,
                                    textColor: Colors.orange.shade900,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Area: ${alert.areaDesc}',
                                style: Theme.of(context).textTheme.bodySmall,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (alert.expires != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Expires: ${alert.expires!.toLocal()}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: Colors.grey.shade600,
                                      ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Recent Earthquakes Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.radar_outlined,
                              color: Colors.deepOrange.shade800,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Recent Earthquakes',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ],
                        ),
                        if (_isEarthquakesLoading)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const Divider(height: 20),
                    if (_isEarthquakesLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24.0),
                        child: Center(
                          child: CircularProgressIndicator(),
                        ),
                      )
                    else if (_earthquakesError != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12.0),
                        child: Text(
                          _earthquakesError!,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: Colors.orange.shade800,
                              ),
                        ),
                      )
                    else if (_earthquakes.isEmpty)
                      Row(
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            color: Colors.green.shade700,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'No recent earthquakes near you',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      )
                    else ...[
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _closestQuakes.length,
                        separatorBuilder: (_, __) => const Divider(height: 20),
                        itemBuilder: (context, index) {
                          final quake = _closestQuakes[index];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      _buildRingBadge(quake.ringTag),
                                      const SizedBox(width: 8),
                                      Text(
                                        'M ${quake.magnitude.toStringAsFixed(1)}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '${quake.distanceKm.toStringAsFixed(1)} km away',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                        ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                quake.place,
                                style: Theme.of(context).textTheme.bodySmall,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${quake.time.month}/${quake.time.day}/${quake.time.year} ${quake.time.hour}:${quake.time.minute.toString().padLeft(2, '0')}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: Colors.grey.shade600,
                                    ),
                              ),
                            ],
                          );
                        },
                      ),
                      if (_earthquakes.length > maxEarthquakesShown)
                        Padding(
                          padding: const EdgeInsets.only(top: 12.0),
                          child: Text(
                            'Showing the $maxEarthquakesShown closest of ${_earthquakes.length} earthquakes in the last 7 days.',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: Colors.grey.shade700),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Local News by Ring Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.newspaper_outlined, color: Colors.indigo.shade700),
                        const SizedBox(width: 8),
                        Text(
                          'Local News Near You',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'News reports from the last 24 hours that name a place near you. '
                      'Not official data.',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: Colors.grey.shade700),
                    ),
                    const SizedBox(height: 12),
                    if (_isNewsLoading)
                      const Center(child: CircularProgressIndicator())
                    else if (_newsError != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12.0),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(8.0),
                          border: Border.all(color: Colors.orange.shade200),
                        ),
                        child: Text(
                          _newsError!,
                          style: TextStyle(color: Colors.orange.shade900),
                        ),
                      )
                    else if (_newsStories.isEmpty)
                      const Text('No local news stories mention places near you right now.')
                    else
                      for (final story in _newsStories)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  _buildRingBadge(story.ringTag ?? 'City-wide'),
                                  if (story.matchedPlace != null)
                                    _buildBadge(story.matchedPlace!),
                                ],
                              ),
                              const SizedBox(height: 6),
                              _buildNewsText(
                                story.summary ?? story.title,
                                story.outlet,
                                story.published,
                                story.link,
                              ),
                            ],
                          ),
                        ),
                    if (_newsFailedOutlets.isNotEmpty && _newsError == null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8.0),
                        child: Text(
                          "Couldn't reach ${_newsFailedOutlets.join(' or ')} this time.",
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: Colors.orange.shade900),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Profile Info Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.person_outline,
                            color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 8),
                        Text(
                          'Account Profile',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                    const Divider(height: 20),
                    Row(
                      children: [
                        const Icon(Icons.badge_outlined,
                            size: 18, color: Colors.grey),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${widget.userProfile.firstName} ${widget.userProfile.lastName}',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.email_outlined,
                            size: 18, color: Colors.grey),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            widget.userProfile.email,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.location_on_outlined,
                            size: 18, color: Colors.grey),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _geocodedAddress ??
                                '${widget.userProfile.city}, ${widget.userProfile.state}, ${widget.userProfile.country}',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
