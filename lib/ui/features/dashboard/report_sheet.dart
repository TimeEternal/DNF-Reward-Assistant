import 'package:material_ui/material_ui.dart';

import '../../../domain/models/run_models.dart';
import '../../app_controller.dart';
import '../../core/theme/app_theme.dart';

class RunningFloatBar extends StatelessWidget {
  const RunningFloatBar({
    super.key,
    required this.controller,
    required this.onOpenReport,
    required this.onStop,
  });

  final AppController controller;
  final VoidCallback onOpenReport;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(999),
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: 0.16),
      child: InkWell(
        onTap: onOpenReport,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: c.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${controller.completedSteps}/${controller.totalSteps} · ${controller.currentActivityName.isEmpty ? '准备执行...' : controller.currentActivityName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              TextButton(
                onPressed: onOpenReport,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 32),
                ),
                child: const Text('看日志'),
              ),
              const SizedBox(width: 4),
              FilledButton(
                onPressed: onStop,
                style: FilledButton.styleFrom(
                  backgroundColor: c.dangerSoft,
                  foregroundColor: c.danger,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  minimumSize: const Size(0, 32),
                ),
                child: const Text('停止'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 今日战报与实时日志抽屉（内部持有筛选状态，切换筛选实时生效）
class ReportSheetContent extends StatefulWidget {
  const ReportSheetContent({
    super.key,
    required this.controller,
    required this.isSideDrawer,
    required this.onRunAll,
    this.initialFilter = 'all',
    this.onFilterChanged,
    this.scrollController,
  });

  final AppController controller;
  final bool isSideDrawer;
  final VoidCallback onRunAll;
  final String initialFilter;
  final ValueChanged<String>? onFilterChanged;
  final ScrollController? scrollController;

  @override
  State<ReportSheetContent> createState() => _ReportSheetContentState();
}

class _ReportSheetContentState extends State<ReportSheetContent> {
  late String _logFilter;
  late Listenable _mergedListenable;

  @override
  void initState() {
    super.initState();
    _logFilter = widget.initialFilter;
    _mergedListenable = Listenable.merge([
      widget.controller,
      widget.controller.logsListenable,
    ]);
  }

  @override
  void didUpdateWidget(ReportSheetContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      _mergedListenable = Listenable.merge([
        widget.controller,
        widget.controller.logsListenable,
      ]);
    }
  }

  void _setFilter(String next) {
    if (_logFilter == next) return;
    setState(() => _logFilter = next);
    widget.onFilterChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: _mergedListenable,
      builder: (context, _) {
        final summary = widget.controller.latestSummary;
        final allLogs = widget.controller.logs;
        final filteredLogs = allLogs.where((e) {
          if (_logFilter == 'success') return e.level == RunLogLevel.success;
          if (_logFilter == 'error') {
            return e.level == RunLogLevel.error || e.level == RunLogLevel.warn;
          }
          return true;
        }).toList();

        return Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: widget.isSideDrawer
                ? const BorderRadius.horizontal(left: Radius.circular(24))
                : const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            child: Column(
              children: [
                if (!widget.isSideDrawer)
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
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                  child: Row(
                    children: [
                      Text(
                        '今日战报',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      if (allLogs.isNotEmpty)
                        IconButton(
                          tooltip: '清空当前日志',
                          icon: Icon(
                            Icons.delete_sweep_outlined,
                            size: 20,
                            color: c.textSecondary,
                          ),
                          onPressed: widget.controller.clearLogs,
                        ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: c.textSecondary),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),

                // KPI Trio
                if (summary != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Row(
                      children: [
                        _KpiBox(
                          label: '领取成功',
                          value: '${summary.successCount}',
                          color: c.success,
                        ),
                        const SizedBox(width: 8),
                        _KpiBox(
                          label: '今日已领',
                          value: '${summary.alreadyClaimedCount}',
                          color: c.accent,
                        ),
                        const SizedBox(width: 8),
                        _KpiBox(
                          label: '异常/待检',
                          value: '${summary.errorCount}',
                          color: summary.errorCount > 0
                              ? c.danger
                              : c.textMuted,
                        ),
                      ],
                    ),
                  ),

                // Rewards Strip
                if (summary != null && summary.rewards.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.successSoft,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '本次收获（共 ${summary.rewards.length} 项）',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: c.success,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: summary.rewards
                                .take(12)
                                .map(
                                  (r) => Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: c.surface,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      r,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: c.textPrimary,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Filter pills
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: Row(
                    children: [
                      _MiniFilterPill(
                        label: '全部 (${allLogs.length})',
                        active: _logFilter == 'all',
                        onTap: () => _setFilter('all'),
                      ),
                      const SizedBox(width: 8),
                      _MiniFilterPill(
                        label: '成功',
                        active: _logFilter == 'success',
                        onTap: () => _setFilter('success'),
                      ),
                      const SizedBox(width: 8),
                      _MiniFilterPill(
                        label: '异常',
                        active: _logFilter == 'error',
                        onTap: () => _setFilter('error'),
                      ),
                    ],
                  ),
                ),

                // Log list or clean actionable empty state
                Expanded(
                  child: filteredLogs.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 52,
                                  height: 52,
                                  decoration: BoxDecoration(
                                    color: c.canvas,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.receipt_long_outlined,
                                    color: c.textMuted,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  allLogs.isEmpty ? '本次尚未执行领奖' : '该筛选下暂无记录',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: c.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '执行一键领奖后，每步奖励与接口状态都会实时展示在这里',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: c.textMuted,
                                  ),
                                ),
                                if (allLogs.isEmpty) ...[
                                  const SizedBox(height: 16),
                                  FilledButton.icon(
                                    onPressed:
                                        widget.controller.runInProgress ||
                                            widget.controller.accountBusy
                                        ? null
                                        : widget.onRunAll,
                                    icon: const Icon(
                                      Icons.play_arrow_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('领取当前账号'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          controller: widget.scrollController,
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                          itemCount: filteredLogs.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final item =
                                filteredLogs[filteredLogs.length - 1 - idx];
                            final (dotColor, levelIcon) = switch (item.level) {
                              RunLogLevel.success => (
                                  c.success,
                                  Icons.check_circle_rounded,
                                ),
                              RunLogLevel.warn => (
                                  c.warn,
                                  Icons.warning_amber_rounded,
                                ),
                              RunLogLevel.error => (
                                  c.danger,
                                  Icons.error_rounded,
                                ),
                              RunLogLevel.info => (
                                  c.accent,
                                  Icons.info_outline_rounded,
                                ),
                            };
                            final time = item.timestamp.length >= 19
                                ? item.timestamp.substring(11, 19)
                                : item.timestamp;
                            return Container(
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
                                      Icon(
                                        levelIcon,
                                        size: 15,
                                        color: dotColor,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          item.stepName?.isNotEmpty == true
                                              ? item.stepName!
                                              : (item.activityName ?? '系统状态'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: c.textPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        time,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: c.textMuted,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item.message,
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1.4,
                                      color: c.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _KpiBox extends StatelessWidget {
  const _KpiBox({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: c.canvas,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 11.5, color: c.textMuted)),
          ],
        ),
      ),
    );
  }
}

class _MiniFilterPill extends StatelessWidget {
  const _MiniFilterPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: active ? c.accentSoft : c.canvas,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? c.accent : c.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
