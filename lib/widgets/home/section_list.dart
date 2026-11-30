import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// A flat section on the page background: a title with a count, up to
/// [initial] rows, and "Show N more" to reveal up to [max] rows.
class SectionList extends StatefulWidget {
  final String title;
  final String? subtitle;
  final int count;
  final bool isLoading;
  final String? error;
  final String emptyText;
  final List<Widget> rows;
  final int initial;
  final int max;
  final Widget? footer;

  const SectionList({
    super.key,
    required this.title,
    this.subtitle,
    required this.count,
    required this.rows,
    required this.emptyText,
    this.isLoading = false,
    this.error,
    this.initial = 3,
    this.max = 5,
    this.footer,
  });

  @override
  State<SectionList> createState() => _SectionListState();
}

class _SectionListState extends State<SectionList> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final capped = widget.rows.take(widget.max).toList();
    final visible = _expanded ? capped : capped.take(widget.initial).toList();
    final hidden = capped.length - widget.initial;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: theme.textTheme.titleLarge?.copyWith(fontSize: 18),
                ),
              ),
              if (widget.count > 0 && !widget.isLoading)
                Text('${widget.count}', style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary)),
            ],
          ),
          if (widget.subtitle != null) ...[
            const SizedBox(height: 2),
            Text(widget.subtitle!, style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: 8),
          if (widget.isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: LinearProgressIndicator(minHeight: 2),
            )
          else if (widget.error != null)
            _Message(icon: Icons.error_outline, color: const Color(0xFFB54708), text: widget.error!)
          else if (widget.rows.isEmpty)
            _Message(icon: Icons.check_circle_outline, color: const Color(0xFF2E7D32), text: widget.emptyText)
          else ...[
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: Column(
                children: [
                  for (var i = 0; i < visible.length; i++) ...[
                    if (i > 0) const Divider(height: 1, thickness: 1, color: AppColors.border),
                    visible[i],
                  ],
                ],
              ),
            ),
            if (hidden > 0)
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 40)),
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(_expanded ? 'Show less' : 'Show $hidden more'),
              ),
          ],
          if (widget.footer != null && !widget.isLoading) widget.footer!,
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  const _Message({required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
