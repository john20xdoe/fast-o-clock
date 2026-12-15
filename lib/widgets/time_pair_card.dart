import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Formats a positive [Duration] for the Start/End overlay pill.
///
/// Returns `null` when [duration] is less than 1 minute (including zero or
/// negative durations) so invalid/incomplete pairs hide the pill.
String? formatDurationPill(Duration duration) {
  final totalMinutes = duration.inMinutes;
  if (totalMinutes <= 0) return null;

  final days = totalMinutes ~/ (24 * 60);
  final hours = (totalMinutes % (24 * 60)) ~/ 60;
  final mins = totalMinutes % 60;
  final mm = mins.toString().padLeft(2, '0');

  if (days > 0) {
    final hh = hours.toString().padLeft(2, '0');
    return '$days D, $hh H, $mm Min';
  }
  if (hours > 0) {
    return '$hours H, $mm Min';
  }
  return '$mins Min';
}

class TimePairEntry {
  final String label;
  final String? labelSuffix;
  final DateTime? localTime;
  final String placeholder;
  final VoidCallback? onTap;
  final Widget? trailingIcon;

  const TimePairEntry({
    required this.label,
    this.labelSuffix,
    required this.localTime,
    this.placeholder = 'Not set',
    this.onTap,
    this.trailingIcon,
  });
}

enum TimePairCardStyle {
  elevatedCard,
  outlinedPanel,
}

class TimePairCard extends StatelessWidget {
  static final DateFormat _panelTimeFmt = DateFormat('h:mm a');
  static final DateFormat _panelDateFmt = DateFormat('MMM d • EEE');

  static const Key durationPillKey = ValueKey('time_pair_duration_pill');

  final TimePairEntry start;
  final TimePairEntry? end;
  final TimePairCardStyle style;

  const TimePairCard({
    super.key,
    required this.start,
    required this.end,
    this.style = TimePairCardStyle.outlinedPanel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCard = style == TimePairCardStyle.elevatedCard;
    final rowPadding = isCard
        ? const EdgeInsets.symmetric(horizontal: 16, vertical: 12)
        : const EdgeInsets.symmetric(horizontal: 14, vertical: 10);
    final trailingGap = isCard ? 12.0 : 10.0;

    final startTime = start.localTime;
    final endTime = end?.localTime;
    final durationLabel = (startTime != null && endTime != null)
        ? formatDurationPill(endTime.difference(startTime))
        : null;

    final rowsColumn = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildRow(theme, start, rowPadding: rowPadding, trailingGap: trailingGap),
        if (end != null) ...[
          const Divider(height: 1),
          _buildRow(theme, end!, rowPadding: rowPadding, trailingGap: trailingGap),
        ],
      ],
    );

    final body = Stack(
      alignment: Alignment.center,
      children: [
        rowsColumn,
        if (end != null && durationLabel != null)
          Positioned.fill(
            child: IgnorePointer(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Align(
                  alignment: Alignment.center,
                  child: Container(
                    key: durationPillKey,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant
                            .withValues(alpha: 0.7),
                      ),
                    ),
                    child: Text(
                      durationLabel,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    if (isCard) {
      return Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: body,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: body,
    );
  }

  Widget _buildRow(
    ThemeData theme,
    TimePairEntry entry, {
    required EdgeInsets rowPadding,
    required double trailingGap,
  }) {
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final labelWidget = entry.labelSuffix != null && entry.labelSuffix!.isNotEmpty
        ? Text.rich(
            TextSpan(
              style: labelStyle,
              children: [
                TextSpan(
                  text: '${entry.label} ',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: entry.labelSuffix),
              ],
            ),
          )
        : Text(
            entry.label,
            style: labelStyle?.copyWith(fontWeight: FontWeight.w700),
          );

    final content = Padding(
      padding: rowPadding,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                labelWidget,
                const SizedBox(height: 4),
                if (entry.localTime != null)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          _panelTimeFmt.format(entry.localTime!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _panelDateFmt.format(entry.localTime!).toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  Text(
                    entry.placeholder,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(width: trailingGap),
          SizedBox(
            width: 24,
            child: entry.trailingIcon != null
                ? Center(child: entry.trailingIcon)
                : null,
          ),
        ],
      ),
    );

    if (entry.onTap == null) return content;
    return InkWell(onTap: entry.onTap, child: content);
  }
}
