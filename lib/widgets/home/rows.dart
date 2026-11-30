import 'package:flutter/material.dart';

import '../../models/earthquake.dart';
import '../../models/news_story.dart';
import '../../models/source_fact.dart';
import '../../models/weather_alert.dart';
import '../../theme/app_theme.dart';
import '../../utils/time_format.dart';
import 'badges.dart';

const _rowPadding = EdgeInsets.symmetric(vertical: 12);

TextStyle? _primary(BuildContext c) =>
    Theme.of(c).textTheme.bodyMedium?.copyWith(fontSize: 15, fontWeight: FontWeight.w500, height: 1.35);
TextStyle? _meta(BuildContext c) => Theme.of(c).textTheme.bodySmall?.copyWith(fontSize: 13);

/// An NWS alert: severity dot, event name, until when, and the areas.
class AlertRow extends StatelessWidget {
  final WeatherAlert alert;
  const AlertRow(this.alert, {super.key});

  Color get _color {
    switch (alert.severity) {
      case 'Extreme':
      case 'Severe':
        return RingColors.here;
      case 'Moderate':
        return RingColors.nearby;
      default:
        return RingColors.cityWide;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: _rowPadding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Container(width: 8, height: 8, decoration: BoxDecoration(color: _color, shape: BoxShape.circle)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Text(alert.event, style: _primary(context))),
                    if (alert.expires != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 8, top: 2),
                        child: Text('until ${SourceFactSet.formatTime(alert.expires!.toLocal())}', style: _meta(context)),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${alert.severity} severity    ${SourceFactSet.shortAreas(alert.areaDesc, max: 2)}',
                  style: _meta(context),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A USGS earthquake: magnitude as the anchor, place, ring, distance and time.
class QuakeRow extends StatelessWidget {
  final Earthquake quake;
  const QuakeRow(this.quake, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: _rowPadding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 52,
            child: Text(
              'M ${quake.magnitude.toStringAsFixed(1)}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, height: 1.2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(quake.place, style: _primary(context)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 14,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    RingLabel(quake.ringTag),
                    Text('${quake.distanceKm.toStringAsFixed(1)} km away', style: _meta(context)),
                    Text(friendlyTime(quake.time), style: _meta(context)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Outlet, time, the "News report, not official" label and a link.
class NewsMeta extends StatelessWidget {
  final String outlet;
  final DateTime? published;
  final String? link;
  final void Function(String link)? onOpen;

  const NewsMeta({super.key, required this.outlet, this.published, this.link, this.onOpen});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(outlet, style: _meta(context)?.copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
        if (published != null) Text(friendlyTime(published!), style: _meta(context)),
        const MawaBadge.news(SourceFact.newsDisclaimer),
        if (link != null && link!.isNotEmpty && onOpen != null)
          InkWell(
            onTap: () => onOpen!(link!),
            child: Text(
              'Read story',
              style: _meta(context)?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.primary,
              ),
            ),
          ),
      ],
    );
  }
}

/// A local news story matched to a ring.
class NewsRow extends StatelessWidget {
  final NewsStory story;
  final void Function(String link) onOpen;
  const NewsRow(this.story, {super.key, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: _rowPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 14,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RingLabel(story.ringTag ?? 'City-wide'),
              if (story.matchedPlace != null) Text(story.matchedPlace!, style: _meta(context)),
            ],
          ),
          const SizedBox(height: 4),
          Text(story.summary ?? story.title, style: _primary(context)),
          const SizedBox(height: 6),
          NewsMeta(outlet: story.outlet, published: story.published, link: story.link, onOpen: onOpen),
        ],
      ),
    );
  }
}
