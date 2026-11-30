import 'package:flutter/material.dart';

import '../../models/weather_info.dart';
import '../../theme/app_theme.dart';
import '../../utils/weather_feel.dart';

/// The top of the home screen: a full-width band tinted like the sky outside,
/// with the conditions and the briefing, like a view out of the window.
class SkyHeader extends StatelessWidget {
  final Widget topBar;
  final String greeting;
  final String location;
  final WeatherInfo? weather;
  final bool weatherLoading;
  final String? weatherError;
  final Widget briefing;
  final VoidCallback? onRefreshBriefing;
  final Widget? notice;

  const SkyHeader({
    super.key,
    required this.topBar,
    required this.greeting,
    required this.location,
    required this.weather,
    required this.weatherLoading,
    required this.weatherError,
    required this.briefing,
    this.onRefreshBriefing,
    this.notice,
  });

  static const Map<SkyKind, Color> _tints = {
    SkyKind.clear: Color(0xFFD6ECFF),
    SkyKind.cloudy: Color(0xFFE2E9F1),
    SkyKind.rain: Color(0xFFCCD8E6),
    SkyKind.night: Color(0xFFD9DEF0),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final w = weather;
    final sky = w == null ? SkyKind.clear : WeatherFeel.skyFor(w.shortForecast, isDaytime: w.isDaytime);
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return AnimatedContainer(
      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 400),
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_tints[sky]!, AppColors.background],
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              topBar,
              const SizedBox(height: 8),
              Text(greeting, style: theme.textTheme.titleLarge),
              const SizedBox(height: 2),
              Row(
                children: [
                  const Icon(Icons.location_on_outlined, size: 16, color: AppColors.textSecondary),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(location,
                        style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
              if (notice != null) ...[const SizedBox(height: 12), notice!],
              const SizedBox(height: 20),
              _conditions(context),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: Text('Your safety briefing',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                  ),
                  if (onRefreshBriefing != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.refresh, size: 20, color: AppColors.textSecondary),
                      tooltip: 'Refresh briefing',
                      onPressed: onRefreshBriefing,
                    ),
                ],
              ),
              const SizedBox(height: 4),
              briefing,
            ],
          ),
        ),
      ),
    );
  }

  Widget _conditions(BuildContext context) {
    final theme = Theme.of(context);
    final w = weather;
    if (weatherLoading && w == null) {
      return Text('Checking conditions outside…', style: theme.textTheme.bodyLarge);
    }
    if (w == null) {
      return Text(weatherError ?? 'Weather unavailable right now.', style: theme.textTheme.bodyLarge);
    }
    final label = theme.textTheme.bodySmall;
    final value = theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500);
    Widget stat(String l, String v) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Text(l, style: label), Text(v, style: value)],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              '${w.temperature}°',
              style: theme.textTheme.displayMedium?.copyWith(
                fontSize: 64,
                fontWeight: FontWeight.w300,
                height: 1.0,
                letterSpacing: -2,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(w.shortForecast,
                      style: theme.textTheme.titleLarge?.copyWith(fontSize: 20, fontWeight: FontWeight.w500)),
                  Text(WeatherFeel.summary(w.temperature, w.shortForecast, unit: w.temperatureUnit),
                      style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 28,
          runSpacing: 8,
          children: [
            stat('Wind', '${w.windSpeed} ${w.windDirection}'.trim()),
            if (w.humidity != null) stat('Humidity', '${w.humidity}%'),
            if (w.precipitationChance != null) stat('Chance of rain', '${w.precipitationChance}%'),
          ],
        ),
      ],
    );
  }
}
