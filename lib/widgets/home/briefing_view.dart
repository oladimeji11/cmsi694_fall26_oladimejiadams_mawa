import 'package:flutter/material.dart';

import '../../models/ai_briefing.dart';
import '../../models/source_fact.dart';
import '../../services/grounded_briefing_service.dart';
import '../../theme/app_theme.dart';
import 'badges.dart';
import 'rows.dart';

/// The briefing inside the sky header: a verified paragraph with its sources,
/// a short "unavailable" message, or the plain item list after a failed check.
class BriefingView extends StatelessWidget {
  final AiBriefing briefing;
  final bool isLoading;
  final VoidCallback onRetry;
  final void Function(String link) onOpenStory;

  const BriefingView({
    super.key,
    required this.briefing,
    required this.isLoading,
    required this.onRetry,
    required this.onOpenStory,
  });

  @override
  Widget build(BuildContext context) {
    if (briefing.isUnavailable) return _unavailable(context);
    if (briefing.isFallback) return _fallback(context);
    return _verified(context);
  }

  Widget _verified(BuildContext context) {
    final theme = Theme.of(context);
    final paragraph = briefing.sentences.where((s) => !s.isHeader).map((s) => s.text).join(' ');

    // Items the paragraph actually cites (all items if it cited none).
    final citedIds = {for (final s in briefing.sentences) ...s.factIds};
    final cited = briefing.facts.facts.where((f) => citedIds.isEmpty || citedIds.contains(f.id)).toList();

    // One chip per source: NWS, USGS, or "<outlet> news" in amber.
    final chips = <String, bool>{};
    for (final f in cited) {
      if (f.kind == FactKind.news) {
        chips['${f.outletName} news'] = true;
      } else {
        chips[f.sourceLabel] = false;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          paragraph,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontSize: 17,
            height: 1.55,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in chips.entries) e.value ? MawaBadge.news(e.key) : MawaBadge(e.key),
          ],
        ),
        Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            minTileHeight: 40,
            childrenPadding: const EdgeInsets.only(bottom: 4),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            iconColor: AppColors.primary,
            collapsedIconColor: AppColors.primary,
            title: Text(
              'Based on ${cited.length} item${cited.length == 1 ? '' : 's'}',
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.primary, fontWeight: FontWeight.w600),
            ),
            children: [
              for (final f in cited) SourceItem(f, onOpenStory: onOpenStory),
              const SizedBox(height: 6),
              Text(
                'Written by ${briefing.activeModel} and checked against these items.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        _footer(context, verified: true),
      ],
    );
  }

  Widget _unavailable(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.cloud_off_outlined, color: AppColors.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                briefing.fallbackReason ?? GroundedBriefingService.unavailableReason,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: isLoading ? null : onRetry,
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Try again'),
        ),
        const SizedBox(height: 8),
        Text('AI briefing unavailable', style: theme.textTheme.bodySmall),
      ],
    );
  }

  Widget _fallback(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          briefing.fallbackReason ?? "We couldn't verify the AI summary, so here is the data itself.",
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        if (briefing.facts.isEmpty)
          Text('No hazards or weather data reported.', style: theme.textTheme.bodyMedium)
        else
          for (final f in briefing.facts.facts) SourceItem(f, onOpenStory: onOpenStory),
        _footer(context, verified: false),
      ],
    );
  }

  Widget _footer(BuildContext context, {required bool verified}) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Expanded(
            child: verified
                ? Text('✓ Verified against source data',
                    style: small?.copyWith(color: const Color(0xFF2E7D32), fontWeight: FontWeight.w600))
                : Text('Source data only', style: small?.copyWith(color: NewsColors.text, fontWeight: FontWeight.w600)),
          ),
          Text('Updated ${SourceFactSet.formatTime(briefing.timestamp)}', style: small),
        ],
      ),
    );
  }
}

/// One item the briefing is based on, with where it came from.
class SourceItem extends StatelessWidget {
  final SourceFact fact;
  final void Function(String link) onOpenStory;
  const SourceItem(this.fact, {super.key, required this.onOpenStory});

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textPrimary, height: 1.4);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: fact.kind == FactKind.news
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(fact.displayText, style: small),
                      const SizedBox(height: 4),
                      NewsMeta(
                        outlet: fact.outletName ?? 'News',
                        published: fact.publishedAt,
                        link: fact.link,
                        onOpen: onOpenStory,
                      ),
                    ],
                  )
                : Text(fact.displayText, style: small),
          ),
          if (fact.kind != FactKind.news) ...[
            const SizedBox(width: 10),
            MawaBadge(fact.sourceLabel),
          ],
        ],
      ),
    );
  }
}
