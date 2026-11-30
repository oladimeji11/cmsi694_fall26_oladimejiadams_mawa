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
import '../utils/time_format.dart';
import '../widgets/home/account_sheet.dart';
import '../widgets/home/briefing_view.dart';
import '../widgets/home/rows.dart';
import '../widgets/home/section_list.dart';
import '../widgets/home/sky_header.dart';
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
  static const int maxNewsInBriefing = 3;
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
        // The briefing gets the 3 most relevant stories; the News card shows all.
        news: _newsSummarized ? _newsStories.take(maxNewsInBriefing).toList() : const [],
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
            isUnavailable: result.isUnavailable,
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

  Future<void> _logout() async {
    await widget.authService.logout();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => LoginScreen(authService: widget.authService)),
    );
  }

  void _openAiTest() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LlmTestScreen(llmService: _llmService)),
    );
  }

  String get _locationLine =>
      _geocodedAddress ?? '${widget.userProfile.city}, ${widget.userProfile.state}';

  Widget _buildTopBar() {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text('MAWA',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 1.2)),
        const Spacer(),
        AccountAvatar(
          profile: widget.userProfile,
          onTap: () => showAccountSheet(
            context,
            profile: widget.userProfile,
            location: _geocodedAddress ??
                '${widget.userProfile.city}, ${widget.userProfile.state}, ${widget.userProfile.country}',
            onOpenAiTest: _openAiTest,
            onLogout: _logout,
          ),
        ),
      ],
    );
  }

  Widget? _buildLocationNotice() {
    if (!_isPermanentlyDenied) return null;
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.location_off_outlined, size: 20, color: Color(0xFFB54708)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Location Access Blocked', style: theme.textTheme.titleSmall),
              Text('Turn on location for MAWA in system settings to see conditions around you.',
                  style: theme.textTheme.bodySmall),
              TextButton.icon(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () async => _locationService.openAppSettings(),
                icon: const Icon(Icons.settings_outlined, size: 18),
                label: const Text('Open App Settings'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBriefingArea() {
    final theme = Theme.of(context);
    if (_isBriefingLoading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 12),
            Text('Writing your briefing…', style: theme.textTheme.bodyMedium),
          ],
        ),
      );
    }
    if (_briefingError != null) {
      return Text(_briefingError!, style: theme.textTheme.bodyMedium);
    }
    if (_aiBriefing != null) {
      return BriefingView(
        briefing: _aiBriefing!,
        isLoading: _isBriefingLoading,
        onRetry: _generateAiBriefing,
        onOpenStory: _openStory,
      );
    }
    return Text('Your briefing will appear once conditions around you have loaded.',
        style: theme.textTheme.bodyMedium);
  }

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkyHeader(
              topBar: _buildTopBar(),
              greeting: '${greetingFor(DateTime.now())}, ${widget.userProfile.firstName}',
              location: _locationLine,
              weather: _weatherInfo,
              weatherLoading: _isWeatherLoading,
              weatherError: _weatherError,
              notice: _buildLocationNotice(),
              onRefreshBriefing: _isBriefingLoading ? null : _generateAiBriefing,
              briefing: _buildBriefingArea(),
            ),
            SectionList(
              title: 'Alerts',
              count: _activeAlerts.length,
              isLoading: _isAlertsLoading,
              error: _alertsError,
              emptyText: 'No active alerts for your area',
              rows: [for (final a in _activeAlerts) AlertRow(a)],
            ),
            SectionList(
              title: 'Earthquakes',
              subtitle: 'Last 7 days within 50 km',
              count: _earthquakes.length,
              isLoading: _isEarthquakesLoading,
              error: _earthquakesError,
              emptyText: 'No recent earthquakes near you',
              rows: [for (final q in _closestQuakes) QuakeRow(q)],
              footer: _earthquakes.length > maxEarthquakesShown
                  ? Text(
                      'Showing the $maxEarthquakesShown closest of ${_earthquakes.length} earthquakes in the last 7 days.',
                      style: small)
                  : null,
            ),
            SectionList(
              title: 'Local news',
              subtitle: 'Last 24 hours, naming places near you. News reports, not official data.',
              count: _newsStories.length,
              isLoading: _isNewsLoading,
              error: _newsError,
              emptyText: 'No local news stories mention places near you right now.',
              rows: [for (final n in _newsStories) NewsRow(n, onOpen: _openStory)],
              footer: _newsFailedOutlets.isNotEmpty && _newsError == null
                  ? Text("Couldn't reach ${_newsFailedOutlets.join(' or ')} this time.",
                      style: small?.copyWith(color: const Color(0xFFB54708)))
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
