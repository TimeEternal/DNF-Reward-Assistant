import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../domain/models/activity_models.dart';
import '../../../domain/models/run_models.dart';
import '../../app_controller.dart';
import '../../core/theme/app_theme.dart';
import 'activity_tile.dart';
import 'exchange_priority_sheet.dart';

/// 点击磁贴滑出的活动详情抽屉（步骤战报 + 开关 + 编辑/单跑/官网）
class ActivityDetailSheet extends StatelessWidget {
  const ActivityDetailSheet({
    super.key,
    required this.activity,
    required this.controller,
    required this.isSideDrawer,
    required this.onToggle,
    required this.onRunSingle,
    required this.onEdit,
    required this.onDelete,
    this.scrollController,
  });

  final ActivityConfig activity;
  final AppController controller;
  final bool isSideDrawer;
  final ValueChanged<bool> onToggle;
  final VoidCallback onRunSingle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final iconData = channelIconFor(activity);
    final isFeatured = activity.steps.any(
      (s) => s.kind == StepKind.chronicle || s.kind == StepKind.helperAct,
    );
    final helperExchangeStep = activity.steps
        .where(
          (s) =>
              s.kind == StepKind.helperAct &&
              (s.helperAct?.exchangeCatalog.isNotEmpty ?? false),
        )
        .firstOrNull;
    final exchangeConfig = helperExchangeStep?.helperAct;
    final orderedExchange = exchangeConfig != null
        ? resolveOrderedExchangeCatalog(
            exchangeConfig.exchangeCatalog,
            controller.currentAccount.exchangePriorities[activity.id],
          )
        : const <ExchangePriorityItem>[];
    final stepResults =
        controller.latestSummary?.resultsForActivity(activity.id) ??
            const <StepExecutionResult>[];

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: isSideDrawer
            ? const BorderRadius.horizontal(left: Radius.circular(24))
            : const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            if (!isSideDrawer)
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isFeatured ? c.accentSoft : c.surfaceElevated,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      iconData,
                      color: isFeatured ? c.accent : c.textPrimary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          activity.name,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${activity.category} · ${activity.enabledStepCount}/${activity.steps.length} 个步骤',
                          style: TextStyle(fontSize: 12, color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: c.textSecondary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                children: [
                  if (activity.description.isNotEmpty) ...[
                    Text(
                      activity.description,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: c.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: activity.expiresAt != null
                          ? c.warnSoft
                          : c.canvas,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 16,
                          color: activity.expiresAt != null
                              ? c.warn
                              : c.textMuted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            formatActivityExpiryDescription(activity.expiresAt),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: activity.expiresAt != null
                                  ? c.warn
                                  : c.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Enable toggle row inside rounded box
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: c.canvas,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '参与「领取当前账号」',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: c.textPrimary,
                                ),
                              ),
                              Text(
                                activity.enabled ? '已加入自动领奖队列' : '已暂停自动执行',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: c.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(value: activity.enabled, onChanged: onToggle),
                      ],
                    ),
                  ),
                  if (exchangeConfig != null) ...[
                    const SizedBox(height: 12),
                    _ExchangePrioritySummaryBox(
                      activity: activity,
                      controller: controller,
                      exchangeConfig: exchangeConfig,
                      orderedExchange: orderedExchange,
                    ),
                  ],
                  const SizedBox(height: 18),

                  // Recent results or step list
                  Text(
                    stepResults.isNotEmpty ? '最近一次执行战报' : '包含的执行步骤',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (stepResults.isNotEmpty)
                    ...stepResults.map((r) {
                      final (color, icon, tag) = switch (r.outcome) {
                        StepOutcome.success => (
                            c.success,
                            Icons.check_circle_rounded,
                            '已获',
                          ),
                        StepOutcome.alreadyClaimed => (
                            c.textMuted,
                            Icons.task_alt_rounded,
                            '已领',
                          ),
                        StepOutcome.authExpired || StepOutcome.error => (
                            c.danger,
                            Icons.error_rounded,
                            '失败',
                          ),
                        _ => (
                            c.warn,
                            Icons.warning_amber_rounded,
                            '未达',
                          ),
                      };
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: c.canvas,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(icon, size: 15, color: color),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    r.stepName,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: c.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  tag,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: color,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              r.message,
                              style: TextStyle(
                                fontSize: 12,
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      );
                    })
                  else
                    ...activity.steps.map(
                      (s) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: c.canvas,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              s.enabled
                                  ? Icons.check_circle_outline_rounded
                                  : Icons.pause_circle_outline_rounded,
                              size: 16,
                              color: s.enabled ? c.accent : c.textMuted,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                s.name,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: s.enabled
                                      ? c.textPrimary
                                      : c.textMuted,
                                ),
                              ),
                            ),
                            Text(
                              s.kind.name.toUpperCase(),
                              style: TextStyle(
                                fontSize: 10.5,
                                color: c.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Bottom Action Bar
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.border)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton.icon(
                    onPressed:
                        controller.runInProgress || controller.accountBusy
                        ? null
                        : onRunSingle,
                    icon: const Icon(Icons.play_arrow_rounded, size: 19),
                    label: const Text('立即单独执行此活动'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onEdit,
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: const Text('编辑'),
                        ),
                      ),
                      if (activity.url.startsWith('http')) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              final uri = Uri.tryParse(activity.url);
                              if (uri != null) {
                                unawaited(
                                  launchUrl(
                                    uri,
                                    mode: LaunchMode.externalApplication,
                                  ),
                                );
                              }
                            },
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 15,
                            ),
                            label: const Text('官网'),
                          ),
                        ),
                      ],
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        onPressed: onDelete,
                        tooltip: '删除活动',
                        style: IconButton.styleFrom(
                          foregroundColor: c.danger,
                          side: BorderSide(color: c.dangerSoft),
                        ),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExchangePrioritySummaryBox extends StatelessWidget {
  const _ExchangePrioritySummaryBox({
    required this.activity,
    required this.controller,
    required this.exchangeConfig,
    required this.orderedExchange,
  });

  final ActivityConfig activity;
  final AppController controller;
  final HelperActStepConfig exchangeConfig;
  final List<ExchangePriorityItem> orderedExchange;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabledItems = orderedExchange.where((e) => e.enabled).toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.canvas,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '兑换优先级（截断式）',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '必须兑满当前第一顺位（或售罄）才会兑换下一项',
                      style: TextStyle(fontSize: 11.5, color: c.textMuted),
                    ),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () async {
                  final saved = await ExchangePrioritySheet.show(
                    context,
                    activityName: activity.name,
                    currencyName: exchangeConfig.currencyName,
                    catalog: exchangeConfig.exchangeCatalog,
                    truncateExchange: exchangeConfig.truncateExchange,
                    initialPrefs:
                        controller.currentAccount.exchangePriorities[activity.id],
                  );
                  if (saved == null) return;
                  final res = await controller.saveExchangePriorities(
                    activity.id,
                    saved,
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(res.message)));
                },
                icon: const Icon(Icons.low_priority_rounded, size: 16),
                label: const Text('调整'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (enabledItems.isEmpty)
            Text(
              '已暂停自动兑换（仅积攒${exchangeConfig.currencyName}）',
              style: TextStyle(fontSize: 12, color: c.textMuted),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < enabledItems.length && i < 4; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: i == 0 ? c.accentSoft : c.surface,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${i + 1}. ${enabledItems[i].label}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: i == 0 ? FontWeight.w600 : FontWeight.w400,
                        color: i == 0 ? c.accent : c.textSecondary,
                      ),
                    ),
                  ),
                if (enabledItems.length > 4)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '共 ${enabledItems.length} 项',
                      style: TextStyle(fontSize: 11.5, color: c.textMuted),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
