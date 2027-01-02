import 'dart:convert';

import '../../domain/models/account_models.dart';
import '../../domain/models/activity_models.dart';
import '../../domain/models/run_models.dart';
import 'chronicle_engine.dart';
import 'direct_http_client.dart';
import 'gtk_utils.dart';
import 'protocol_utils.dart';

const List<String> _defaultCurrencyKeys = [
  'stone',
  'point',
  'points',
  'score',
  'coin',
];
const List<String> _defaultRemainTimesKeys = [
  'remainTimes',
  'leftTimes',
  'lotteryTimes',
];
const Set<String> _defaultDirectTaskTypes = {
  'share',
  'sign',
  'daily_sign',
  'visit',
  'browse_page',
};

int? _readFirstInt(
  Map<String, dynamic> obj,
  String? preferredKey,
  List<String> fallbacks,
) {
  if (preferredKey != null && preferredKey.isNotEmpty) {
    final direct = parseDynamicInt(obj[preferredKey]);
    if (direct != null) return direct;
  }
  for (final key in fallbacks) {
    final val = parseDynamicInt(obj[key]);
    if (val != null) return val;
  }
  return null;
}

String _formatRewardList(dynamic rawList) {
  if (rawList is! List) return '';
  final parts = <String>[];
  for (final item in rawList) {
    if (item is! Map) continue;
    final name = (item['name'] ?? '').toString().trim();
    if (name.isEmpty) continue;
    final numVal = parseDynamicInt(item['num']);
    if (numVal != null && numVal > 0) {
      parts.add('$name×$numVal');
    } else {
      parts.add(name);
    }
  }
  return parts.join('、');
}

Map<String, dynamic>? _findMatchingExchangeItem(
  ExchangePriorityItem pref,
  List<Map<String, dynamic>> liveItems,
) {
  final targetId = pref.rewardId?.trim() ?? '';
  if (targetId.isNotEmpty) {
    for (final item in liveItems) {
      if ((item['id'] ?? '').toString().trim() == targetId) {
        return item;
      }
    }
  }

  final keyword = (pref.matchKeyword.trim().isNotEmpty
          ? pref.matchKeyword.trim()
          : pref.label.trim())
      .toLowerCase();
  if (keyword.isEmpty) return null;

  // Prefer exact or prefix match on reward name to avoid e.g. "5Q币" matching "50Q币".
  for (final item in liveItems) {
    final full = _formatRewardList(item['rewardList']).toLowerCase();
    final rawName = (item['name'] ?? '').toString().trim().toLowerCase();
    if (full == keyword ||
        rawName == keyword ||
        full.startsWith(keyword) ||
        rawName.startsWith(keyword)) {
      return item;
    }
  }

  for (final item in liveItems) {
    final full = _formatRewardList(item['rewardList']).toLowerCase();
    final rawName = (item['name'] ?? '').toString().trim().toLowerCase();
    if (full.contains(keyword) || rawName.contains(keyword)) {
      return item;
    }
  }
  return null;
}

/// Generic DNF Helper activity automation engine (e.g. `dzhu.qq.com/zangyi/activity/act`):
/// - Loads activity state (`getInfo`)
/// - Completes daily/weekly tasks (share + moment like) and claims task tickets
/// - Runs quick lottery draws until tickets are exhausted
/// - Claims cumulative milestones (`pickUpCumReward`)
/// - Performs strict truncated priority exchange (`exchange`) using per-account preferences
Future<StepExecutionResult> runHelperActAutomation({
  required AccountProfile account,
  required String activityId,
  required String activityName,
  required String stepId,
  required String stepName,
  required HelperActStepConfig config,
  required FetcherFn fetcher,
  SubLogCallback? onSubLog,
  SleepFn? sleep,
}) async {
  final sw = Stopwatch()..start();
  final timestamp = DateTime.now().toIso8601String();
  final helper = account.helperAuth;
  final delay = sleep ?? Future<void>.delayed;

  if (helper == null || !helper.isValid) {
    return StepExecutionResult(
      stepId: stepId,
      stepName: stepName,
      activityId: activityId,
      activityName: activityName,
      outcome: StepOutcome.notQualified,
      retCode: 'NO_HELPER_TOKEN',
      message: '尚未配置 DNF 助手凭据（userId / token），请先在「账号」页点击「QQ 一码双登」',
      rewards: const [],
      rawPreview: 'missing helperAuth.userId or helperAuth.token',
      durationMs: sw.elapsedMilliseconds,
      timestamp: timestamp,
    );
  }

  final uin = normalizeHelperUin(helper.uin ?? account.uin);
  final userId = helper.userId.trim();
  final token = helper.token.trim();
  final subGameId = config.gameId.trim().isNotEmpty
      ? config.gameId.trim()
      : (helper.cGameId.isNotEmpty ? helper.cGameId : kChronicleSubGameId);
  final cGameId =
      config.cGameId.trim().isNotEmpty ? config.cGameId.trim() : kChronicleGameId;
  var areaId = account.areaId.trim();
  var roleId = account.roleId.trim();
  if (roleId.isEmpty && helper.uniqueRoleId.trim().isNotEmpty) {
    roleId = helper.uniqueRoleId.trim();
  }

  final verifyHeader = buildHelperClsqVerifyHeader(token, uin, userId);
  final referer = (config.referer?.trim().isNotEmpty ?? false)
      ? config.referer!.trim()
      : kDzhuReferer;
  final origin = extractOrigin(config.baseUrl, fallback: 'https://dzhu.qq.com');

  final nativeApi = HelperNativeApiClient(
    fetcher: fetcher,
    userId: userId,
    token: token,
    uin: uin,
    accountId: account.id,
    cGameId: cGameId,
    subGameId: subGameId,
    gameId: subGameId,
  );

  Future<Map<String, dynamic>> nativePost(
    String subPath, [
    Map<String, String> extra = const {},
  ]) =>
      nativeApi.post(subPath, extra, true);

  // Fallback: resolve roleId / areaId from DNF Helper mainroles when user hasn't saved default role.
  if (roleId.isEmpty || areaId.isEmpty) {
    try {
      final roleRes = await nativePost('/game/mainroles');
      final data = roleRes['data'];
      if (data is List && data.isNotEmpty) {
        Map<dynamic, dynamic>? chosen;
        for (final item in data.whereType<Map<dynamic, dynamic>>()) {
          if (parseDynamicInt(item['isMainRole']) == 1) {
            chosen = item;
            break;
          }
        }
        chosen ??= data.whereType<Map<dynamic, dynamic>>().firstOrNull;
        if (chosen != null) {
          if (roleId.isEmpty) {
            roleId = (chosen['roleId'] ??
                    chosen['sRoleId'] ??
                    chosen['uniqueRoleId'] ??
                    '')
                .toString()
                .trim();
          }
          if (areaId.isEmpty) {
            areaId = (chosen['serverId'] ??
                    chosen['areaId'] ??
                    chosen['sPartition'] ??
                    '')
                .toString()
                .trim();
          }
        }
      }
    } catch (_) {}
  }

  Future<Map<String, dynamic>> actPost(
    String actionKey, [
    Map<String, String> extra = const {},
  ]) async {
    final action = config.resolveAction(actionKey);
    final sep = config.baseUrl.contains('?') ? '&' : '?';
    final url = '${config.baseUrl}${sep}r=${config.routePrefix}/$action';
    final templateVars = <String, String>{
      'uin': uin,
      'userId': userId,
      'area': areaId,
      'areaId': areaId,
      'roleId': roleId,
      'activityId': config.activityId,
      'timestamp': DateTime.now().millisecondsSinceEpoch.toString(),
    };
    final payload = <String, String>{
      'gameId': subGameId,
      'cCurrentGameId': subGameId,
      'cGameId': cGameId,
      'userId': userId,
      'token': token,
      'cClientVersionCode': kChronicleVersionCode,
      'activityId': config.activityId,
      'source': config.source,
      if (areaId.isNotEmpty) 'areaId': areaId,
      if (areaId.isNotEmpty) 'serverId': areaId,
      if (roleId.isNotEmpty) 'originalRoleId': roleId,
      if (config.extraParams != null)
        for (final e in config.extraParams!.entries)
          e.key: interpolateTemplate(e.value, templateVars),
      ...extra,
    };
    final res = await fetcher(
      url,
      method: 'POST',
      headers: {
        'Clsq-Verify': verifyHeader,
        'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
        'Referer': referer,
        'Origin': origin,
        'User-Agent': kChronicleWebViewUa,
      },
      body: encodeFormParams(payload, skipEmpty: true),
      followRedirects: true,
    );
    return decodeJsonObjectOrError(res.textUtf8(), includeResult: true);
  }

  Future<String?> fetchLikeableMomentId() async {
    final endpoints = <({String ep, Map<String, String> ex})>[
      if (config.topicId?.trim().isNotEmpty == true)
        (
          ep: '/moment/topicmoments',
          ex: {
            'topicId': config.topicId!.trim(),
            'id': config.topicId!.trim(),
            'page': '1',
            'pageSize': '10',
          },
        ),
      (ep: '/moment/getlastmoment', ex: {'page': '1', 'pageSize': '10', 'num': '10'}),
      (ep: '/moment/cirrecomoments', ex: {'page': '1', 'pageSize': '10', 'num': '10'}),
      (ep: '/moment/home', ex: {'page': '1', 'pageSize': '10', 'num': '10', 'type': '0'}),
    ];
    for (final item in endpoints) {
      try {
        final feed = await nativePost(item.ep, item.ex);
        final id = extractMomentIdFromPayload(feed);
        if (id != null) return id;
      } catch (_) {}
    }
    return null;
  }

  bool isAuthExpiredResp(Map<String, dynamic> resp) =>
      parseDynamicInt(resp['returnCode']) == -30003;

  bool isOkResp(Map<String, dynamic> resp) =>
      parseDynamicInt(resp['returnCode']) == 0 &&
      (parseDynamicInt(resp['result']) == null || parseDynamicInt(resp['result']) == 0);

  StepExecutionResult buildAuthExpiredResult(Map<String, dynamic> resp) {
    final raw = jsonEncode(resp);
    return StepExecutionResult(
      stepId: stepId,
      stepName: stepName,
      activityId: activityId,
      activityName: activityName,
      outcome: StepOutcome.authExpired,
      retCode: '-30003',
      message: 'DNF 助手登录态失效（token 过期或已在手机/模拟器另行登录），请在账号页点击「QQ 一码双登」刷新',
      rewards: const [],
      rawPreview: raw.length > 260 ? raw.substring(0, 260) : raw,
      durationMs: sw.elapsedMilliseconds,
      timestamp: timestamp,
    );
  }

  final rewards = <String>[];
  var tasksCompleted = 0;
  var tasksClaimed = 0;
  var drawsDone = 0;
  var totalStoneGained = 0;
  var cumClaimed = 0;
  var exchangedCount = 0;
  String? exchangeNote;

  try {
    var infoResp = await actPost('getInfo');
    if (isAuthExpiredResp(infoResp)) return buildAuthExpiredResult(infoResp);
    if (!isOkResp(infoResp) || infoResp['data'] is! Map) {
      final msg =
          (infoResp['returnMsg'] ?? infoResp['msg'] ?? '获取活动信息失败').toString();
      return StepExecutionResult(
        stepId: stepId,
        stepName: stepName,
        activityId: activityId,
        activityName: activityName,
        outcome: StepOutcome.error,
        retCode: infoResp['returnCode']?.toString(),
        message: msg,
        rewards: const [],
        rawPreview: jsonEncode(infoResp),
        durationMs: sw.elapsedMilliseconds,
        timestamp: timestamp,
      );
    }

    Map<String, dynamic> info =
        Map<String, dynamic>.from(infoResp['data'] as Map);
    var stone =
        _readFirstInt(info, config.currencyField, _defaultCurrencyKeys) ?? 0;
    var remainTimes =
        _readFirstInt(info, config.remainTimesField, _defaultRemainTimesKeys) ??
            0;
    var usedTimes = parseDynamicInt(info['usedTimes']) ?? 0;
    final directTaskTypes = config.directCompleteTaskTypes != null
        ? config.directCompleteTaskTypes!.map((e) => e.toLowerCase()).toSet()
        : _defaultDirectTaskTypes;
    onSubLog?.call(
      RunLogLevel.info,
      '初始状态：${config.currencyName}=$stone，剩余抽奖次数=$remainTimes，累计消耗=$usedTimes',
    );

    Future<bool> refreshInfo() async {
      final next = await actPost('getInfo');
      if (isAuthExpiredResp(next)) return false;
      if (isOkResp(next) && next['data'] is Map) {
        info = Map<String, dynamic>.from(next['data'] as Map);
        stone =
            _readFirstInt(info, config.currencyField, _defaultCurrencyKeys) ??
                stone;
        remainTimes = _readFirstInt(
              info,
              config.remainTimesField,
              _defaultRemainTimesKeys,
            ) ??
            remainTimes;
        usedTimes = parseDynamicInt(info['usedTimes']) ?? usedTimes;
      }
      return true;
    }

    // 1. Complete and claim daily/weekly tasks
    if (config.completeTasks) {
      final rawTasks = info['taskList'];
      final tasks = rawTasks is List
          ? rawTasks
              .whereType<Map<dynamic, dynamic>>()
              .map(Map<String, dynamic>.from)
              .toList()
          : const <Map<String, dynamic>>[];

      var triggeredAny = false;
      for (final task in tasks) {
        final status = parseDynamicInt(task['status']) ?? 0;
        if (status != 0) continue;
        final tId = (task['id'] ?? '').toString().trim();
        final tType = (task['type'] ?? '').toString().trim();
        final tTypeLower = tType.toLowerCase();
        final tTitle = (task['title'] ?? tId).toString().trim();

        if (directTaskTypes.contains(tTypeLower) ||
            (config.shareTaskFallbackId?.isNotEmpty == true &&
                tId == config.shareTaskFallbackId)) {
          final targetId =
              tId.isNotEmpty ? tId : (config.shareTaskFallbackId ?? '');
          final res = await actPost(
            'taskComplete',
            {if (targetId.isNotEmpty) 'taskId': targetId},
          );
          if (isAuthExpiredResp(res)) return buildAuthExpiredResult(res);
          if (isOkResp(res)) {
            tasksCompleted++;
            triggeredAny = true;
            onSubLog?.call(RunLogLevel.info, '已完成分享任务【$tTitle】');
          } else {
            onSubLog?.call(
              RunLogLevel.info,
              '上报分享任务【$tTitle】返回：${res['returnMsg'] ?? res['returnCode']}',
            );
          }
          await delay(const Duration(milliseconds: 350));
        } else if (tType == 'dz_view' || tType == 'click_jump') {
          final momentId = await fetchLikeableMomentId();
          if (momentId != null) {
            await nativePost('/moment/detail', {'momentId': momentId});
            final likeRes = await nativePost('/moment/like', {
              'momentId': momentId,
              if (roleId.isNotEmpty) 'roleId': roleId,
              'type': '1',
            });
            triggeredAny = true;
            onSubLog?.call(
              RunLogLevel.info,
              '执行任务【$tTitle】动态点赞 (momentId=$momentId) => ret=${likeRes['returnCode'] ?? likeRes['result'] ?? 'ok'}',
            );
            await delay(const Duration(milliseconds: 500));
          }
          // Check if the backend also accepts direct taskComplete for non-auto tasks.
          if (!await refreshInfo()) {
            return buildAuthExpiredResult(const {'returnCode': -30003});
          }
          final updatedTasks = info['taskList'] is List
              ? (info['taskList'] as List)
                  .whereType<Map<dynamic, dynamic>>()
                  .toList()
              : const <Map<dynamic, dynamic>>[];
          final refreshedTask = updatedTasks
              .where((t) => (t['id'] ?? '').toString() == tId)
              .firstOrNull;
          final refreshedStatus = parseDynamicInt(refreshedTask?['status']) ?? 0;
          if (refreshedStatus == 1) {
            tasksCompleted++;
          } else if (refreshedStatus == 0 && tId.isNotEmpty) {
            final fallbackRes = await actPost('taskComplete', {'taskId': tId});
            if (isAuthExpiredResp(fallbackRes)) {
              return buildAuthExpiredResult(fallbackRes);
            }
            if (isOkResp(fallbackRes)) {
              tasksCompleted++;
              triggeredAny = true;
            }
          }
        }
      }

      if (triggeredAny) {
        if (!await refreshInfo()) {
          return buildAuthExpiredResult(const {'returnCode': -30003});
        }
      }

      final claimableTasks = info['taskList'] is List
          ? (info['taskList'] as List)
              .whereType<Map<dynamic, dynamic>>()
              .map(Map<String, dynamic>.from)
              .where((t) => parseDynamicInt(t['status']) == 1)
              .toList()
          : const <Map<String, dynamic>>[];

      for (final task in claimableTasks) {
        final tId = (task['id'] ?? '').toString().trim();
        final tTitle = (task['title'] ?? tId).toString().trim();
        if (tId.isEmpty) continue;
        final pickRes = await actPost('pickUpTaskReward', {'taskId': tId});
        if (isAuthExpiredResp(pickRes)) return buildAuthExpiredResult(pickRes);
        if (isOkResp(pickRes)) {
          tasksClaimed++;
          final rewardText = _formatRewardList(
            pickRes['data'] is Map ? (pickRes['data'] as Map)['rewardList'] : null,
          );
          onSubLog?.call(
            RunLogLevel.success,
            '领取任务【$tTitle】成功${rewardText.isNotEmpty ? '：$rewardText' : ''}',
          );
        } else {
          onSubLog?.call(
            RunLogLevel.info,
            '领取任务【$tTitle】未成功：${pickRes['returnMsg'] ?? pickRes['returnCode']}',
          );
        }
        await delay(const Duration(milliseconds: 350));
      }

      if (tasksClaimed > 0) {
        if (!await refreshInfo()) {
          return buildAuthExpiredResult(const {'returnCode': -30003});
        }
      }
    }

    // 2. Quick Draw loop (快速抽奖，不进入挑战)
    if (config.doLottery && remainTimes > 0) {
      final cap = config.maxLotteryDraws > 0 ? config.maxLotteryDraws : 50;
      while (remainTimes > 0 && drawsDone < cap) {
        final beforeStone = stone;
        final drawRes = await actPost('lottery');
        if (isAuthExpiredResp(drawRes)) return buildAuthExpiredResult(drawRes);
        if (!isOkResp(drawRes)) {
          onSubLog?.call(
            RunLogLevel.warn,
            '快速抽奖停止：${drawRes['returnMsg'] ?? drawRes['returnCode']}',
          );
          break;
        }
        drawsDone++;
        final data = drawRes['data'] is Map
            ? Map<String, dynamic>.from(drawRes['data'] as Map)
            : const <String, dynamic>{};
        final nextStone =
            _readFirstInt(data, config.currencyField, _defaultCurrencyKeys);
        final gained = parseDynamicInt(data['addStone']) ??
            parseDynamicInt(data['gainStone']) ??
            parseDynamicInt(data['addPoint']) ??
            (nextStone != null ? nextStone - beforeStone : 0);
        if (nextStone != null) {
          stone = nextStone;
        } else if (gained > 0) {
          stone += gained;
        }
        if (gained > 0) totalStoneGained += gained;
        final nextRemain = _readFirstInt(
          data,
          config.remainTimesField,
          _defaultRemainTimesKeys,
        );
        remainTimes = nextRemain ?? (remainTimes - 1);
        onSubLog?.call(
          RunLogLevel.success,
          '快速抽奖 #$drawsDone：${gained > 0 ? '+$gained ${config.currencyName}，' : ''}当前 ${config.currencyName}=$stone，剩余次数=$remainTimes',
        );
        if (remainTimes > 0 && drawsDone < cap) {
          await delay(const Duration(milliseconds: 450));
        }
      }
      if (!await refreshInfo()) {
        return buildAuthExpiredResult(const {'returnCode': -30003});
      }
    }

    // 3. Cumulative rewards (鉴宝四重礼)
    if (config.claimCumRewards) {
      final cumList = info['cumRewardList'] is List
          ? (info['cumRewardList'] as List)
              .whereType<Map<dynamic, dynamic>>()
              .map(Map<String, dynamic>.from)
              .where((c) => parseDynamicInt(c['status']) == 1)
              .toList()
          : const <Map<String, dynamic>>[];

      for (final item in cumList) {
        final rId = (item['id'] ?? '').toString().trim();
        final label = _formatRewardList(item['rewardList']);
        final pickRes = await actPost(
          'pickUpCumReward',
          {if (rId.isNotEmpty) 'rewardId': rId},
        );
        if (isAuthExpiredResp(pickRes)) return buildAuthExpiredResult(pickRes);
        if (isOkResp(pickRes)) {
          cumClaimed++;
          final rewardName = label.isNotEmpty ? label : '累计奖励#$rId';
          rewards.add(rewardName);
          onSubLog?.call(RunLogLevel.success, '领取累计奖励：$rewardName');
        }
        await delay(const Duration(milliseconds: 350));
      }
      if (cumClaimed > 0) {
        if (!await refreshInfo()) {
          return buildAuthExpiredResult(const {'returnCode': -30003});
        }
      }
    }

    // 4. Strict Truncated Priority Exchange (截断式优先级兑换)
    if (config.autoExchange) {
      final userPrefs = account.exchangePriorities[activityId];
      final orderedCatalog =
          resolveOrderedExchangeCatalog(config.exchangeCatalog, userPrefs);
      final enabledPrefs = orderedCatalog.where((e) => e.enabled).toList();

      List<Map<String, dynamic>> getLiveExchangeList() {
        final raw = info['exchangeList'];
        return raw is List
            ? raw
                .whereType<Map<dynamic, dynamic>>()
                .map(Map<String, dynamic>.from)
                .toList()
            : const [];
      }

      if (enabledPrefs.isNotEmpty) {
        priorityLoop:
        for (final pref in enabledPrefs) {
          var liveItems = getLiveExchangeList();
          final initialLive = _findMatchingExchangeItem(pref, liveItems);
          if (initialLive == null) {
            onSubLog?.call(
              RunLogLevel.info,
              '优先级【${pref.label}】未在当前商店列表中找到，检查下一顺位',
            );
            continue;
          }
          var live = initialLive;

          final liveId = (live['id'] ?? '').toString().trim();
          final liveName = _formatRewardList(live['rewardList']).isNotEmpty
              ? _formatRewardList(live['rewardList'])
              : pref.label;

          bool isSoldOut(Map<String, dynamic> it) =>
              parseDynamicBool(it['totalLimitReached']);
          bool isUserMaxed(Map<String, dynamic> it) {
            if (parseDynamicBool(it['userLimitReached'])) return true;
            final ul = parseDynamicInt(it['userLimit']) ?? 0;
            final picked = parseDynamicInt(it['userPickedCount']) ?? 0;
            return ul > 0 && picked >= ul;
          }

          if (isSoldOut(live)) {
            onSubLog?.call(
              RunLogLevel.info,
              '优先级【$liveName】已全服售罄，顺延下一优先目标',
            );
            continue;
          }
          if (isUserMaxed(live)) {
            onSubLog?.call(
              RunLogLevel.info,
              '优先级【$liveName】已达个人兑换上限，顺延下一优先目标',
            );
            continue;
          }

          var safety = 0;
          while (safety < 20) {
            safety++;
            if (isSoldOut(live)) {
              onSubLog?.call(
                RunLogLevel.info,
                '优先级【$liveName】已全服售罄，顺延下一优先目标',
              );
              break;
            }
            if (isUserMaxed(live)) {
              onSubLog?.call(
                RunLogLevel.info,
                '优先级【$liveName】已全部兑满，顺延下一优先目标',
              );
              break;
            }

            final point = parseDynamicInt(live['point']) ?? 0;
            final canRedeem = live['canRedeem'] == null
                ? (stone >= point)
                : parseDynamicBool(live['canRedeem']);

            if (stone < point) {
              final short = point - stone;
              final msg =
                  '优先目标【$liveName】需 $point ${config.currencyName}（当前 $stone，差 $short），${config.truncateExchange ? '按截断规则暂停后续兑换' : '跳过'}';
              exchangeNote = msg;
              onSubLog?.call(RunLogLevel.info, msg);
              if (config.truncateExchange) break priorityLoop;
              break;
            }

            if (!canRedeem) {
              final msg =
                  '优先目标【$liveName】当前暂不可兑，${config.truncateExchange ? '按截断规则暂停后续兑换' : '跳过'}';
              exchangeNote = msg;
              onSubLog?.call(RunLogLevel.info, msg);
              if (config.truncateExchange) break priorityLoop;
              break;
            }

            final exRes = await actPost('exchange', {'rewardId': liveId});
            if (isAuthExpiredResp(exRes)) return buildAuthExpiredResult(exRes);
            if (!isOkResp(exRes)) {
              final errMsg =
                  (exRes['returnMsg'] ?? exRes['msg'] ?? '兑换失败').toString();
              onSubLog?.call(RunLogLevel.warn, '兑换【$liveName】失败：$errMsg');
              if (!await refreshInfo()) {
                return buildAuthExpiredResult(const {'returnCode': -30003});
              }
              liveItems = getLiveExchangeList();
              final refreshed = _findMatchingExchangeItem(pref, liveItems);
              if (refreshed != null &&
                  (isSoldOut(refreshed) || isUserMaxed(refreshed))) {
                break;
              }
              if (config.truncateExchange) break priorityLoop;
              break;
            }

            exchangedCount++;
            final redeemedText = _formatRewardList(
              exRes['data'] is Map ? (exRes['data'] as Map)['rewardList'] : null,
            );
            final displayReward =
                redeemedText.isNotEmpty ? redeemedText : liveName;
            rewards.add(displayReward);
            onSubLog?.call(
              RunLogLevel.success,
              '兑换成功：$displayReward（消耗 $point ${config.currencyName}）',
            );

            await delay(const Duration(milliseconds: 450));
            if (!await refreshInfo()) {
              return buildAuthExpiredResult(const {'returnCode': -30003});
            }
            liveItems = getLiveExchangeList();
            final refreshed = _findMatchingExchangeItem(pref, liveItems);
            if (refreshed == null) break;
            live = refreshed;
          }
        }
      }
    }

    final didAction = tasksCompleted > 0 ||
        tasksClaimed > 0 ||
        drawsDone > 0 ||
        cumClaimed > 0 ||
        exchangedCount > 0;
    final summaryParts = <String>[
      if (tasksClaimed > 0) '领任务 $tasksClaimed 项',
      if (drawsDone > 0)
        '快速抽奖 $drawsDone 次${totalStoneGained > 0 ? '(+$totalStoneGained${config.currencyName})' : ''}',
      if (cumClaimed > 0) '领累计礼 $cumClaimed 项',
      if (exchangedCount > 0) '兑换 $exchangedCount 件',
      '当前${config.currencyName}=$stone',
      if (exchangeNote != null && exchangedCount == 0) exchangeNote,
    ];

    return StepExecutionResult(
      stepId: stepId,
      stepName: stepName,
      activityId: activityId,
      activityName: activityName,
      outcome: didAction ? StepOutcome.success : StepOutcome.alreadyClaimed,
      retCode: '0',
      message: summaryParts.isEmpty
          ? '今日任务与抽奖均已完成'
          : summaryParts.join(' · '),
      rewards: rewards,
      rawPreview:
          'stone=$stone, remainTimes=$remainTimes, usedTimes=$usedTimes, draws=$drawsDone, exchanged=$exchangedCount',
      durationMs: sw.elapsedMilliseconds,
      timestamp: timestamp,
    );
  } catch (e) {
    return StepExecutionResult(
      stepId: stepId,
      stepName: stepName,
      activityId: activityId,
      activityName: activityName,
      outcome: StepOutcome.error,
      retCode: null,
      message: '助手活动执行异常：$e',
      rewards: rewards,
      rawPreview: e.toString(),
      durationMs: sw.elapsedMilliseconds,
      timestamp: timestamp,
    );
  }
}
