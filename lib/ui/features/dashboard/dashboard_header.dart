import 'package:material_ui/material_ui.dart';

import '../../../domain/models/account_models.dart';
import '../../app_controller.dart';
import '../../core/theme/app_theme.dart';
import '../account/account_picker.dart';

class HomeTopHeader extends StatelessWidget {
  const HomeTopHeader({
    super.key,
    required this.account,
    required this.areaLabel,
    required this.enabledCount,
    required this.rewardCount,
    required this.loggedIn,
    required this.isCompact,
    required this.isRunning,
    required this.hasReport,
    required this.themeMode,
    required this.onTapAccount,
    required this.onTapReport,
    required this.onTapAdd,
    required this.onToggleTheme,
  });

  final AccountProfile account;
  final String areaLabel;
  final int enabledCount;
  final int rewardCount;
  final bool loggedIn;
  final bool isCompact;
  final bool isRunning;
  final bool hasReport;
  final String themeMode;
  final VoidCallback onTapAccount;
  final VoidCallback onTapReport;
  final VoidCallback onTapAdd;
  final VoidCallback onToggleTheme;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final modeIcon = switch (themeMode) {
      'dark' => Icons.dark_mode_rounded,
      'system' => Icons.brightness_auto_rounded,
      _ => Icons.light_mode_rounded,
    };

    return Row(
      children: [
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              InkWell(
                onTap: onTapAccount,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AccountAvatar(
                        account: account,
                        size: isCompact ? 30 : 34,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          account.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: isCompact ? 20 : 23,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 22,
                        color: c.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
              if (!isCompact)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: c.border, width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: c.cardShadow,
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: loggedIn ? c.success : c.warn,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        rewardCount > 0
                            ? '$areaLabel · $enabledCount 项活动 · 已获 $rewardCount 份'
                            : '$areaLabel · 已启用 $enabledCount 项活动',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                          color: c.textSecondary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),

        // Today's Report Pill
        Material(
          color: c.surface,
          borderRadius: BorderRadius.circular(999),
          elevation: 0,
          child: InkWell(
            onTap: onTapReport,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: isCompact ? 11 : 14,
                vertical: 9,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: c.border, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: c.cardShadow,
                    blurRadius: 12,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(
                        Icons.receipt_long_rounded,
                        size: 17,
                        color: isRunning ? c.accent : c.textPrimary,
                      ),
                      if (hasReport || isRunning)
                        Positioned(
                          right: -2,
                          top: -2,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: isRunning ? c.accent : c.success,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (!isCompact) ...[
                    const SizedBox(width: 6),
                    Text(
                      '今日战报',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),

        if (isCompact) ...[
          const SizedBox(width: 8),
          _CircleIconPill(
            icon: modeIcon,
            tooltip: '切换深浅主题',
            onTap: onToggleTheme,
          ),
        ],

        const SizedBox(width: 8),
        _CircleIconPill(
          icon: Icons.add_rounded,
          tooltip: '添加或采集活动',
          onTap: onTapAdd,
        ),
      ],
    );
  }
}

class _CircleIconPill extends StatelessWidget {
  const _CircleIconPill({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: tooltip,
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          shape: BoxShape.circle,
          border: Border.all(color: c.border, width: 1),
          boxShadow: [
            BoxShadow(
              color: c.cardShadow,
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 38,
              height: 38,
              child: Icon(icon, size: 20, color: c.textPrimary),
            ),
          ),
        ),
      ),
    );
  }
}

/// 当前账号的领奖和登录入口。
class ScenarioCardsRow extends StatelessWidget {
  const ScenarioCardsRow({
    super.key,
    required this.controller,
    required this.isCompact,
    required this.enabledCount,
    required this.totalStepCount,
    required this.loggedIn,
    required this.hasHelper,
    required this.onRunAll,
    required this.onStop,
    required this.onDualLogin,
  });

  final AppController controller;
  final bool isCompact;
  final int enabledCount;
  final int totalStepCount;
  final bool loggedIn;
  final bool hasHelper;
  final VoidCallback onRunAll;
  final VoidCallback onStop;
  final VoidCallback onDualLogin;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final running = controller.isRunning;
    final canRun =
        !controller.runInProgress &&
        !controller.accountBusy &&
        enabledCount > 0;
    final progress = controller.totalSteps > 0
        ? (controller.completedSteps / controller.totalSteps).clamp(0.0, 1.0)
        : null;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryCard = SoftCard(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark
            ? const [Color(0xFF2E74FF), Color(0xFF1A54D8)]
            : const [Color(0xFF3A88FF), Color(0xFF1668FF)],
      ),
      borderColor: Colors.white.withValues(alpha: isDark ? 0.10 : 0.22),
      shadows: [
        BoxShadow(
          color: c.accent.withValues(alpha: isDark ? 0.24 : 0.20),
          blurRadius: 20,
          offset: const Offset(0, 7),
        ),
      ],
      radius: 20,
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 16 : 20,
        vertical: isCompact ? 15 : 18,
      ),
      onTap: running ? onStop : (canRun ? onRunAll : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: running
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.3,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      running ? '领取执行中' : '领取当前账号',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      running
                          ? '${controller.completedSteps}/${controller.totalSteps} · ${controller.currentActivityName}'
                          : '${controller.currentAccount.roleName.isEmpty ? controller.currentAccount.displayName : controller.currentAccount.roleName} · $enabledCount 项活动',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                        color: Colors.white.withValues(alpha: 0.88),
                        height: 1.35,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  running ? '停止' : (canRun ? '开始' : '待执行'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: c.accent,
                  ),
                ),
              ),
            ],
          ),
          if (running) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                color: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.24),
              ),
            ),
          ],
        ],
      ),
    );

    final authSnap = controller.auth;
    final authReady = loggedIn && hasHelper;
    final anyExpired = authSnap?.hasAnyExpired == true;
    final webState = authSnap?.webState ?? ChannelAuthState.none;
    final helperState = authSnap?.helperState ?? ChannelAuthState.none;
    final authAccent = authReady ? c.success : (anyExpired ? c.danger : c.warn);
    final authSoft = authReady
        ? c.successSoft
        : (anyExpired ? c.dangerSoft : c.warnSoft);

    Color chanColor(ChannelAuthState st) => switch (st) {
      ChannelAuthState.valid => c.success,
      ChannelAuthState.expired => c.danger,
      ChannelAuthState.unknown => c.warn,
      ChannelAuthState.none => c.textMuted,
    };
    String chanLabel(String name, ChannelAuthState st) => switch (st) {
      ChannelAuthState.valid => '$name 在线',
      ChannelAuthState.expired => '$name 过期',
      ChannelAuthState.unknown => '$name 待检',
      ChannelAuthState.none => '$name 未登',
    };

    final authCard = SoftCard(
      radius: 20,
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 16 : 20,
        vertical: isCompact ? 14 : 18,
      ),
      onTap: onDualLogin,
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: authSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: Icon(
              authReady
                  ? Icons.verified_user_rounded
                  : (anyExpired
                        ? Icons.warning_amber_rounded
                        : Icons.qr_code_scanner_rounded),
              color: authAccent,
              size: 21,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'QQ 一码双登',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: c.textPrimary,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    _ChannelStatusDot(
                      color: chanColor(webState),
                      state: webState,
                      label: chanLabel('官网/心悦', webState),
                    ),
                    _ChannelStatusDot(
                      color: chanColor(helperState),
                      state: helperState,
                      label: chanLabel('DNF助手', helperState),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: anyExpired ? c.dangerSoft : c.accentSoft,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              anyExpired ? '重登' : (authReady ? '切换' : '扫码'),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: anyExpired ? c.danger : c.accent,
              ),
            ),
          ),
        ],
      ),
    );

    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [primaryCard, const SizedBox(height: 10), authCard],
      );
    }

    return Row(
      children: [
        Expanded(flex: 12, child: primaryCard),
        const SizedBox(width: 14),
        Expanded(flex: 10, child: authCard),
      ],
    );
  }
}

class _ChannelStatusDot extends StatelessWidget {
  const _ChannelStatusDot({
    required this.color,
    required this.state,
    required this.label,
  });

  final Color color;
  final ChannelAuthState state;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final expired = state == ChannelAuthState.expired;
    final icon = switch (state) {
      ChannelAuthState.valid => Icons.check_circle_rounded,
      ChannelAuthState.expired => Icons.error_rounded,
      ChannelAuthState.unknown => Icons.help_outline_rounded,
      ChannelAuthState.none => Icons.remove_circle_outline_rounded,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13.5, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: expired ? c.danger : c.textSecondary,
            height: 1.3,
          ),
        ),
      ],
    );
  }
}
