enum StepKind {
  ams,
  ide,
  ideBind,
  ceiba,
  chronicle,
  helperAct,
  http;

  String get wireValue => switch (this) {
        StepKind.ams => 'ams',
        StepKind.ide => 'ide',
        StepKind.ideBind => 'ide_bind',
        StepKind.ceiba => 'ceiba',
        StepKind.chronicle => 'chronicle',
        StepKind.helperAct => 'helper_act',
        StepKind.http => 'http',
      };

  String get displayLabel => switch (this) {
        StepKind.ams => 'AMS',
        StepKind.ide => 'IDE',
        StepKind.ideBind => '自动绑角',
        StepKind.ceiba => '心悦',
        StepKind.chronicle => '编年4.0',
        StepKind.helperAct => '助手活动',
        StepKind.http => 'HTTP',
      };

  static StepKind? tryFromWire(String raw) => switch (raw.trim().toLowerCase()) {
        'ams' => StepKind.ams,
        'ide' => StepKind.ide,
        'ide_bind' || 'idebind' => StepKind.ideBind,
        'ceiba' => StepKind.ceiba,
        'chronicle' => StepKind.chronicle,
        'helper_act' || 'helperact' => StepKind.helperAct,
        'http' => StepKind.http,
        _ => null,
      };

  static StepKind fromWire(String raw) => tryFromWire(raw) ?? StepKind.http;

  bool get usesHelperAuth =>
      this == StepKind.chronicle || this == StepKind.helperAct;
}

const String kLegacyDaojuActivityId = 'live-dnf-daoju-judou';
const Object _unset = Object();

bool isLegacyDaojuStep(ActivityConfig activity, ActivityStep step) =>
    activity.id == kLegacyDaojuActivityId ||
    (step.kind == StepKind.ams &&
        step.ams?.sServiceType.toLowerCase() == 'djc');

Map<String, dynamic> _asStringMap(Map<dynamic, dynamic> raw) {
  if (raw is Map<String, dynamic>) return raw;
  return <String, dynamic>{
    for (final entry in raw.entries) entry.key.toString(): entry.value,
  };
}

Map<String, dynamic>? _asStringMapOrNull(Object? raw) =>
    raw is Map ? _asStringMap(raw) : null;

Iterable<Map<String, dynamic>> _iterStringMaps(Iterable<dynamic> items) sync* {
  for (final item in items) {
    if (item is Map) yield _asStringMap(item);
  }
}

dynamic _normalizeJsonNode(dynamic node) {
  if (node is Map) {
    return <String, dynamic>{
      for (final entry in node.entries)
        entry.key.toString(): _normalizeJsonNode(entry.value),
    };
  }
  if (node is List) {
    return <dynamic>[for (final item in node) _normalizeJsonNode(item)];
  }
  return node;
}

int? _readFiniteInt(Object? raw) {
  if (raw is int && raw.isFinite) return raw;
  if (raw is num && raw.isFinite) return raw.toInt();
  return null;
}

bool _isFiniteInt(Object? value) => value is int && value.isFinite;

Map<String, String>? _readStringMap(dynamic raw) {
  if (raw is! Map) return null;
  final out = <String, String>{};
  for (final entry in raw.entries) {
    out[entry.key.toString()] = entry.value?.toString() ?? '';
  }
  return out.isEmpty ? null : out;
}

class AmsStepConfig {
  const AmsStepConfig({
    this.endpoint,
    required this.sServiceType,
    required this.iActivityId,
    required this.iFlowId,
    this.referer,
    this.queryParams,
    this.extraParams,
  });

  final String? endpoint;
  final String sServiceType;
  final String iActivityId;
  final String iFlowId;
  final String? referer;
  final Map<String, String>? queryParams;
  final Map<String, String>? extraParams;

  AmsStepConfig copyWith({
    Object? endpoint = _unset,
    String? sServiceType,
    String? iActivityId,
    String? iFlowId,
    Object? referer = _unset,
    Object? queryParams = _unset,
    Object? extraParams = _unset,
  }) =>
      AmsStepConfig(
        endpoint:
            identical(endpoint, _unset) ? this.endpoint : endpoint as String?,
        sServiceType: sServiceType ?? this.sServiceType,
        iActivityId: iActivityId ?? this.iActivityId,
        iFlowId: iFlowId ?? this.iFlowId,
        referer: identical(referer, _unset) ? this.referer : referer as String?,
        queryParams: identical(queryParams, _unset)
            ? this.queryParams
            : queryParams as Map<String, String>?,
        extraParams: identical(extraParams, _unset)
            ? this.extraParams
            : extraParams as Map<String, String>?,
      );

  Map<String, dynamic> toJson() => {
        if (endpoint != null && endpoint!.isNotEmpty) 'endpoint': endpoint,
        'sServiceType': sServiceType,
        'iActivityId': iActivityId,
        'iFlowId': iFlowId,
        if (referer != null && referer!.isNotEmpty) 'referer': referer,
        if (queryParams != null && queryParams!.isNotEmpty)
          'queryParams': queryParams,
        if (extraParams != null && extraParams!.isNotEmpty)
          'extraParams': extraParams,
      };

  factory AmsStepConfig.fromJson(Map<dynamic, dynamic> rawJson) {
    final json = _asStringMap(rawJson);
    return AmsStepConfig(
      endpoint: json['endpoint']?.toString(),
      sServiceType: (json['sServiceType'] ?? 'dnf').toString(),
      iActivityId: (json['iActivityId'] ?? '').toString(),
      iFlowId: (json['iFlowId'] ?? '').toString(),
      referer: json['referer']?.toString(),
      queryParams: _readStringMap(json['queryParams']),
      extraParams: _readStringMap(json['extraParams']),
    );
  }
}

class IdeStepConfig {
  const IdeStepConfig({
    this.endpoint,
    required this.iChartId,
    this.iSubChartId,
    required this.sIdeToken,
    this.referer,
    this.easUrl,
    this.queryParams,
    this.extraParams,
  });

  final String? endpoint;
  final String iChartId;
  final String? iSubChartId;
  final String sIdeToken;
  final String? referer;
  final String? easUrl;
  final Map<String, String>? queryParams;
  final Map<String, String>? extraParams;

  IdeStepConfig copyWith({
    Object? endpoint = _unset,
    String? iChartId,
    Object? iSubChartId = _unset,
    String? sIdeToken,
    Object? referer = _unset,
    Object? easUrl = _unset,
    Object? queryParams = _unset,
    Object? extraParams = _unset,
  }) =>
      IdeStepConfig(
        endpoint:
            identical(endpoint, _unset) ? this.endpoint : endpoint as String?,
        iChartId: iChartId ?? this.iChartId,
        iSubChartId: identical(iSubChartId, _unset)
            ? this.iSubChartId
            : iSubChartId as String?,
        sIdeToken: sIdeToken ?? this.sIdeToken,
        referer: identical(referer, _unset) ? this.referer : referer as String?,
        easUrl: identical(easUrl, _unset) ? this.easUrl : easUrl as String?,
        queryParams: identical(queryParams, _unset)
            ? this.queryParams
            : queryParams as Map<String, String>?,
        extraParams: identical(extraParams, _unset)
            ? this.extraParams
            : extraParams as Map<String, String>?,
      );

  Map<String, dynamic> toJson() => {
        if (endpoint != null && endpoint!.isNotEmpty) 'endpoint': endpoint,
        'iChartId': iChartId,
        if (iSubChartId != null && iSubChartId!.isNotEmpty)
          'iSubChartId': iSubChartId,
        'sIdeToken': sIdeToken,
        if (referer != null && referer!.isNotEmpty) 'referer': referer,
        if (easUrl != null && easUrl!.isNotEmpty) 'easUrl': easUrl,
        if (queryParams != null && queryParams!.isNotEmpty)
          'queryParams': queryParams,
        if (extraParams != null && extraParams!.isNotEmpty)
          'extraParams': extraParams,
      };

  factory IdeStepConfig.fromJson(Map<dynamic, dynamic> rawJson) {
    final json = _asStringMap(rawJson);
    return IdeStepConfig(
      endpoint: json['endpoint']?.toString(),
      iChartId: (json['iChartId'] ?? '').toString(),
      iSubChartId: json['iSubChartId']?.toString(),
      sIdeToken: (json['sIdeToken'] ?? '').toString(),
      referer: json['referer']?.toString(),
      easUrl: json['easUrl']?.toString(),
      queryParams: _readStringMap(json['queryParams']),
      extraParams: _readStringMap(json['extraParams']),
    );
  }
}

class IdeBindStepConfig {
  const IdeBindStepConfig({
    this.endpoint,
    required this.queryChartId,
    required this.queryToken,
    required this.commitChartId,
    required this.commitToken,
    this.referer,
  });

  final String? endpoint;
  final String queryChartId;
  final String queryToken;
  final String commitChartId;
  final String commitToken;
  final String? referer;

  IdeBindStepConfig copyWith({
    Object? endpoint = _unset,
    String? queryChartId,
    String? queryToken,
    String? commitChartId,
    String? commitToken,
    Object? referer = _unset,
  }) =>
      IdeBindStepConfig(
        endpoint:
            identical(endpoint, _unset) ? this.endpoint : endpoint as String?,
        queryChartId: queryChartId ?? this.queryChartId,
        queryToken: queryToken ?? this.queryToken,
        commitChartId: commitChartId ?? this.commitChartId,
        commitToken: commitToken ?? this.commitToken,
        referer: identical(referer, _unset) ? this.referer : referer as String?,
      );

  Map<String, dynamic> toJson() => {
        if (endpoint != null && endpoint!.isNotEmpty) 'endpoint': endpoint,
        'queryChartId': queryChartId,
        'queryToken': queryToken,
        'commitChartId': commitChartId,
        'commitToken': commitToken,
        if (referer != null && referer!.isNotEmpty) 'referer': referer,
      };

  factory IdeBindStepConfig.fromJson(Map<dynamic, dynamic> rawJson) {
    final json = _asStringMap(rawJson);
    return IdeBindStepConfig(
      endpoint: json['endpoint']?.toString(),
      queryChartId: (json['queryChartId'] ?? '').toString(),
      queryToken: (json['queryToken'] ?? '').toString(),
      commitChartId: (json['commitChartId'] ?? '').toString(),
      commitToken: (json['commitToken'] ?? '').toString(),
      referer: json['referer']?.toString(),
    );
  }
}

class CeibaStepConfig {
  const CeibaStepConfig({
    this.endpoint,
    required this.bizId,
    required this.actId,
    required this.flowId,
    this.referer,
    this.extraData,
  });

  final String? endpoint;
  final String bizId;
  final String actId;
  final String flowId;
  final String? referer;
  final Map<String, dynamic>? extraData;

  CeibaStepConfig copyWith({
    Object? endpoint = _unset,
    String? bizId,
    String? actId,
    String? flowId,
    Object? referer = _unset,
    Object? extraData = _unset,
  }) =>
      CeibaStepConfig(
        endpoint:
            identical(endpoint, _unset) ? this.endpoint : endpoint as String?,
        bizId: bizId ?? this.bizId,
        actId: actId ?? this.actId,
        flowId: flowId ?? this.flowId,
        referer: identical(referer, _unset) ? this.referer : referer as String?,
        extraData: identical(extraData, _unset)
            ? this.extraData
            : extraData as Map<String, dynamic>?,
      );

  Map<String, dynamic> toJson() => {
        if (endpoint != null && endpoint!.isNotEmpty) 'endpoint': endpoint,
        'bizId': bizId,
        'actId': actId,
        'flowId': flowId,
        if (referer != null && referer!.isNotEmpty) 'referer': referer,
        if (extraData != null && extraData!.isNotEmpty) 'extraData': extraData,
      };

  factory CeibaStepConfig.fromJson(Map<dynamic, dynamic> rawJson) {
    final json = _asStringMap(rawJson);
    final rawExtra = json['extraData'];
    return CeibaStepConfig(
      endpoint: json['endpoint']?.toString(),
      bizId: (json['bizId'] ?? 'tgclub').toString(),
      actId: (json['actId'] ?? '').toString(),
      flowId: (json['flowId'] ?? '').toString(),
      referer: json['referer']?.toString(),
      extraData: rawExtra is Map
          ? _normalizeJsonNode(rawExtra) as Map<String, dynamic>
          : null,
    );
  }
}

class ChronicleStepConfig {
  const ChronicleStepConfig({
    this.reportBehaviors = true,
    this.claimTasks = true,
    this.claimSign = true,
    this.claimLevelRewards = true,
  });

  final bool reportBehaviors;
  final bool claimTasks;
  final bool claimSign;
  final bool claimLevelRewards;

  ChronicleStepConfig copyWith({
    bool? reportBehaviors,
    bool? claimTasks,
    bool? claimSign,
    bool? claimLevelRewards,
  }) =>
      ChronicleStepConfig(
        reportBehaviors: reportBehaviors ?? this.reportBehaviors,
        claimTasks: claimTasks ?? this.claimTasks,
        claimSign: claimSign ?? this.claimSign,
        claimLevelRewards: claimLevelRewards ?? this.claimLevelRewards,
      );

  Map<String, dynamic> toJson() => {
        'reportBehaviors': reportBehaviors,
        'claimTasks': claimTasks,
        'claimSign': claimSign,
        'claimLevelRewards': claimLevelRewards,
      };

  factory ChronicleStepConfig.fromJson(Map<dynamic, dynamic> rawJson) {
    final json = _asStringMap(rawJson);
    return ChronicleStepConfig(
      reportBehaviors: json['reportBehaviors'] != false,
      claimTasks: json['claimTasks'] != false,
      claimSign: json['claimSign'] != false,
      claimLevelRewards: json['claimLevelRewards'] != false,
    );
  }
}

class ExchangePriorityPref {
  const ExchangePriorityPref({
    required this.key,
    this.enabled = true,
  });

  final String key;
  final bool enabled;

  ExchangePriorityPref copyWith({String? key, bool? enabled}) =>
      ExchangePriorityPref(
        key: key ?? this.key,
        enabled: enabled ?? this.enabled,
      );

  Map<String, dynamic> toJson() => {
        'key': key,
        'enabled': enabled,
      };

  factory ExchangePriorityPref.fromJson(Map<dynamic, dynamic> rawJson) {
    final json = _asStringMap(rawJson);
    return ExchangePriorityPref(
      key: (json['key'] ?? '').toString(),
      enabled: json['enabled'] != false,
    );
  }
}

class ExchangePriorityItem {
  const ExchangePriorityItem({
    required this.key,
    required this.label,
    this.matchKeyword = '',
    this.rewardId,
    this.cost,
    this.userLimit,
    this.enabled = true,
  });

  final String key;
  final String label;
  final String matchKeyword;
  final String? rewardId;
  final int? cost;
  final int? userLimit;
  final bool enabled;

  ExchangePriorityItem copyWith({
    String? key,
    String? label,
    String? matchKeyword,
    String? rewardId,
    int? cost,
    int? userLimit,
    bool? enabled,
  }) =>
      ExchangePriorityItem(
        key: key ?? this.key,
        label: label ?? this.label,
        matchKeyword: matchKeyword ?? this.matchKeyword,
        rewardId: rewardId ?? this.rewardId,
        cost: cost ?? this.cost,
        userLimit: userLimit ?? this.userLimit,
        enabled: enabled ?? this.enabled,
      );

  Map<String, dynamic> toJson() => {
        'key': key,
        'label': label,
        if (matchKeyword.isNotEmpty) 'matchKeyword': matchKeyword,
        if (rewardId != null && rewardId!.isNotEmpty) 'rewardId': rewardId,
        if (cost != null) 'cost': cost,
        if (userLimit != null) 'userLimit': userLimit,
        'enabled': enabled,
      };

  factory ExchangePriorityItem.fromJson(Map<dynamic, dynamic> rawJson) {
    final json = _asStringMap(rawJson);
    return ExchangePriorityItem(
      key: (json['key'] ?? '').toString(),
      label: (json['label'] ?? '').toString(),
      matchKeyword: (json['matchKeyword'] ?? '').toString(),
      rewardId: json['rewardId']?.toString(),
      cost: _readFiniteInt(json['cost']),
      userLimit: _readFiniteInt(json['userLimit']),
      enabled: json['enabled'] != false,
    );
  }
}

List<ExchangePriorityItem> resolveOrderedExchangeCatalog(
  List<ExchangePriorityItem> catalog,
  List<ExchangePriorityPref>? prefs,
) {
  if (catalog.isEmpty) return const [];
  if (prefs == null || prefs.isEmpty) return List.unmodifiable(catalog);
  final byKey = {for (final item in catalog) item.key: item};
  final seen = <String>{};
  final ordered = <ExchangePriorityItem>[];
  for (final pref in prefs) {
    final item = byKey[pref.key];
    if (item == null || !seen.add(pref.key)) continue;
    ordered.add(item.copyWith(enabled: pref.enabled));
  }
  for (final item in catalog) {
    if (seen.add(item.key)) ordered.add(item);
  }
  return List.unmodifiable(ordered);
}

List<String>? _readStringList(dynamic raw) {
  if (raw is! List) return null;
  final out = raw
      .map((e) => e?.toString().trim() ?? '')
      .where((s) => s.isNotEmpty)
      .toList(growable: false);
  return out.isEmpty ? null : out;
}

class HelperActStepConfig {
  const HelperActStepConfig({
    this.baseUrl = 'https://dzhu.qq.com/zangyi/activity/act',
    this.routePrefix = 'treasure',
    required this.activityId,
    this.source = 'dz',
    this.gameId = '10014',
    this.cGameId = '1006',
    this.referer,
    this.topicId,
    this.shareTaskFallbackId,
    this.completeTasks = true,
    this.doLottery = true,
    this.maxLotteryDraws = 50,
    this.claimCumRewards = true,
    this.autoExchange = true,
    this.truncateExchange = true,
    this.currencyName = '灵石',
    this.currencyField,
    this.remainTimesField,
    this.extraParams,
    this.actions,
    this.directCompleteTaskTypes,
    this.exchangeCatalog = const [],
  });

  final String baseUrl;
  final String routePrefix;
  final String activityId;
  final String source;
  final String gameId;
  final String cGameId;
  final String? referer;
  final String? topicId;
  final String? shareTaskFallbackId;
  final bool completeTasks;
  final bool doLottery;
  final int maxLotteryDraws;
  final bool claimCumRewards;
  final bool autoExchange;
  final bool truncateExchange;
  final String currencyName;
  final String? currencyField;
  final String? remainTimesField;
  final Map<String, String>? extraParams;
  final Map<String, String>? actions;
  final List<String>? directCompleteTaskTypes;
  final List<ExchangePriorityItem> exchangeCatalog;

  String resolveAction(String key, [String? fallback]) {
    final custom = actions?[key]?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return fallback ?? key;
  }

  HelperActStepConfig copyWith({
    String? baseUrl,
    String? routePrefix,
    String? activityId,
    String? source,
    String? gameId,
    String? cGameId,
    Object? referer = _unset,
    Object? topicId = _unset,
    Object? shareTaskFallbackId = _unset,
    bool? completeTasks,
    bool? doLottery,
    int? maxLotteryDraws,
    bool? claimCumRewards,
    bool? autoExchange,
    bool? truncateExchange,
    String? currencyName,
    Object? currencyField = _unset,
    Object? remainTimesField = _unset,
    Object? extraParams = _unset,
    Object? actions = _unset,
    Object? directCompleteTaskTypes = _unset,
    List<ExchangePriorityItem>? exchangeCatalog,
  }) =>
      HelperActStepConfig(
        baseUrl: baseUrl ?? this.baseUrl,
        routePrefix: routePrefix ?? this.routePrefix,
        activityId: activityId ?? this.activityId,
        source: source ?? this.source,
        gameId: gameId ?? this.gameId,
        cGameId: cGameId ?? this.cGameId,
        referer: identical(referer, _unset) ? this.referer : referer as String?,
        topicId: identical(topicId, _unset) ? this.topicId : topicId as String?,
        shareTaskFallbackId: identical(shareTaskFallbackId, _unset)
            ? this.shareTaskFallbackId
            : shareTaskFallbackId as String?,
        completeTasks: completeTasks ?? this.completeTasks,
        doLottery: doLottery ?? this.doLottery,
        maxLotteryDraws: maxLotteryDraws ?? this.maxLotteryDraws,
        claimCumRewards: claimCumRewards ?? this.claimCumRewards,
        autoExchange: autoExchange ?? this.autoExchange,
        truncateExchange: truncateExchange ?? this.truncateExchange,
        currencyName: currencyName ?? this.currencyName,
        currencyField: identical(currencyField, _unset)
            ? this.currencyField
            : currencyField as String?,
        remainTimesField: identical(remainTimesField, _unset)
            ? this.remainTimesField
            : remainTimesField as String?,
        extraParams: identical(extraParams, _unset)
            ? this.extraParams
            : extraParams as Map<String, String>?,
        actions: identical(actions, _unset)
            ? this.actions
            : actions as Map<String, String>?,
        directCompleteTaskTypes: identical(directCompleteTaskTypes, _unset)
            ? this.directCompleteTaskTypes
            : directCompleteTaskTypes as List<String>?,
        exchangeCatalog: exchangeCatalog ?? this.exchangeCatalog,
      );

  Map<String, dynamic> toJson() => {
        'baseUrl': baseUrl,
        'routePrefix': routePrefix,
        'activityId': activityId,
        'source': source,
        'gameId': gameId,
        'cGameId': cGameId,
        if (referer != null && referer!.isNotEmpty) 'referer': referer,
        if (topicId != null && topicId!.isNotEmpty) 'topicId': topicId,
        if (shareTaskFallbackId != null && shareTaskFallbackId!.isNotEmpty)
          'shareTaskFallbackId': shareTaskFallbackId,
        'completeTasks': completeTasks,
        'doLottery': doLottery,
        'maxLotteryDraws': maxLotteryDraws,
        'claimCumRewards': claimCumRewards,
        'autoExchange': autoExchange,
        'truncateExchange': truncateExchange,
        'currencyName': currencyName,
        if (currencyField != null && currencyField!.isNotEmpty)
          'currencyField': currencyField,
        if (remainTimesField != null && remainTimesField!.isNotEmpty)
          'remainTimesField': remainTimesField,
        if (extraParams != null && extraParams!.isNotEmpty)
          'extraParams': extraParams,
        if (actions != null && actions!.isNotEmpty) 'actions': actions,
        if (directCompleteTaskTypes != null &&
            directCompleteTaskTypes!.isNotEmpty)
          'directCompleteTaskTypes': directCompleteTaskTypes,
        if (exchangeCatalog.isNotEmpty)
          'exchangeCatalog': exchangeCatalog.map((e) => e.toJson()).toList(),
      };

  factory HelperActStepConfig.fromJson(Map<dynamic, dynamic> rawJson) {
    final json = _asStringMap(rawJson);
    final rawCatalog = json['exchangeCatalog'];
    return HelperActStepConfig(
      baseUrl: (json['baseUrl'] ?? 'https://dzhu.qq.com/zangyi/activity/act')
          .toString(),
      routePrefix: (json['routePrefix'] ?? 'treasure').toString(),
      activityId: (json['activityId'] ?? '').toString(),
      source: (json['source'] ?? 'dz').toString(),
      gameId: (json['gameId'] ?? '10014').toString(),
      cGameId: (json['cGameId'] ?? '1006').toString(),
      referer: json['referer']?.toString(),
      topicId: json['topicId']?.toString(),
      shareTaskFallbackId: json['shareTaskFallbackId']?.toString(),
      completeTasks: json['completeTasks'] != false,
      doLottery: json['doLottery'] != false,
      maxLotteryDraws: _readFiniteInt(json['maxLotteryDraws']) ?? 50,
      claimCumRewards: json['claimCumRewards'] != false,
      autoExchange: json['autoExchange'] != false,
      truncateExchange: json['truncateExchange'] != false,
      currencyName: (json['currencyName'] ?? '灵石').toString(),
      currencyField: json['currencyField']?.toString().trim(),
      remainTimesField: json['remainTimesField']?.toString().trim(),
      extraParams: _readStringMap(json['extraParams']),
      actions: _readStringMap(json['actions']),
      directCompleteTaskTypes: _readStringList(json['directCompleteTaskTypes']),
      exchangeCatalog: rawCatalog is List
          ? _iterStringMaps(rawCatalog)
              .map(ExchangePriorityItem.fromJson)
              .where((e) => e.key.isNotEmpty && e.label.isNotEmpty)
              .toList()
          : const [],
    );
  }
}

class HttpStepConfig {
  const HttpStepConfig({
    required this.url,
    this.method = 'POST',
    this.headers,
    this.bodyType = 'none',
    this.bodyMap,
    this.bodyJson,
    this.bodyRaw,
    this.referer,
  });

  final String url;
  final String method;
  final Map<String, String>? headers;
  final String bodyType;
  final Map<String, String>? bodyMap;
  final Object? bodyJson;
  final String? bodyRaw;
  final String? referer;

  HttpStepConfig copyWith({
    String? url,
    String? method,
    Object? headers = _unset,
    String? bodyType,
    Object? bodyMap = _unset,
    Object? bodyJson = _unset,
    Object? bodyRaw = _unset,
    Object? referer = _unset,
  }) =>
      HttpStepConfig(
        url: url ?? this.url,
        method: method ?? this.method,
        headers: identical(headers, _unset)
            ? this.headers
            : headers as Map<String, String>?,
        bodyType: bodyType ?? this.bodyType,
        bodyMap: identical(bodyMap, _unset)
            ? this.bodyMap
            : bodyMap as Map<String, String>?,
        bodyJson: identical(bodyJson, _unset) ? this.bodyJson : bodyJson,
        bodyRaw:
            identical(bodyRaw, _unset) ? this.bodyRaw : bodyRaw as String?,
        referer: identical(referer, _unset) ? this.referer : referer as String?,
      );

  Map<String, dynamic> toJson() => {
        'url': url,
        'method': method,
        if (headers != null && headers!.isNotEmpty) 'headers': headers,
        'bodyType': bodyType,
        if (bodyJson != null)
          'body': bodyJson
        else if (bodyMap != null)
          'body': bodyMap
        else if (bodyRaw != null)
          'body': bodyRaw,
        if (referer != null && referer!.isNotEmpty) 'referer': referer,
      };

  factory HttpStepConfig.fromJson(Map<dynamic, dynamic> rawJson) {
    final json = _asStringMap(rawJson);
    final bodyType = (json['bodyType'] ?? 'none').toString();
    final isJsonBody = bodyType.trim().toLowerCase() == 'json';
    final rawBody = json['body'];
    return HttpStepConfig(
      url: (json['url'] ?? '').toString(),
      method: (json['method'] ?? 'POST').toString().toUpperCase(),
      headers: _readStringMap(json['headers']),
      bodyType: bodyType,
      bodyJson: isJsonBody && (rawBody is Map || rawBody is List)
          ? _normalizeJsonNode(rawBody)
          : null,
      bodyMap: !isJsonBody && rawBody is Map ? _readStringMap(rawBody) : null,
      bodyRaw: rawBody is String ? rawBody : null,
      referer: json['referer']?.toString(),
    );
  }
}

class ActivityStep {
  const ActivityStep({
    required this.id,
    required this.name,
    this.enabled = true,
    required this.kind,
    this.delayMs,
    this.maxRetries,
    this.ams,
    this.ide,
    this.ideBind,
    this.ceiba,
    this.chronicle,
    this.helperAct,
    this.http,
  });

  final String id;
  final String name;
  final bool enabled;
  final StepKind kind;
  final int? delayMs;
  final int? maxRetries;
  final AmsStepConfig? ams;
  final IdeStepConfig? ide;
  final IdeBindStepConfig? ideBind;
  final CeibaStepConfig? ceiba;
  final ChronicleStepConfig? chronicle;
  final HelperActStepConfig? helperAct;
  final HttpStepConfig? http;

  ActivityStep copyWith({
    String? id,
    String? name,
    bool? enabled,
    StepKind? kind,
    int? delayMs,
    int? maxRetries,
    AmsStepConfig? ams,
    IdeStepConfig? ide,
    IdeBindStepConfig? ideBind,
    CeibaStepConfig? ceiba,
    ChronicleStepConfig? chronicle,
    HelperActStepConfig? helperAct,
    HttpStepConfig? http,
  }) {
    return ActivityStep(
      id: id ?? this.id,
      name: name ?? this.name,
      enabled: enabled ?? this.enabled,
      kind: kind ?? this.kind,
      delayMs: delayMs ?? this.delayMs,
      maxRetries: maxRetries ?? this.maxRetries,
      ams: ams ?? this.ams,
      ide: ide ?? this.ide,
      ideBind: ideBind ?? this.ideBind,
      ceiba: ceiba ?? this.ceiba,
      chronicle: chronicle ?? this.chronicle,
      helperAct: helperAct ?? this.helperAct,
      http: http ?? this.http,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'enabled': enabled,
        'kind': kind.wireValue,
        if (delayMs != null) 'delayMs': delayMs,
        if (maxRetries != null) 'maxRetries': maxRetries,
        if (ams != null) 'ams': ams!.toJson(),
        if (ide != null) 'ide': ide!.toJson(),
        if (ideBind != null) 'ideBind': ideBind!.toJson(),
        if (ceiba != null) 'ceiba': ceiba!.toJson(),
        if (chronicle != null) 'chronicle': chronicle!.toJson(),
        if (helperAct != null) 'helperAct': helperAct!.toJson(),
        if (http != null) 'http': http!.toJson(),
      };

  factory ActivityStep.fromJson(Map<dynamic, dynamic> rawJson) {
    final json = _asStringMap(rawJson);
    final amsMap = _asStringMapOrNull(json['ams']);
    final ideMap = _asStringMapOrNull(json['ide']);
    final ideBindMap = _asStringMapOrNull(json['ideBind']);
    final ceibaMap = _asStringMapOrNull(json['ceiba']);
    final chronicleMap = _asStringMapOrNull(json['chronicle']);
    final helperActMap = _asStringMapOrNull(json['helperAct']);
    final httpMap = _asStringMapOrNull(json['http']);
    return ActivityStep(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      enabled: json['enabled'] != false,
      kind: StepKind.fromWire((json['kind'] ?? 'http').toString()),
      delayMs: _readFiniteInt(json['delayMs']),
      maxRetries: _readFiniteInt(json['maxRetries']),
      ams: amsMap != null ? AmsStepConfig.fromJson(amsMap) : null,
      ide: ideMap != null ? IdeStepConfig.fromJson(ideMap) : null,
      ideBind:
          ideBindMap != null ? IdeBindStepConfig.fromJson(ideBindMap) : null,
      ceiba: ceibaMap != null ? CeibaStepConfig.fromJson(ceibaMap) : null,
      chronicle: chronicleMap != null
          ? ChronicleStepConfig.fromJson(chronicleMap)
          : null,
      helperAct: helperActMap != null
          ? HelperActStepConfig.fromJson(helperActMap)
          : null,
      http: httpMap != null ? HttpStepConfig.fromJson(httpMap) : null,
    );
  }
}

const Duration _beijingOffset = Duration(hours: 8);

final RegExp _dateOnlyRe = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})$');
final RegExp _dateTimeRe = RegExp(
  r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})[T ](\d{1,2}):(\d{2})(?::(\d{2})(?:\.(\d{1,6}))?)?(Z|[+-]\d{2}:?\d{2})?$',
  caseSensitive: false,
);
final RegExp _legacyNameExpiryRe = RegExp(
  r'[（(]\s*(?:(\d{4})\s*[-/.年]\s*)?(\d{1,2})\s*[-/.月]\s*(\d{1,2})\s*日?\s*(?:止|截止|结束)\s*[）)]\s*$',
);

String _twoDigits(int n) => n.toString().padLeft(2, '0');

bool _isValidCalendarDate(int year, int month, int day) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return false;
  final probe = DateTime.utc(year, month, day);
  return probe.year == year && probe.month == month && probe.day == day;
}

const int _maxExpiryCacheEntries = 256;
final Map<String, String?> _normalizedExpiryCache = <String, String?>{};
final Map<String, DateTime?> _parsedExpiryUtcCache = <String, DateTime?>{};

/// Normalizes an activity expiration string (`YYYY-MM-DD` or ISO-8601 datetime).
/// Returns `null` when empty, or `null` when unparseable.
String? normalizeActivityExpiresAt(String? raw) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty) return null;
  if (_normalizedExpiryCache.containsKey(text)) {
    return _normalizedExpiryCache[text];
  }

  String? resolved;
  final dateMatch = _dateOnlyRe.firstMatch(text);
  if (dateMatch != null) {
    final year = int.parse(dateMatch.group(1)!);
    final month = int.parse(dateMatch.group(2)!);
    final day = int.parse(dateMatch.group(3)!);
    if (_isValidCalendarDate(year, month, day)) {
      resolved = '$year-${_twoDigits(month)}-${_twoDigits(day)}';
    }
  } else {
    final dtMatch = _dateTimeRe.firstMatch(text);
    if (dtMatch != null) {
      final year = int.parse(dtMatch.group(1)!);
      final month = int.parse(dtMatch.group(2)!);
      final day = int.parse(dtMatch.group(3)!);
      final hour = int.parse(dtMatch.group(4)!);
      final minute = int.parse(dtMatch.group(5)!);
      final second = dtMatch.group(6) != null ? int.parse(dtMatch.group(6)!) : 0;
      if (_isValidCalendarDate(year, month, day) &&
          hour >= 0 &&
          hour <= 23 &&
          minute >= 0 &&
          minute <= 59 &&
          second >= 0 &&
          second <= 59) {
        var tz = dtMatch.group(8);
        if (tz == null || tz.isEmpty) {
          tz = '+08:00';
        } else if (tz.toUpperCase() == 'Z') {
          tz = 'Z';
        } else if (!tz.contains(':')) {
          tz = '${tz.substring(0, 3)}:${tz.substring(3)}';
        }
        final frac = dtMatch.group(7);
        final fracPart = frac != null && frac.isNotEmpty ? '.$frac' : '';
        final candidate =
            '$year-${_twoDigits(month)}-${_twoDigits(day)}T${_twoDigits(hour)}:${_twoDigits(minute)}:${_twoDigits(second)}$fracPart$tz';
        if (DateTime.tryParse(candidate) != null) {
          resolved = candidate;
        }
      }
    }
  }

  if (_normalizedExpiryCache.length >= _maxExpiryCacheEntries) {
    _normalizedExpiryCache.clear();
  }
  _normalizedExpiryCache[text] = resolved;
  return resolved;
}

/// Parses [raw] into the exact UTC instant at which the activity expires.
///
/// Date-only values (`YYYY-MM-DD`) are valid through the end of that Beijing
/// calendar day (`23:59:59.999+08:00`), expiring at `00:00:00+08:00` the next day.
/// Datetime values without timezone offset are interpreted in Beijing time (`UTC+8`).
DateTime? parseActivityExpiryUtc(String? raw) {
  final normalized = normalizeActivityExpiresAt(raw);
  if (normalized == null) return null;
  if (_parsedExpiryUtcCache.containsKey(normalized)) {
    return _parsedExpiryUtcCache[normalized];
  }

  DateTime? resolved;
  final dateMatch = _dateOnlyRe.firstMatch(normalized);
  if (dateMatch != null) {
    final year = int.parse(dateMatch.group(1)!);
    final month = int.parse(dateMatch.group(2)!);
    final day = int.parse(dateMatch.group(3)!);
    resolved = DateTime.utc(year, month, day + 1).subtract(_beijingOffset);
  } else {
    resolved = DateTime.tryParse(normalized)?.toUtc();
  }

  if (_parsedExpiryUtcCache.length >= _maxExpiryCacheEntries) {
    _parsedExpiryUtcCache.clear();
  }
  _parsedExpiryUtcCache[normalized] = resolved;
  return resolved;
}

/// Returns `true` when [expiresAt] represents a valid deadline that has been reached.
bool isActivityExpiredAt(String? expiresAt, DateTime now) {
  final expiry = parseActivityExpiryUtc(expiresAt);
  if (expiry == null) return false;
  return !now.toUtc().isBefore(expiry);
}

/// Infers `YYYY-MM-DD` from legacy activity names such as `活动名 (12.23止)`.
String? inferActivityExpiresAtFromName(
  String name, {
  String? referenceIso,
  DateTime? fallbackNow,
}) {
  final match = _legacyNameExpiryRe.firstMatch(name.trim());
  if (match == null) return null;

  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  int year;
  if (match.group(1) != null) {
    year = int.parse(match.group(1)!);
  } else {
    final ref =
        (referenceIso != null && referenceIso.trim().isNotEmpty
            ? DateTime.tryParse(referenceIso.trim())?.toUtc()
            : null) ??
        (fallbackNow ?? DateTime.now()).toUtc();
    final refBeijing = ref.add(_beijingOffset);
    year = refBeijing.year;
    if (refBeijing.month >= 11 && month <= 2) {
      year += 1;
    } else if (refBeijing.month <= 2 && month >= 11) {
      year -= 1;
    }
  }
  if (!_isValidCalendarDate(year, month, day)) return null;
  return '$year-${_twoDigits(month)}-${_twoDigits(day)}';
}

/// Strips a trailing legacy `(12.23止)` / `(2026.12.23止)` tag from a display title.
String stripExpiryTagFromTitle(String raw) {
  final cleaned = raw.trim().replaceFirst(_legacyNameExpiryRe, '').trim();
  return cleaned.isEmpty ? raw.trim() : cleaned;
}

/// Formats a concise expiry badge (e.g. `今日截止`, `12.27 止`, `12.27 06:00 止`).
({String label, bool isUrgent})? formatActivityExpiryBadge(
  String? expiresAt,
  DateTime now,
) {
  final normalized = normalizeActivityExpiresAt(expiresAt);
  if (normalized == null) return null;

  final beijingNow = now.toUtc().add(_beijingOffset);
  final dateMatch = _dateOnlyRe.firstMatch(normalized);
  if (dateMatch != null) {
    final year = int.parse(dateMatch.group(1)!);
    final month = int.parse(dateMatch.group(2)!);
    final day = int.parse(dateMatch.group(3)!);
    final isToday =
        year == beijingNow.year &&
        month == beijingNow.month &&
        day == beijingNow.day;
    if (isToday) return (label: '今日截止', isUrgent: true);
    final label = year == beijingNow.year
        ? '$month.${_twoDigits(day)} 止'
        : '$year.$month.${_twoDigits(day)} 止';
    return (label: label, isUrgent: false);
  }

  final expiryUtc = parseActivityExpiryUtc(normalized);
  if (expiryUtc == null) return null;
  final expiryBj = expiryUtc.add(_beijingOffset);
  final isToday =
      expiryBj.year == beijingNow.year &&
      expiryBj.month == beijingNow.month &&
      expiryBj.day == beijingNow.day;
  final hhmm = '${_twoDigits(expiryBj.hour)}:${_twoDigits(expiryBj.minute)}';
  if (isToday) return (label: '今日 $hhmm 止', isUrgent: true);
  final prefix = expiryBj.year == beijingNow.year
      ? '${expiryBj.month}.${_twoDigits(expiryBj.day)}'
      : '${expiryBj.year}.${expiryBj.month}.${_twoDigits(expiryBj.day)}';
  return (label: '$prefix $hhmm 止', isUrgent: false);
}

/// Formats a human-readable expiry description for detail sheets and editors.
String formatActivityExpiryDescription(String? expiresAt) {
  final normalized = normalizeActivityExpiresAt(expiresAt);
  if (normalized == null) return '长期有效（不会自动清理）';
  if (_dateOnlyRe.hasMatch(normalized)) {
    return '截止至 $normalized（北京时间当日结束自动清理）';
  }
  final expiryUtc = parseActivityExpiryUtc(normalized);
  if (expiryUtc == null) return '长期有效（不会自动清理）';
  final bj = expiryUtc.add(_beijingOffset);
  final date = '${bj.year}-${_twoDigits(bj.month)}-${_twoDigits(bj.day)}';
  final time = '${_twoDigits(bj.hour)}:${_twoDigits(bj.minute)}';
  return '截止至 $date $time（北京时间到期自动清理）';
}

class ActivityConfig {
  const ActivityConfig({
    required this.id,
    required this.name,
    this.description = '',
    this.category = '官网活动',
    this.url = '',
    this.enabled = true,
    this.isTemplate = false,
    this.expiresAt,
    required this.createdAt,
    required this.updatedAt,
    required this.steps,
  });

  final String id;
  final String name;
  final String description;
  final String category;
  final String url;
  final bool enabled;
  final bool isTemplate;
  final String? expiresAt;
  final String createdAt;
  final String updatedAt;
  final List<ActivityStep> steps;

  int get enabledStepCount => steps.where((s) => s.enabled).length;
  DateTime? get expiryUtc => parseActivityExpiryUtc(expiresAt);
  bool isExpiredAt(DateTime now) => isActivityExpiredAt(expiresAt, now);

  ActivityConfig copyWith({
    String? id,
    String? name,
    String? description,
    String? category,
    String? url,
    bool? enabled,
    bool? isTemplate,
    String? expiresAt,
    bool clearExpiresAt = false,
    String? createdAt,
    String? updatedAt,
    List<ActivityStep>? steps,
  }) {
    return ActivityConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      category: category ?? this.category,
      url: url ?? this.url,
      enabled: enabled ?? this.enabled,
      isTemplate: isTemplate ?? this.isTemplate,
      expiresAt: clearExpiresAt ? null : (expiresAt ?? this.expiresAt),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      steps: steps ?? this.steps,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'category': category,
        'url': url,
        'enabled': enabled,
        if (isTemplate) 'isTemplate': isTemplate,
        if (expiresAt != null && expiresAt!.isNotEmpty) 'expiresAt': expiresAt,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'steps': steps.map((s) => s.toJson()).toList(),
      };

  factory ActivityConfig.fromJson(Map<dynamic, dynamic> rawJson) {
    final json = _asStringMap(rawJson);
    final rawSteps = json['steps'];
    return ActivityConfig(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      category: (json['category'] ?? '官网活动').toString(),
      url: (json['url'] ?? '').toString(),
      enabled: json['enabled'] != false,
      isTemplate: json['isTemplate'] == true,
      expiresAt: normalizeActivityExpiresAt(json['expiresAt']?.toString()),
      createdAt:
          (json['createdAt'] ?? DateTime.now().toIso8601String()).toString(),
      updatedAt:
          (json['updatedAt'] ?? DateTime.now().toIso8601String()).toString(),
      steps: rawSteps is List
          ? _iterStringMaps(rawSteps).map(ActivityStep.fromJson).toList()
          : const [],
    );
  }
}

class DnfPresetPortal {
  const DnfPresetPortal({
    required this.name,
    required this.description,
    required this.url,
    required this.category,
    this.expiresAt,
  });

  final String name;
  final String description;
  final String url;
  final String category;
  final String? expiresAt;

  bool isExpiredAt(DateTime now) => isActivityExpiredAt(expiresAt, now);
}

class CapturedRequest {
  const CapturedRequest({
    required this.id,
    required this.timestamp,
    required this.kind,
    required this.method,
    required this.url,
    required this.referer,
    required this.suggestedName,
    required this.summary,
    this.statusCode,
    this.responsePreview = '',
    required this.stepDraft,
  });

  final String id;
  final String timestamp;
  final StepKind kind;
  final String method;
  final String url;
  final String referer;
  final String suggestedName;
  final String summary;
  final int? statusCode;
  final String responsePreview;
  final ActivityStep stepDraft;
}

/// Validates a raw activity JSON step map and throws [FormatException] with an
/// actionable Chinese diagnostic message when invalid.
void validateActivityStepJson(
  Map<dynamic, dynamic> rawStepInput, {
  required String activityName,
  required int stepIndex,
}) {
  final rawStep = _asStringMap(rawStepInput);
  final stepId = (rawStep['id'] ?? '').toString().trim();
  final stepName = (rawStep['name'] ?? '').toString().trim();
  final label = stepName.isNotEmpty ? '「$stepName」' : '第 ${stepIndex + 1} 步';
  if (stepId.isEmpty || stepName.isEmpty) {
    throw FormatException('活动「$activityName」的$label缺少 id 或 name');
  }

  final rawKind = (rawStep['kind'] ?? '').toString().trim();
  final kind = StepKind.tryFromWire(rawKind);
  if (kind == null) {
    throw FormatException(
      '活动「$activityName」的步骤$label包含未知类型 "$rawKind"',
    );
  }

  final delayMs = rawStep['delayMs'];
  if (delayMs != null && (!_isFiniteInt(delayMs) || (delayMs as int) < 0)) {
    throw FormatException('活动「$activityName」的步骤$label delayMs 必须为非负整数');
  }
  final maxRetries = rawStep['maxRetries'];
  if (maxRetries != null &&
      (!_isFiniteInt(maxRetries) ||
          (maxRetries as int) < 0 ||
          maxRetries > 10)) {
    throw FormatException('活动「$activityName」的步骤$label maxRetries 必须在 0~10 之间');
  }

  String requireField(Map<String, dynamic> cfg, String field, String section) {
    final val = (cfg[field] ?? '').toString().trim();
    if (val.isEmpty) {
      throw FormatException(
        '活动「$activityName」的步骤$label（$section）缺少必填字段 $field',
      );
    }
    return val;
  }

  Map<String, dynamic> requireSection(String key) {
    final section = rawStep[key];
    if (section is! Map) {
      throw FormatException('活动「$activityName」的步骤$label缺少 $key 配置对象');
    }
    return Map<String, dynamic>.from(section);
  }

  switch (kind) {
    case StepKind.ams:
      final cfg = requireSection('ams');
      requireField(cfg, 'iActivityId', 'ams');
      requireField(cfg, 'iFlowId', 'ams');
    case StepKind.ide:
      final cfg = requireSection('ide');
      requireField(cfg, 'iChartId', 'ide');
      requireField(cfg, 'sIdeToken', 'ide');
    case StepKind.ideBind:
      final cfg = requireSection('ideBind');
      requireField(cfg, 'queryChartId', 'ideBind');
      requireField(cfg, 'queryToken', 'ideBind');
      requireField(cfg, 'commitChartId', 'ideBind');
      requireField(cfg, 'commitToken', 'ideBind');
    case StepKind.ceiba:
      final cfg = requireSection('ceiba');
      requireField(cfg, 'actId', 'ceiba');
      requireField(cfg, 'flowId', 'ceiba');
    case StepKind.chronicle:
      final section = rawStep['chronicle'];
      if (section != null && section is! Map) {
        throw FormatException('活动「$activityName」的步骤$label chronicle 配置必须为对象');
      }
    case StepKind.helperAct:
      final cfg = requireSection('helperAct');
      requireField(cfg, 'activityId', 'helperAct');
      final catalog = cfg['exchangeCatalog'];
      if (catalog != null) {
        if (catalog is! List) {
          throw FormatException(
            '活动「$activityName」的步骤$label exchangeCatalog 必须为数组',
          );
        }
        final seenKeys = <String>{};
        for (final entry in catalog) {
          if (entry is! Map) {
            throw FormatException(
              '活动「$activityName」的步骤$label exchangeCatalog 包含非对象项',
            );
          }
          final key = (entry['key'] ?? '').toString().trim();
          final itemLabel = (entry['label'] ?? '').toString().trim();
          if (key.isEmpty || itemLabel.isEmpty) {
            throw FormatException(
              '活动「$activityName」的步骤$label exchangeCatalog 项缺少 key 或 label',
            );
          }
          if (!seenKeys.add(key)) {
            throw FormatException(
              '活动「$activityName」的步骤$label exchangeCatalog 存在重复 key "$key"',
            );
          }
        }
      }
    case StepKind.http:
      final cfg = requireSection('http');
      final url = requireField(cfg, 'url', 'http');
      final uri = Uri.tryParse(url);
      if (uri == null ||
          (uri.scheme != 'http' && uri.scheme != 'https') ||
          uri.host.isEmpty) {
        throw FormatException('活动「$activityName」的步骤$label包含无效的 HTTP URL：$url');
      }
  }
}

/// Validates and parses an activities JSON payload (either `[...]` or
/// `{"activities": [...]}`). Throws [FormatException] when schema checks fail.
List<ActivityConfig> parseAndValidateActivitiesPayload(dynamic decoded) {
  final List<dynamic>? list = decoded is List
      ? decoded
      : (decoded is Map && decoded['activities'] is List
            ? decoded['activities'] as List<dynamic>
            : null);
  if (list == null) {
    throw const FormatException('JSON 格式无效：需要活动数组或包含 activities 字段的对象');
  }

  final seenIds = <String>{};
  final parsed = <ActivityConfig>[];
  for (var i = 0; i < list.length; i++) {
    final raw = list[i];
    if (raw is! Map) {
      throw FormatException('第 ${i + 1} 项不是有效的活动 JSON 对象');
    }
    final map = Map<String, dynamic>.from(raw);
    final id = (map['id'] ?? '').toString().trim();
    final name = (map['name'] ?? '').toString().trim();
    if (id.isEmpty || name.isEmpty) {
      throw FormatException('第 ${i + 1} 项缺少活动 id 或 name');
    }
    if (!seenIds.add(id)) {
      throw FormatException('活动列表中存在重复的活动 ID "$id"');
    }
    final rawExpires = map['expiresAt'];
    if (rawExpires != null && rawExpires.toString().trim().isNotEmpty) {
      if (normalizeActivityExpiresAt(rawExpires.toString()) == null) {
        throw FormatException(
          '活动「$name」的截止时间格式无效：${rawExpires.toString().trim()}',
        );
      }
    }
    final steps = map['steps'];
    if (steps is! List) {
      throw FormatException('活动「$name」缺少 steps 数组');
    }
    for (var sIdx = 0; sIdx < steps.length; sIdx++) {
      final rawStep = steps[sIdx];
      if (rawStep is! Map) {
        throw FormatException('活动「$name」的第 ${sIdx + 1} 步不是有效的 JSON 对象');
      }
      validateActivityStepJson(
        Map<String, dynamic>.from(rawStep),
        activityName: name,
        stepIndex: sIdx,
      );
    }
    parsed.add(ActivityConfig.fromJson(map));
  }

  if (parsed.isEmpty) {
    throw const FormatException('未解析到有效活动配置');
  }
  return parsed;
}
