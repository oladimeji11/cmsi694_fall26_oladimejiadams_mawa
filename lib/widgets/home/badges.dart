import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Ring colors shared by every list: Here (red), Nearby (amber), City-wide (sky).
class RingColors {
  static const Color here = Color(0xFFD32F2F);
  static const Color nearby = Color(0xFFE65100);
  static const Color cityWide = AppColors.primary;

  static Color of(String? ring) {
    switch (ring) {
      case 'Here':
        return here;
      case 'Nearby':
        return nearby;
      default:
        return cityWide;
    }
  }
}

/// Amber used for anything that is a news report rather than official data.
class NewsColors {
  static const Color text = Color(0xFFB54708);
  static const Color fill = Color(0xFFFFF3E0);
}

/// Small rounded label, e.g. a source ("NWS") or "News report, not official".
class MawaBadge extends StatelessWidget {
  final String text;
  final Color background;
  final Color foreground;

  const MawaBadge(
    this.text, {
    super.key,
    this.background = AppColors.readOnlyFill,
    this.foreground = AppColors.primary,
  });

  const MawaBadge.news(this.text, {super.key})
      : background = NewsColors.fill,
        foreground = NewsColors.text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(6)),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: foreground),
      ),
    );
  }
}

/// A colored dot followed by the ring word ("Here", "Nearby", "City-wide").
class RingLabel extends StatelessWidget {
  final String ring;
  const RingLabel(this.ring, {super.key});

  @override
  Widget build(BuildContext context) {
    final color = RingColors.of(ring);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(ring, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
      ],
    );
  }
}
