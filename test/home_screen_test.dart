import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mawa_app/models/earthquake.dart';
import 'package:mawa_app/models/news_story.dart';
import 'package:mawa_app/models/user_profile.dart';
import 'package:mawa_app/models/weather_alert.dart';
import 'package:mawa_app/models/weather_info.dart';
import 'package:mawa_app/screens/home_screen.dart';
import 'package:mawa_app/services/auth_service.dart';
import 'package:mawa_app/services/earthquake_service.dart';
import 'package:mawa_app/services/llm_service.dart';
import 'package:mawa_app/services/location_service.dart';
import 'package:mawa_app/services/news_service.dart';
import 'package:mawa_app/services/weather_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeLocationService extends LocationService {
  LocationPermission currentStatus;
  LocationPermission requestStatus;
  bool gpsEnabled;
  bool openSettingsCalled = false;
  bool getCurrentPositionCalled = false;
  Placemark? mockPlacemark;

  FakeLocationService({
    this.currentStatus = LocationPermission.denied,
    this.requestStatus = LocationPermission.whileInUse,
    this.gpsEnabled = true,
    this.mockPlacemark,
  });

  @override
  Future<bool> isLocationServiceEnabled() async => gpsEnabled;

  @override
  Future<LocationPermission> checkPermission() async => currentStatus;

  @override
  Future<LocationPermission> requestPermission() async => requestStatus;

  @override
  Future<Position?> getCurrentPosition() async {
    getCurrentPositionCalled = true;
    if (!gpsEnabled || !isGranted(currentStatus)) {
      return null;
    }
    return Position(
      longitude: -118.2437,
      latitude: 34.0522,
      timestamp: DateTime.now(),
      accuracy: 10.0,
      altitude: 0.0,
      altitudeAccuracy: 0.0,
      heading: 0.0,
      headingAccuracy: 0.0,
      speed: 0.0,
      speedAccuracy: 0.0,
    );
  }

  @override
  Future<Placemark?> getPlacemarkFromCoordinates(
      double latitude, double longitude) async {
    return mockPlacemark;
  }

  @override
  Future<bool> openAppSettings() async {
    openSettingsCalled = true;
    return true;
  }
}

class FakeWeatherService extends WeatherService {
  final WeatherInfo? mockWeatherInfo;
  final List<WeatherAlert>? mockAlerts;
  final bool shouldFail;

  FakeWeatherService({
    this.mockWeatherInfo,
    this.mockAlerts,
    this.shouldFail = false,
  });

  @override
  Future<WeatherInfo> fetchCurrentWeather(double latitude, double longitude) async {
    if (shouldFail) {
      throw Exception('Unable to fetch weather');
    }
    return mockWeatherInfo ??
        const WeatherInfo(
          temperature: 72,
          temperatureUnit: 'F',
          shortForecast: 'Sunny',
          windSpeed: '7 mph',
          windDirection: 'SW',
          humidity: 45,
          precipitationChance: 20,
        );
  }

  @override
  Future<List<WeatherAlert>> fetchActiveAlerts(
      double latitude, double longitude) async {
    if (shouldFail) {
      throw Exception('Unable to fetch active alerts');
    }
    return mockAlerts ?? [];
  }
}

class FakeEarthquakeService extends EarthquakeService {
  final List<Earthquake>? mockEarthquakes;
  final bool shouldFail;

  FakeEarthquakeService({
    this.mockEarthquakes,
    this.shouldFail = false,
  });

  @override
  Future<List<Earthquake>> fetchRecentEarthquakes(
      double latitude, double longitude) async {
    if (shouldFail) {
      throw Exception('Unable to fetch earthquake data');
    }
    return mockEarthquakes ?? [];
  }
}

class FakeLlmService extends LlmService {
  final LlmResult? mockResult;
  final LlmResult? newsSummaryResult;
  final bool shouldFail;
  final List<String> prompts = [];

  FakeLlmService({
    this.mockResult,
    this.newsSummaryResult,
    this.shouldFail = false,
  });

  int calls = 0;

  @override
  bool get hasApiKey => true;

  @override
  Future<LlmResult> sendTestPrompt({
    String prompt = LlmService.defaultTestPrompt,
    String? targetModel,
  }) async {
    calls++;
    prompts.add(prompt);
    if (newsSummaryResult != null && prompt.contains('Summarize each local news story')) {
      return newsSummaryResult!;
    }
    if (shouldFail) {
      return const LlmResult(
        text: 'AI Briefing unavailable. Raw environmental data displayed below.',
        activeModel: LlmService.modelName,
        isSuccess: false,
      );
    }
    return mockResult ??
        const LlmResult(
          text:
              'Good afternoon, Jane. At Your Location: No active hazards directly at your address. Across Your City: Clear weather.',
          activeModel: 'openrouter/free',
          isSuccess: true,
        );
  }
}

class FakeNewsService extends NewsService {
  final List<NewsStory> stories;
  final List<String> failedOutlets;
  final bool unreachable;

  FakeNewsService({this.stories = const [], this.failedOutlets = const [], this.unreachable = false});

  @override
  Future<NewsFetchResult> fetchRecentStories() async {
    if (unreachable) throw const NewsUnavailableException(['KTLA', 'LA Times']);
    return NewsFetchResult(stories: stories, failedOutlets: failedOutlets);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AuthService authService;
  const testProfile = UserProfile(
    firstName: 'Jane',
    lastName: 'Doe',
    email: 'jane.doe@example.com',
    password: 'password123',
    country: 'US',
    state: 'California',
    city: 'Los Angeles',
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    authService = AuthService(prefs);
    await authService.signUp(testProfile);
  });

  Widget buildTestableWidget(Widget child) {
    return MaterialApp(
      home: child,
    );
  }

  testWidgets('HomeScreen shows a greeting, and profile details in the account sheet',
      (WidgetTester tester) async {
    final fakeLocationService = FakeLocationService(
      currentStatus: LocationPermission.whileInUse,
    );
    final fakeWeatherService = FakeWeatherService();
    final fakeEarthquakeService = FakeEarthquakeService();
    final fakeLlmService = FakeLlmService();

    await tester.pumpWidget(
      buildTestableWidget(
        HomeScreen(
          userProfile: testProfile,
          authService: authService,
          locationService: fakeLocationService,
          weatherService: fakeWeatherService,
          earthquakeService: fakeEarthquakeService,
          llmService: fakeLlmService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Greeting in the sky header
    expect(find.textContaining(', Jane'), findsOneWidget);

    // Profile details live in the account sheet, opened from the avatar
    expect(find.text('Jane Doe'), findsNothing);
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Jane Doe'), findsOneWidget);
    expect(find.text('jane.doe@example.com'), findsOneWidget);
    expect(find.text('Los Angeles, California, US'), findsOneWidget);
    expect(fakeLocationService.getCurrentPositionCalled, true);
  });

  testWidgets('HomeScreen renders the verified briefing as one paragraph with a sources row',
      (WidgetTester tester) async {
    final fakeEarthquakeService = FakeEarthquakeService(mockEarthquakes: [
      Earthquake(
        magnitude: 2.8,
        place: '3 km NNW of Beverly Hills, CA',
        time: DateTime(2026, 11, 29, 15, 15),
        latitude: 34.07,
        longitude: -118.40,
        depth: 5.0,
        distanceKm: 5.2,
        ringTag: 'Nearby',
      ),
    ]);
    final fakeLlmService = FakeLlmService(
      mockResult: const LlmResult(
        text: 'A small magnitude 2.8 earthquake was recorded about 5 km from you. [Q1]\n'
            'Otherwise it is a calm 72°F and Sunny . [W1]',
        activeModel: 'google/gemma-4-26b-a4b-it',
        isSuccess: true,
      ),
    );

    await tester.pumpWidget(
      buildTestableWidget(
        HomeScreen(
          userProfile: testProfile,
          authService: authService,
          locationService: FakeLocationService(currentStatus: LocationPermission.whileInUse),
          weatherService: FakeWeatherService(),
          earthquakeService: fakeEarthquakeService,
          llmService: fakeLlmService,
          newsService: FakeNewsService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your safety briefing'), findsOneWidget);
    // One paragraph: both sentences in a single Text, no tags, no "$1".
    expect(
        find.text('A small magnitude 2.8 earthquake was recorded about 5 km from you. '
            'Otherwise it is a calm 72°F and Sunny.'),
        findsOneWidget);
    expect(find.textContaining(r'$1'), findsNothing);
    expect(find.textContaining('[Q1]'), findsNothing);
    // One sources row, a collapsed "Based on" list, and no model ID in the badge.
    expect(find.text('USGS'), findsOneWidget);
    expect(find.text('NWS'), findsOneWidget);
    expect(find.text('Based on 2 items'), findsOneWidget);
    expect(find.text('✓ Verified against source data'), findsOneWidget);
    expect(find.textContaining('gemma'), findsNothing);
    expect(find.textContaining('Updated '), findsOneWidget);

    // Expanding the list shows each item with its source, and the model.
    await tester.tap(find.text('Based on 2 items'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Magnitude 2.8 earthquake, 5.2 km away'), findsOneWidget);
    expect(find.text('USGS'), findsNWidgets(2));
    expect(find.textContaining('Written by google/gemma-4-26b-a4b-it'), findsOneWidget);
  });

  testWidgets('HomeScreen shows the plain item list when the AI text fails the check twice',
      (WidgetTester tester) async {
    final fakeLocationService = FakeLocationService(
      currentStatus: LocationPermission.whileInUse,
    );
    final fakeWeatherService = FakeWeatherService();
    final fakeEarthquakeService = FakeEarthquakeService();
    // Wrong temperature (data says 72°F), so every attempt fails the check.
    final fakeLlmService = FakeLlmService(
      mockResult: const LlmResult(
        text: 'It is 95°F and Sunny. [W1]',
        activeModel: 'openrouter/free',
        isSuccess: true,
      ),
    );

    await tester.pumpWidget(
      buildTestableWidget(
        HomeScreen(
          userProfile: testProfile,
          authService: authService,
          locationService: fakeLocationService,
          weatherService: fakeWeatherService,
          earthquakeService: fakeEarthquakeService,
          llmService: fakeLlmService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(fakeLlmService.calls, 2);
    expect(find.textContaining('95°F', findRichText: true), findsNothing);
    expect(find.textContaining("couldn't verify the AI summary"), findsOneWidget);
    expect(find.textContaining('Current weather: 72°F (feels mild), Sunny'), findsOneWidget);
    expect(find.text('NWS'), findsOneWidget);
    expect(find.text('Source data only'), findsOneWidget);
  });

  testWidgets('Sky header shows temperature, condition, how it feels, wind, humidity and rain chance',
      (WidgetTester tester) async {
    final fakeLocationService = FakeLocationService(
      currentStatus: LocationPermission.whileInUse,
    );
    final fakeWeatherService = FakeWeatherService(
      mockWeatherInfo: const WeatherInfo(
        temperature: 75,
        temperatureUnit: 'F',
        shortForecast: 'Partly Cloudy',
        windSpeed: '8 mph',
        windDirection: 'NW',
        humidity: 50,
        precipitationChance: 10,
      ),
    );
    final fakeEarthquakeService = FakeEarthquakeService();
    final fakeLlmService = FakeLlmService();

    await tester.pumpWidget(
      buildTestableWidget(
        HomeScreen(
          userProfile: testProfile,
          authService: authService,
          locationService: fakeLocationService,
          weatherService: fakeWeatherService,
          earthquakeService: fakeEarthquakeService,
          llmService: fakeLlmService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('75°'), findsOneWidget);
    expect(find.text('Warm, no rain right now'), findsOneWidget);
    expect(find.text('Partly Cloudy'), findsOneWidget);
    expect(find.text('8 mph NW'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget);
  });

  testWidgets('HomeScreen renders Active Weather Alerts Card with No active alerts message when empty',
      (WidgetTester tester) async {
    final fakeLocationService = FakeLocationService(
      currentStatus: LocationPermission.whileInUse,
    );
    final fakeWeatherService = FakeWeatherService(mockAlerts: []);
    final fakeEarthquakeService = FakeEarthquakeService();
    final fakeLlmService = FakeLlmService();

    await tester.pumpWidget(
      buildTestableWidget(
        HomeScreen(
          userProfile: testProfile,
          authService: authService,
          locationService: fakeLocationService,
          weatherService: fakeWeatherService,
          earthquakeService: fakeEarthquakeService,
          llmService: fakeLlmService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Alerts'), findsOneWidget);
    expect(find.text('No active alerts for your area'), findsOneWidget);
  });

  testWidgets('HomeScreen renders Recent Earthquakes Card with No recent earthquakes message when empty',
      (WidgetTester tester) async {
    final fakeLocationService = FakeLocationService(
      currentStatus: LocationPermission.whileInUse,
    );
    final fakeWeatherService = FakeWeatherService();
    final fakeEarthquakeService = FakeEarthquakeService(mockEarthquakes: []);
    final fakeLlmService = FakeLlmService();

    await tester.pumpWidget(
      buildTestableWidget(
        HomeScreen(
          userProfile: testProfile,
          authService: authService,
          locationService: fakeLocationService,
          weatherService: fakeWeatherService,
          earthquakeService: fakeEarthquakeService,
          llmService: fakeLlmService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Earthquakes'), findsOneWidget);
    expect(find.text('No recent earthquakes near you'), findsOneWidget);
  });

  testWidgets('HomeScreen renders Recent Earthquakes Card with Here ring badge when quakes exist',
      (WidgetTester tester) async {
    final fakeLocationService = FakeLocationService(
      currentStatus: LocationPermission.whileInUse,
    );
    final fakeWeatherService = FakeWeatherService();
    final fakeEarthquakeService = FakeEarthquakeService(
      mockEarthquakes: [
        Earthquake(
          magnitude: 3.2,
          place: '4 km CA of Beverly Hills, CA',
          time: DateTime(2026, 10, 28, 14, 15),
          latitude: 34.07,
          longitude: -118.40,
          depth: 8.5,
          distanceKm: 1.8,
          ringTag: 'Here',
        ),
      ],
    );
    final fakeLlmService = FakeLlmService();

    await tester.pumpWidget(
      buildTestableWidget(
        HomeScreen(
          userProfile: testProfile,
          authService: authService,
          locationService: fakeLocationService,
          weatherService: fakeWeatherService,
          earthquakeService: fakeEarthquakeService,
          llmService: fakeLlmService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Earthquakes'), findsOneWidget);
    expect(find.text('Here'), findsOneWidget);
    expect(find.text('M 3.2'), findsOneWidget);
    expect(find.text('1.8 km away'), findsOneWidget);
    expect(find.text('4 km CA of Beverly Hills, CA'), findsOneWidget);
  });

  testWidgets('HomeScreen renders error message when earthquake API fails',
      (WidgetTester tester) async {
    final fakeLocationService = FakeLocationService(
      currentStatus: LocationPermission.whileInUse,
    );
    final fakeWeatherService = FakeWeatherService();
    final fakeEarthquakeService = FakeEarthquakeService(shouldFail: true);
    final fakeLlmService = FakeLlmService();

    await tester.pumpWidget(
      buildTestableWidget(
        HomeScreen(
          userProfile: testProfile,
          authService: authService,
          locationService: fakeLocationService,
          weatherService: fakeWeatherService,
          earthquakeService: fakeEarthquakeService,
          llmService: fakeLlmService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unable to fetch earthquake data'), findsOneWidget);
  });

  testWidgets('HomeScreen displays exact street address, city, state, and zip code from reverse-geocoding',
      (WidgetTester tester) async {
    final fakeLocationService = FakeLocationService(
      currentStatus: LocationPermission.whileInUse,
      mockPlacemark: Placemark(
        street: '1 LMU Drive',
        locality: 'Los Angeles',
        administrativeArea: 'CA',
        postalCode: '90045',
      ),
    );
    final fakeWeatherService = FakeWeatherService();
    final fakeEarthquakeService = FakeEarthquakeService();
    final fakeLlmService = FakeLlmService();

    await tester.pumpWidget(
      buildTestableWidget(
        HomeScreen(
          userProfile: testProfile,
          authService: authService,
          locationService: fakeLocationService,
          weatherService: fakeWeatherService,
          earthquakeService: fakeEarthquakeService,
          llmService: fakeLlmService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 LMU Drive, Los Angeles, CA, 90045'), findsWidgets);
  });

  testWidgets('HomeScreen shows SnackBar when location services are disabled on device',
      (WidgetTester tester) async {
    final fakeLocationService = FakeLocationService(
      gpsEnabled: false,
    );
    final fakeWeatherService = FakeWeatherService();
    final fakeEarthquakeService = FakeEarthquakeService();
    final fakeLlmService = FakeLlmService();

    await tester.pumpWidget(
      buildTestableWidget(
        HomeScreen(
          userProfile: testProfile,
          authService: authService,
          locationService: fakeLocationService,
          weatherService: fakeWeatherService,
          earthquakeService: fakeEarthquakeService,
          llmService: fakeLlmService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Location services are disabled. Please enable GPS in device settings.'),
      findsOneWidget,
    );
    expect(fakeLocationService.getCurrentPositionCalled, false);
  });

  testWidgets('HomeScreen shows success SnackBar when location permission is granted',
      (WidgetTester tester) async {
    final fakeLocationService = FakeLocationService(
      currentStatus: LocationPermission.denied,
      requestStatus: LocationPermission.whileInUse,
    );
    final fakeWeatherService = FakeWeatherService();
    final fakeEarthquakeService = FakeEarthquakeService();
    final fakeLlmService = FakeLlmService();

    await tester.pumpWidget(
      buildTestableWidget(
        HomeScreen(
          userProfile: testProfile,
          authService: authService,
          locationService: fakeLocationService,
          weatherService: fakeWeatherService,
          earthquakeService: fakeEarthquakeService,
          llmService: fakeLlmService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Location permission granted.'), findsOneWidget);
    expect(fakeLocationService.getCurrentPositionCalled, true);
  });

  testWidgets('HomeScreen shows explanatory SnackBar when location permission is denied',
      (WidgetTester tester) async {
    final fakeLocationService = FakeLocationService(
      currentStatus: LocationPermission.denied,
      requestStatus: LocationPermission.denied,
    );
    final fakeWeatherService = FakeWeatherService();
    final fakeEarthquakeService = FakeEarthquakeService();
    final fakeLlmService = FakeLlmService();

    await tester.pumpWidget(
      buildTestableWidget(
        HomeScreen(
          userProfile: testProfile,
          authService: authService,
          locationService: fakeLocationService,
          weatherService: fakeWeatherService,
          earthquakeService: fakeEarthquakeService,
          llmService: fakeLlmService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Location permission is needed to show local hazard briefings for your area.'),
      findsOneWidget,
    );
  });

  testWidgets('HomeScreen shows Blocked Banner and Open App Settings button when permanently denied',
      (WidgetTester tester) async {
    final fakeLocationService = FakeLocationService(
      currentStatus: LocationPermission.deniedForever,
    );
    final fakeWeatherService = FakeWeatherService();
    final fakeEarthquakeService = FakeEarthquakeService();
    final fakeLlmService = FakeLlmService();

    await tester.pumpWidget(
      buildTestableWidget(
        HomeScreen(
          userProfile: testProfile,
          authService: authService,
          locationService: fakeLocationService,
          weatherService: fakeWeatherService,
          earthquakeService: fakeEarthquakeService,
          llmService: fakeLlmService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Location Access Blocked banner and button
    expect(find.text('Location Access Blocked'), findsOneWidget);
    final settingsButton = find.text('Open App Settings');
    expect(settingsButton, findsOneWidget);

    // Tap button to verify openAppSettings is invoked
    await tester.tap(settingsButton);
    await tester.pumpAndSettle();
    expect(fakeLocationService.openSettingsCalled, true);
  });

  testWidgets('Log out from the account sheet ends the session and shows LoginScreen',
      (WidgetTester tester) async {
    final fakeLocationService = FakeLocationService(
      currentStatus: LocationPermission.whileInUse,
    );
    final fakeWeatherService = FakeWeatherService();
    final fakeEarthquakeService = FakeEarthquakeService();
    final fakeLlmService = FakeLlmService();

    await tester.pumpWidget(
      buildTestableWidget(
        HomeScreen(
          userProfile: testProfile,
          authService: authService,
          locationService: fakeLocationService,
          weatherService: fakeWeatherService,
          earthquakeService: fakeEarthquakeService,
          llmService: fakeLlmService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(authService.isSessionActive, true);

    // Log out from the account sheet
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();

    // Verify session is ended and LoginScreen is shown
    expect(authService.isSessionActive, false);
    expect(find.text('Welcome Back, Jane!'), findsOneWidget);
  });

  group('Local News by Ring', () {
    final fireStory = NewsStory(
      outlet: 'KTLA',
      title: 'Brush fire burns near Culver City homes',
      description: 'Firefighters are battling a brush fire near homes in Culver City.',
      link: 'https://ktla.test/fire',
      published: DateTime.now().subtract(const Duration(hours: 1)),
    );
    final footballStory = NewsStory(
      outlet: 'LA Times',
      title: 'Auburn upsets Alabama',
      description: 'College football results.',
      link: 'https://lat.test/football',
      published: DateTime.now().subtract(const Duration(hours: 2)),
    );

    Future<FakeLlmService> pumpHome(WidgetTester tester, FakeNewsService news,
        {LlmResult? newsSummary, LlmResult? briefing}) async {
      final llm = FakeLlmService(
        newsSummaryResult: newsSummary,
        mockResult: briefing ??
            const LlmResult(text: 'It is 72°F and Sunny. [W1]', activeModel: 'openrouter/free', isSuccess: true),
      );
      await tester.pumpWidget(buildTestableWidget(HomeScreen(
        userProfile: testProfile,
        authService: authService,
        locationService: FakeLocationService(currentStatus: LocationPermission.whileInUse),
        weatherService: FakeWeatherService(),
        earthquakeService: FakeEarthquakeService(),
        llmService: llm,
        newsService: news,
      )));
      await tester.pumpAndSettle();
      return llm;
    }

    testWidgets('matched story shows ring, one-sentence summary, outlet, time, link and not-official label',
        (tester) async {
      await pumpHome(
        tester,
        FakeNewsService(stories: [fireStory, footballStory]),
        newsSummary: const LlmResult(
            text: '[N1] Firefighters are battling a brush fire near homes in Culver City.',
            activeModel: 'm',
            isSuccess: true),
      );
      await tester.scrollUntilVisible(find.text('Local news'), 300);

      expect(find.text('Local news'), findsOneWidget);
      expect(find.text('Firefighters are battling a brush fire near homes in Culver City.'), findsWidgets);
      expect(find.text('Auburn upsets Alabama'), findsNothing, reason: 'no nearby place, so dropped');
      expect(find.text('Culver City'), findsOneWidget); // matched place badge
      expect(find.text('Nearby'), findsWidgets); // ring badge (Culver City is ~10 km from the test GPS)
      expect(find.text('KTLA'), findsWidgets);
      expect(find.textContaining('Today'), findsWidgets);
      expect(find.text('Read story'), findsWidgets);
      expect(find.text('News report, not official'), findsWidgets);
    });

    testWidgets('news cited in the briefing shows "KTLA · news" and its label, time and link in the list',
        (tester) async {
      await pumpHome(
        tester,
        FakeNewsService(stories: [fireStory]),
        newsSummary: const LlmResult(
            text: '[N1] Firefighters are battling a brush fire near homes in Culver City.',
            activeModel: 'm',
            isSuccess: true),
        briefing: const LlmResult(
            text: 'KTLA reports firefighters are battling a brush fire near homes in Culver City. [N1] '
                'It is 72°F and Sunny. [W1]',
            activeModel: 'm',
            isSuccess: true),
      );
      expect(find.text('KTLA news'), findsOneWidget);
      await tester.tap(find.text('Based on 2 items'));
      await tester.pumpAndSettle();
      expect(find.text('News report, not official'), findsWidgets);
      expect(find.text('Read story'), findsWidgets);
    });

    testWidgets('matched news is passed to the briefing prompt as another source', (tester) async {
      final llm = await pumpHome(
        tester,
        FakeNewsService(stories: [fireStory]),
        newsSummary: const LlmResult(
            text: '[N1] Firefighters are battling a brush fire near homes in Culver City.',
            activeModel: 'm',
            isSuccess: true),
      );
      final briefingPrompt = llm.prompts.firstWhere((p) => p.contains('--- DATA ---'));
      expect(briefingPrompt, contains('[N1] (KTLA · News report, not official) Firefighters are battling'));
    });

    testWidgets('summary naming a place not in the story drops that story', (tester) async {
      await pumpHome(
        tester,
        FakeNewsService(stories: [fireStory]),
        newsSummary: const LlmResult(
            text: '[N1] A brush fire is spreading from Culver City into Santa Monica.',
            activeModel: 'm',
            isSuccess: true),
      );
      await tester.scrollUntilVisible(find.text('Local news'), 300);
      expect(find.textContaining('Santa Monica'), findsNothing);
      expect(find.text('No local news stories mention places near you right now.'), findsOneWidget);
    });

    testWidgets('unreachable feed shows a clear message and the app keeps working', (tester) async {
      await pumpHome(tester, FakeNewsService(unreachable: true));
      await tester.scrollUntilVisible(find.text('Local news'), 300);

      expect(find.textContaining('Local news is unavailable right now'), findsOneWidget);
      expect(find.textContaining('KTLA or LA Times'), findsOneWidget);
      expect(find.text('72°'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Earthquakes shows 3, then up to the 5 closest, with a note', (tester) async {
    final quakes = [
      for (var i = 0; i < 8; i++)
        Earthquake(
          magnitude: 2.5 + i / 10,
          place: 'Quake $i',
          time: DateTime.now(),
          latitude: 34.0,
          longitude: -118.3,
          depth: 5.0,
          distanceKm: 20.0 + i,
          ringTag: 'City-wide',
        ),
    ];
    final llm = FakeLlmService();
    await tester.pumpWidget(buildTestableWidget(HomeScreen(
      userProfile: testProfile,
      authService: authService,
      locationService: FakeLocationService(currentStatus: LocationPermission.whileInUse),
      weatherService: FakeWeatherService(),
      earthquakeService: FakeEarthquakeService(mockEarthquakes: quakes),
      llmService: llm,
      newsService: FakeNewsService(),
    )));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('Showing the 5 closest'), 300,
        scrollable: find.byType(Scrollable).first);

    // 3 shown, "Show 2 more" reveals up to 5.
    expect(find.text('M 2.7'), findsOneWidget);
    expect(find.text('M 2.8'), findsNothing);
    await tester.ensureVisible(find.text('Show 2 more'));
    await tester.tap(find.text('Show 2 more'));
    await tester.pumpAndSettle();
    expect(find.text('M 2.9'), findsOneWidget);
    expect(find.text('M 3.0'), findsNothing);
    expect(find.text('Show less'), findsOneWidget);
    expect(find.text('Showing the 5 closest of 8 earthquakes in the last 7 days.'), findsOneWidget);

    final briefingPrompt = llm.prompts.firstWhere((p) => p.contains('--- DATA ---'));
    expect(briefingPrompt, contains('[Q5]'));
    expect(briefingPrompt, isNot(contains('[Q6]')));
  });

  testWidgets('AI unavailable shows a short message and Try again, not the data list', (tester) async {
    final llm = FakeLlmService(
      mockResult: const LlmResult(text: 'AI response timed out.', activeModel: 'm', isSuccess: false),
    );
    await tester.pumpWidget(buildTestableWidget(HomeScreen(
      userProfile: testProfile,
      authService: authService,
      locationService: FakeLocationService(currentStatus: LocationPermission.whileInUse),
      weatherService: FakeWeatherService(),
      earthquakeService: FakeEarthquakeService(),
      llmService: llm,
      newsService: FakeNewsService(),
    )));
    await tester.pumpAndSettle();

    expect(find.textContaining("Your AI briefing isn't available right now"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('AI briefing unavailable'), findsOneWidget);
    expect(find.textContaining('Current weather: 72°F'), findsNothing);
    expect(find.textContaining('timed out'), findsNothing);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(llm.calls, 2);
  });

  testWidgets('Local news shows 3 stories, then "Show 2 more" reveals up to 5', (tester) async {
    const places = ['Culver City', 'Inglewood', 'Venice', 'Westwood', 'Pasadena', 'Burbank'];
    const topics = ['Fire', 'Flooding', 'Crash', 'Outage', 'Rescue', 'Closure'];
    final stories = [
      for (var i = 0; i < 6; i++)
        NewsStory(
          outlet: 'KTLA',
          title: '${topics[i]} in ${places[i]}',
          description: '',
          link: 'https://ktla.test/$i',
          published: DateTime.now().subtract(Duration(hours: i + 1)),
        ),
    ];
    await tester.pumpWidget(buildTestableWidget(HomeScreen(
      userProfile: testProfile,
      authService: authService,
      locationService: FakeLocationService(currentStatus: LocationPermission.whileInUse),
      weatherService: FakeWeatherService(),
      earthquakeService: FakeEarthquakeService(),
      llmService: FakeLlmService(
        newsSummaryResult: const LlmResult(text: '', activeModel: 'm', isSuccess: false),
      ),
      newsService: FakeNewsService(stories: stories),
    )));
    await tester.pumpAndSettle();

    final rows = find.textContaining(RegExp(r'^(Fire|Flooding|Crash|Outage|Rescue|Closure) in '));
    expect(rows, findsNWidgets(3));
    await tester.ensureVisible(find.text('Show 2 more'));
    await tester.tap(find.text('Show 2 more'));
    await tester.pumpAndSettle();
    expect(rows, findsNWidgets(5));
  });
}
