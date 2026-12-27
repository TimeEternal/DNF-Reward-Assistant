import 'package:material_ui/material_ui.dart';

import '../../../domain/models/activity_models.dart';
import '../../../domain/models/run_models.dart';
import '../../app_controller.dart';
import '../../core/adaptive_sheet.dart';
import '../../core/theme/app_theme.dart';
import '../account/account_picker.dart';
import '../auth/qq_login_webview_page.dart';
import 'activity_detail_sheet.dart';
import 'activity_editor_sheet.dart';
import 'activity_tile.dart';
import 'dashboard_header.dart';
import 'report_sheet.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.controller,
    required this.onGoToAccount,
    required this.onGoToSniffer,
  });

  final AppController controller;
  final VoidCallback onGoToAccount;
  final VoidCallback onGoToSniffer;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  String _selectedCategory = '全部';
  String _logFilter = 'all'; // 'all' | 'success' | 'error'

  List<String> _buildCategories(List<ActivityConfig> list) {
    final cats = <String>{'全部'};
    for (final a in list) {
      if (a.category.trim().isNotEmpty) cats.add(a.category.trim());
    }
    return cats.toList();
  }

  Future<void> _openEditor([ActivityConfig? existing]) async {
    final res = await ActivityEditorSheet.show(
      context,
      initial: existing,
      now: widget.controller.currentTime,
    );
    if (res != null) {
      await widget.controller.upsertActivity(res);
    }
  }

  Future<void> _openDualLogin() async {
    final msg = await QqLoginWebViewPage.open(
      context,
      controller: widget.controller,
      mode: LoginFlowMode.dualQr,
    );
    if (!mounted || msg == null) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _confirmDelete(ActivityConfig activity) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('删除活动'),
        content: Text('确定删除「${activity.name}」吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.colors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.deleteActivity(activity.id);
    }
  }

  void _openAddMenu() {
    final c = context.colors;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '添加新活动',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              _SheetActionTile(
                icon: Icons.radar_rounded,
                iconBg: c.accentSoft,
                iconColor: c.accent,
                title: '打开内置浏览器采集活动',
                subtitle: '自动抓取 DNF 官网 / 心悦 / 嘉年华接口生成步骤',
                onTap: () {
                  Navigator.of(ctx).pop();
                  widget.onGoToSniffer();
                },
              ),
              const SizedBox(height: 10),
              _SheetActionTile(
                icon: Icons.edit_note_rounded,
                iconBg: c.successSoft,
                iconColor: c.success,
                title: '手动新建自定义活动',
                subtitle: '自定义 AMS / IDE / 心悦 / 编年执行步骤',
                onTap: () {
                  Navigator.of(ctx).pop();
                  _openEditor();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openReportSheet() {
    showAdaptiveSideSheet<void>(
      context,
      barrierLabel: '今日战报',
      desktopWidth: 420,
      mobileInitialSize: 0.78,
      mobileMinSize: 0.48,
      mobileMaxSize: 0.94,
      builder: (ctx, isSideDrawer, scrollCtrl) => ReportSheetContent(
        controller: widget.controller,
        initialFilter: _logFilter,
        onFilterChanged: (f) => _logFilter = f,
        scrollController: scrollCtrl,
        isSideDrawer: isSideDrawer,
        onRunAll: () {
          Navigator.of(ctx).pop();
          widget.controller.runAll();
        },
      ),
    );
  }

  void _openActivityDetail(ActivityConfig activity) {
    showAdaptiveSideSheet<void>(
      context,
      barrierLabel: activity.name,
      desktopWidth: 400,
      mobileInitialSize: 0.72,
      mobileMinSize: 0.45,
      mobileMaxSize: 0.92,
      builder: (sheetCtx, isSideDrawer, scrollCtrl) => ListenableBuilder(
        listenable: widget.controller,
        builder: (_, _) {
          final fresh = widget.controller.activities.firstWhere(
            (a) => a.id == activity.id,
            orElse: () => activity,
          );
          return ActivityDetailSheet(
            activity: fresh,
            controller: widget.controller,
            scrollController: scrollCtrl,
            isSideDrawer: isSideDrawer,
            onToggle: (v) => widget.controller.toggleActivity(fresh.id, v),
            onRunSingle: () {
              Navigator.of(sheetCtx).pop();
              widget.controller.runSingle(fresh.id);
            },
            onEdit: () {
              Navigator.of(sheetCtx).pop();
              _openEditor(fresh);
            },
            onDelete: () {
              Navigator.of(sheetCtx).pop();
              _confirmDelete(fresh);
            },
          );
        },
      ),
    );
  }

  TileRunState _resolveTileState(ActivityConfig activity, AppController ctrl) {
    if (ctrl.isRunning && ctrl.currentActivityName == activity.name) {
      return const TileRunState(
        kind: TileStatusKind.running,
        subtitle: '正在领取中...',
      );
    }

    final summary = ctrl.latestSummary;
    if (summary != null) {
      final results = summary.results
          .where((r) => r.activityId == activity.id)
          .toList();
      if (results.isNotEmpty) {
        final successCount = results
            .where((r) => r.outcome == StepOutcome.success)
            .length;
        final claimedCount = results
            .where((r) => r.outcome == StepOutcome.alreadyClaimed)
            .length;
        final authExp = results.any(
          (r) => r.outcome == StepOutcome.authExpired,
        );
        final errCount = results
            .where((r) => r.outcome == StepOutcome.error)
            .length;
        final rewards = results.expand((r) => r.rewards).toList();

        if (authExp) {
          return const TileRunState(
            kind: TileStatusKind.warn,
            subtitle: '登录态失效 · 需刷新',
          );
        }
        if (rewards.isNotEmpty) {
          return TileRunState(
            kind: TileStatusKind.done,
            subtitle:
                '已获 ${rewards.first}${rewards.length > 1 ? ' 等${rewards.length}项' : ''}',
          );
        }
        if (successCount > 0) {
          return TileRunState(
            kind: TileStatusKind.done,
            subtitle: '已完成 · 成功 $successCount 步',
          );
        }
        if (claimedCount > 0 && errCount == 0) {
          return const TileRunState(
            kind: TileStatusKind.claimed,
            subtitle: '今日已领完',
          );
        }
        if (errCount > 0) {
          return TileRunState(
            kind: TileStatusKind.warn,
            subtitle: '$errCount 步执行异常',
          );
        }
      }
    }

    if (!activity.enabled) {
      return const TileRunState(
        kind: TileStatusKind.disabled,
        subtitle: '已停用 · 点圆钮开启',
      );
    }

    final isChronicle = activity.steps.any((s) => s.kind == StepKind.chronicle);
    final isHelperAct = activity.steps.any((s) => s.kind == StepKind.helperAct);
    return TileRunState(
      kind: TileStatusKind.idle,
      subtitle: isChronicle
          ? '编年 4.0 全自动'
          : (isHelperAct
                ? '助手任务 · 抽奖兑换'
                : '${activity.enabledStepCount} 个步骤 · 待执行'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final c = context.colors;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final activities = ctrl.activities;
        final categories = _buildCategories(activities);
        if (!categories.contains(_selectedCategory)) {
          _selectedCategory = '全部';
        }
        final filtered = _selectedCategory == '全部'
            ? activities
            : activities.where((a) => a.category == _selectedCategory).toList();

        final enabledCount = activities.where((a) => a.enabled).length;
        final totalStepCount = activities
            .where((a) => a.enabled)
            .fold<int>(0, (acc, a) => acc + a.enabledStepCount);

        final auth = ctrl.auth;
        final loggedIn = auth?.loggedIn == true;
        final hasHelper = auth?.hasHelperAuth == true;
        final account = ctrl.currentAccount;
        final areaLabel = account.roleDescription.isNotEmpty
            ? account.roleDescription
            : (loggedIn ? '待选角色' : '未绑定角色');
        final rewardCount = ctrl.latestSummary?.rewards.length ?? 0;

        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final isCompact = width < 600;
            final padH = isCompact ? 16.0 : 28.0;
            final crossAxisCount = width >= 1120 ? 4 : (width >= 660 ? 3 : 2);
            final tileHeight = isCompact ? 124.0 : 126.0;

            return Stack(
              children: [
                CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        padH,
                        isCompact ? 12 : 22,
                        padH,
                        0,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1180),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                HomeTopHeader(
                                  account: account,
                                  areaLabel: areaLabel,
                                  enabledCount: enabledCount,
                                  rewardCount: rewardCount,
                                  loggedIn: loggedIn,
                                  isCompact: isCompact,
                                  isRunning: ctrl.isRunning,
                                  hasReport:
                                      ctrl.latestSummary != null ||
                                      ctrl.logs.isNotEmpty,
                                  themeMode: ctrl.settings.themeMode,
                                  onTapAccount: () => showAccountSwitcher(
                                    context,
                                    ctrl,
                                    onManage: widget.onGoToAccount,
                                  ),
                                  onTapReport: _openReportSheet,
                                  onTapAdd: _openAddMenu,
                                  onToggleTheme: ctrl.toggleThemeMode,
                                ),
                                SizedBox(height: isCompact ? 16 : 22),
                                Row(
                                  children: [
                                    Text(
                                      '快捷场景',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        color: c.textSecondary,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      ctrl.isRunning
                                          ? '正在执行 ${ctrl.currentActivityName}'
                                          : (ctrl.runningAccountName == null
                                                ? ''
                                                : '${ctrl.runningAccountName} 正在领取'),
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: ctrl.isRunning
                                            ? c.accent
                                            : c.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                ScenarioCardsRow(
                                  controller: ctrl,
                                  isCompact: isCompact,
                                  enabledCount: enabledCount,
                                  totalStepCount: totalStepCount,
                                  loggedIn: loggedIn,
                                  hasHelper: hasHelper,
                                  onRunAll: ctrl.runAll,
                                  onStop: ctrl.stopRun,
                                  onDualLogin: _openDualLogin,
                                ),
                                SizedBox(height: isCompact ? 20 : 26),
                                Row(
                                  children: [
                                    Expanded(
                                      child: SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        child: Row(
                                          children: categories.map((cat) {
                                            final selected =
                                                cat == _selectedCategory;
                                            final label = cat == '全部'
                                                ? '全部活动'
                                                : cat;
                                            return Padding(
                                              padding: const EdgeInsets.only(
                                                right: 8,
                                              ),
                                              child: CategoryFilterPill(
                                                label: selected
                                                    ? '$label (${filtered.length})'
                                                    : label,
                                                selected: selected,
                                                onTap: () => setState(
                                                  () => _selectedCategory = cat,
                                                ),
                                              ),
                                            );
                                          }).toList(),
                                        ),
                                      ),
                                    ),
                                    if (!isCompact)
                                      Text(
                                        '点卡片看详情 · 点圆钮单跑',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: c.textMuted,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    if (filtered.isEmpty)
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(padH, 12, padH, 100),
                        sliver: SliverToBoxAdapter(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 460),
                              child: SoftCard(
                                padding: const EdgeInsets.all(28),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 52,
                                      height: 52,
                                      decoration: BoxDecoration(
                                        color: c.accentSoft,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Icon(
                                        Icons.inbox_outlined,
                                        color: c.accent,
                                        size: 26,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      '当前分类下暂无活动',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: c.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '可以使用内置采集器抓取新官网活动，或手动创建步骤',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: c.textMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    FilledButton.icon(
                                      onPressed: widget.onGoToSniffer,
                                      icon: const Icon(
                                        Icons.add_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('去采集新活动'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          padH,
                          0,
                          padH,
                          ctrl.isRunning ? 92 : 28,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1180),
                              child: GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: filtered.length,
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: crossAxisCount,
                                      mainAxisSpacing: isCompact ? 11 : 14,
                                      crossAxisSpacing: isCompact ? 11 : 14,
                                      mainAxisExtent: tileHeight,
                                    ),
                                itemBuilder: (_, idx) {
                                  final activity = filtered[idx];
                                  final tileState = _resolveTileState(
                                    activity,
                                    ctrl,
                                  );
                                  return ActivityTile(
                                    activity: activity,
                                    tileState: tileState,
                                    now: ctrl.currentTime,
                                    isCompact: isCompact,
                                    anyRunning:
                                        ctrl.runInProgress || ctrl.accountBusy,
                                    onTapCard: () =>
                                        _openActivityDetail(activity),
                                    onTapAction: () {
                                      if (!activity.enabled) {
                                        ctrl.toggleActivity(activity.id, true);
                                      } else if (!ctrl.runInProgress &&
                                          !ctrl.accountBusy) {
                                        ctrl.runSingle(activity.id);
                                      }
                                    },
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),

                if (ctrl.isRunning)
                  Positioned(
                    left: padH,
                    right: padH,
                    bottom: 16,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: RunningFloatBar(
                          controller: ctrl,
                          onOpenReport: _openReportSheet,
                          onStop: ctrl.stopRun,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _SheetActionTile extends StatelessWidget {
  const _SheetActionTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.canvas,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12, color: c.textMuted),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
