import 'package:material_ui/material_ui.dart';

import '../../../domain/models/activity_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/dashboard_strings.dart';

enum TileStatusKind { idle, running, done, claimed, warn, disabled }

class TileRunState {
  const TileRunState({required this.kind, required this.subtitle});
  final TileStatusKind kind;
  final String subtitle;
}

IconData channelIconFor(ActivityConfig a) {
  final isChronicle =
      a.steps.any((s) => s.kind == StepKind.chronicle) || a.name.contains('编年');
  if (isChronicle) return Icons.auto_stories_rounded;
  if (a.steps.any((s) => s.kind == StepKind.helperAct) ||
      a.name.contains('鉴宝')) {
    return Icons.diamond_rounded;
  }
  if (a.category.contains('助手')) return Icons.auto_stories_rounded;
  if (a.category.contains('心悦') || a.name.contains('心悦')) {
    return Icons.workspace_premium_rounded;
  }
  if (a.category.contains('道聚城') || a.name.contains('道聚城')) {
    return Icons.shopping_bag_rounded;
  }
  if (a.name.contains('WeGame') || a.name.contains('嘉年华')) {
    return Icons.card_giftcard_rounded;
  }
  if (a.name.contains('井盖') || a.name.contains('挑战')) {
    return Icons.emoji_events_rounded;
  }
  return Icons.auto_awesome_rounded;
}

({String title, String? badge, bool isExpiring, bool isUrgent})
resolveActivityDisplay(ActivityConfig activity, DateTime now) {
  final structured = formatActivityExpiryBadge(activity.expiresAt, now);
  if (structured != null) {
    return (
      title: stripExpiryTagFromTitle(activity.name),
      badge: structured.label,
      isExpiring: true,
      isUrgent: structured.isUrgent,
    );
  }
  final parsed = _splitActivityTitle(activity.name);
  return (
    title: parsed.title,
    badge: parsed.badge,
    isExpiring: parsed.isExpiring,
    isUrgent: false,
  );
}

final RegExp _titleBadgeSplitRe =
    RegExp(r'^(.*?)\s*[（(]([^（）()]+)[）)]\s*$');
final RegExp _badgeDigitsDotRe = RegExp(r'\d+\.\d+');
final RegExp _badgeStopSuffixRe = RegExp(r'(\d+\.\d+)\s*止');

({String title, String? badge, bool isExpiring}) _splitActivityTitle(
  String raw,
) {
  final m = _titleBadgeSplitRe.firstMatch(raw.trim());
  if (m == null) {
    return (title: raw.trim(), badge: null, isExpiring: false);
  }
  final cleanTitle = m.group(1)!.trim();
  final rawBadge = m.group(2)!.trim();
  if (cleanTitle.isEmpty || rawBadge.length > 10) {
    return (title: raw.trim(), badge: null, isExpiring: false);
  }
  final expiring =
      rawBadge.contains('止') || _badgeDigitsDotRe.hasMatch(rawBadge);
  final displayBadge = rawBadge.replaceFirstMapped(
    _badgeStopSuffixRe,
    (g) => '${g.group(1)} 止',
  );
  return (title: cleanTitle, badge: displayBadge, isExpiring: expiring);
}

({Color bg, Color fg}) _softTechIconColors(
  ActivityConfig a,
  AppColors c,
  bool isDark,
) {
  final isChronicle =
      a.steps.any((s) => s.kind == StepKind.chronicle) ||
      a.category.contains('助手') ||
      a.name.contains('编年');
  if (isChronicle) {
    return (
      bg: isDark ? const Color(0x284F7CFF) : const Color(0xFFEDF2FF),
      fg: isDark ? const Color(0xFF7AA2FF) : const Color(0xFF2B62FF),
    );
  }
  if (a.category.contains('道聚城') || a.name.contains('道聚城')) {
    return (bg: c.successSoft, fg: c.success);
  }
  if (a.category.contains('心悦') || a.name.contains('心悦')) {
    return (
      bg: isDark ? const Color(0x28818CF8) : const Color(0xFFF1EFFF),
      fg: isDark ? const Color(0xFFA5B4FC) : const Color(0xFF5B5CE6),
    );
  }
  if (a.name.contains('井盖') || a.name.contains('挑战')) {
    return (bg: c.infoSoft, fg: c.info);
  }
  return (bg: c.accentSoft, fg: c.accent);
}

class CategoryFilterPill extends StatefulWidget {
  const CategoryFilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<CategoryFilterPill> createState() => _CategoryFilterPillState();
}

class _CategoryFilterPillState extends State<CategoryFilterPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final selected = widget.selected;
    final bgColor = selected
        ? c.accentSoft
        : (_hovered ? c.surface : Colors.transparent);
    final borderColor = selected
        ? c.accent.withValues(alpha: 0.22)
        : (_hovered ? c.border : Colors.transparent);
    final textColor = selected
        ? c.accent
        : (_hovered ? c.textPrimary : c.textSecondary);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: widget.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: borderColor, width: 1),
                ),
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: ActivityTypography.filterSize,
                    fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                    color: textColor,
                    height: 1.25,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 鸿蒙智家 / 米家风格柔和磁贴卡片（冰蓝微光图标 + 独立胶囊截止标签）
class ActivityTile extends StatefulWidget {
  const ActivityTile({
    super.key,
    required this.activity,
    required this.tileState,
    required this.now,
    required this.isCompact,
    required this.anyRunning,
    required this.onTapCard,
    required this.onTapAction,
  });

  final ActivityConfig activity;
  final TileRunState tileState;
  final DateTime now;
  final bool isCompact;
  final bool anyRunning;
  final VoidCallback onTapCard;
  final VoidCallback onTapAction;

  @override
  State<ActivityTile> createState() => _ActivityTileState();
}

class _ActivityTileState extends State<ActivityTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final activity = widget.activity;
    final tileState = widget.tileState;
    final isCompact = widget.isCompact;
    final iconData = channelIconFor(activity);
    final disabled = !activity.enabled;
    final parsed = resolveActivityDisplay(activity, widget.now);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconPalette = _softTechIconColors(activity, c, isDark);
    final iconBg = disabled ? c.surfaceElevated : iconPalette.bg;
    final iconFg = disabled ? c.textMuted : iconPalette.fg;
    final isChronicleBadge =
        parsed.badge != null &&
        (parsed.badge!.contains('任务') || parsed.badge!.contains('奖励'));

    final Color btnBg;
    final Color btnFg;
    final Widget btnChild;

    switch (tileState.kind) {
      case TileStatusKind.running:
        btnBg = c.accentSoft;
        btnFg = c.accent;
        btnChild = SizedBox(
          width: 15,
          height: 15,
          child: CircularProgressIndicator(strokeWidth: 2, color: btnFg),
        );
      case TileStatusKind.done:
        btnBg = c.accent;
        btnFg = Colors.white;
        btnChild = const Icon(
          Icons.check_rounded,
          size: 18,
          color: Colors.white,
        );
      case TileStatusKind.claimed:
        btnBg = c.successSoft;
        btnFg = c.success;
        btnChild = Icon(Icons.done_all_rounded, size: 17, color: btnFg);
      case TileStatusKind.warn:
        btnBg = c.warnSoft;
        btnFg = c.warn;
        btnChild = Icon(Icons.priority_high_rounded, size: 17, color: btnFg);
      case TileStatusKind.disabled:
        btnBg = c.surfaceElevated;
        btnFg = c.textMuted;
        btnChild = Icon(
          Icons.power_settings_new_rounded,
          size: 17,
          color: btnFg,
        );
      case TileStatusKind.idle:
        btnBg = _hovered ? c.accent : c.surfaceElevated;
        btnFg = _hovered ? Colors.white : c.textSecondary;
        btnChild = Icon(Icons.play_arrow_rounded, size: 19, color: btnFg);
    }

    final Color subColor = switch (tileState.kind) {
      TileStatusKind.running => c.accent,
      TileStatusKind.done => c.accent,
      TileStatusKind.claimed => c.success,
      TileStatusKind.warn => c.warn,
      TileStatusKind.disabled => c.textMuted,
      TileStatusKind.idle => c.textSecondary,
    };

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: SoftCard(
        radius: 20,
        padding: EdgeInsets.zero,
        onTap: widget.onTapCard,
        child: Opacity(
          opacity: disabled ? 0.82 : 1.0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.all(isCompact ? 14 : 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (!isCompact || parsed.badge == null)
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: iconBg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              alignment: Alignment.center,
                              child: Icon(iconData, size: 19, color: iconFg),
                            ),
                          if (parsed.badge != null) ...[
                            if (!isCompact) const SizedBox(width: 8),
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Tooltip(
                                  message: parsed.badge!,
                                  child: Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: isCompact ? 5 : 9,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: parsed.isUrgent
                                          ? c.dangerSoft
                                          : (parsed.isExpiring
                                                ? c.warnSoft
                                                : (isChronicleBadge
                                                      ? c.accentSoft
                                                      : c.surfaceElevated)),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      parsed.badge!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: ActivityTypography.badgeSize,
                                        fontWeight: FontWeight.w500,
                                        color: parsed.isUrgent
                                            ? c.danger
                                            : (parsed.isExpiring
                                                  ? c.warn
                                                  : (isChronicleBadge
                                                        ? c.accent
                                                        : c.textSecondary)),
                                        height: 1.25,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ] else
                            const Spacer(),
                          IconButton(
                            tooltip: widget.anyRunning
                                ? DashboardStrings.busy
                                : (disabled
                                      ? DashboardStrings.enable(parsed.title)
                                      : DashboardStrings.run(parsed.title)),
                            constraints: const BoxConstraints.tightFor(
                              width: 48,
                              height: 48,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: widget.anyRunning
                                ? null
                                : widget.onTapAction,
                            icon: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: btnBg,
                                shape: BoxShape.circle,
                              ),
                              child: Center(child: btnChild),
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            parsed.title,
                            maxLines: ActivityTypography.titleLines,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: ActivityTypography.titleSize,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                              height: ActivityTypography.titleHeight,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: tileState.kind == TileStatusKind.idle
                                      ? c.textMuted.withValues(alpha: 0.45)
                                      : subColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  tileState.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: ActivityTypography.statusSize,
                                    fontWeight: FontWeight.w400,
                                    color: subColor,
                                    height: ActivityTypography.statusHeight,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (tileState.kind == TileStatusKind.running ||
                  tileState.kind == TileStatusKind.done ||
                  tileState.kind == TileStatusKind.claimed ||
                  tileState.kind == TileStatusKind.warn)
                Container(height: 3, color: subColor.withValues(alpha: 0.72)),
            ],
          ),
        ),
      ),
    );
  }
}
