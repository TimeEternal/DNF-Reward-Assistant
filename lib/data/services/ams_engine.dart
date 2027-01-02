import 'dart:convert';

import '../../domain/models/account_models.dart';
import '../../domain/models/activity_models.dart';
import '../../domain/models/run_models.dart';
import 'chronicle_engine.dart';
import 'direct_http_client.dart';
import 'gtk_utils.dart';
import 'helper_act_engine.dart';
import 'protocol_utils.dart';
import 'response_parser.dart';

abstract class CookieResolver {
  Map<String, String> getCookiesForUrl(String url);
}

typedef RoleQueryProvider = Future<DnfRolesQueryResult> Function(String areaId);

class BuiltRequest {
  const BuiltRequest({
    required this.url,
    required this.method,
    required this.headers,
    this.body,
  });

  final String url;
  final String method;
  final Map<String, String> headers;
  final String? body;
}

/// Shared execution context passed to every registered [ActivityStepHandler].
class StepExecutionContext {
  StepExecutionContext({
    required this.account,
    required this.activity,
    required this.step,
    required this.fetcher,
    required this.cookieResolver,
    required this.stopwatch,
    required this.timestamp,
    this.roleProvider,
    this.onSubLog,
    this.sleep,
  });

  final AccountProfile account;
  final ActivityConfig activity;
  final ActivityStep step;
  final FetcherFn fetcher;
  final CookieResolver cookieResolver;
  final Stopwatch stopwatch;
  final String timestamp;
  final RoleQueryProvider? roleProvider;
  final SubLogCallback? onSubLog;
  final SleepFn? sleep;

  StepExecutionResult result({
    required StepOutcome outcome,
    required String message,
    String? retCode,
    List<String> rewards = const [],
    String rawPreview = '',
  }) {
    return StepExecutionResult(
      stepId: step.id,
      stepName: step.name,
      activityId: activity.id,
      activityName: activity.name,
      outcome: outcome,
      retCode: retCode,
      message: message,
      rewards: rewards,
      rawPreview: rawPreview,
      durationMs: stopwatch.elapsedMilliseconds,
      timestamp: timestamp,
    );
  }
}

typedef ActivityStepHandler =
    Future<StepExecutionResult> Function(StepExecutionContext ctx);
typedef StepRequestBuilder =
    BuiltRequest Function({
      required AccountProfile account,
      required ActivityConfig activity,
      required ActivityStep step,
      required CookieResolver cookieResolver,
    });

final RegExp _leadingZeroOrORe = RegExp(r'^[0o]+', caseSensitive: false);

Map<String, String> _buildTemplateVars(
  AccountProfile account,
  Map<String, String> cookies,
  int? gtk,
) {
  return {
    'uin': account.uin ?? '',
    'area': account.areaId,
    'areaId': account.areaId,
    'areaName': account.areaName,
    'roleId': account.roleId,
    'roleName': account.roleName,
    'skey': cookies['skey'] ?? '',
    'p_skey': cookies['p_skey'] ?? '',
    'openid': cookies['openid'] ?? account.helperAuth?.openid ?? '',
    'access_token':
        cookies['access_token'] ?? account.helperAuth?.accessToken ?? '',
    'appid': cookies['appid'] ?? kDnfQqConnectAppId,
    'g_tk': gtk != null ? gtk.toString() : '',
    'timestamp': DateTime.now().millisecondsSinceEpoch.toString(),
  };
}

dynamic _interpolateDynamic(dynamic node, Map<String, String> vars) {
  if (node is String) return interpolateTemplate(node, vars);
  if (node is Map) {
    return <String, dynamic>{
      for (final entry in node.entries)
        entry.key.toString(): _interpolateDynamic(entry.value, vars),
    };
  }
  if (node is List) {
    return [for (final item in node) _interpolateDynamic(item, vars)];
  }
  return node;
}

BuiltRequest _buildAmsRequest({
  required AccountProfile account,
  required ActivityConfig activity,
  required ActivityStep step,
  required CookieResolver cookieResolver,
}) {
  final cfg = step.ams!;
  final baseUrl = (cfg.endpoint?.trim().isNotEmpty ?? false)
      ? cfg.endpoint!.trim()
      : kDefaultAmsEndpoint;
  final referer = (cfg.referer?.trim().isNotEmpty ?? false)
      ? cfg.referer!.trim()
      : (activity.url.isNotEmpty ? activity.url : kDnfOfficialReferer);
  final cookies = cookieResolver.getCookiesForUrl(baseUrl);
  final gtkSecret = pickGtkSecret(cookies);
  final gtk = gtkSecret != null ? computeGtk(gtkSecret) : null;
  final vars = _buildTemplateVars(account, cookies, gtk);
  final serviceType = interpolateTemplate(
    cfg.sServiceType.isNotEmpty ? cfg.sServiceType : 'dnf',
    vars,
  );
  final activityId = interpolateTemplate(cfg.iActivityId, vars);

  final query = <String, String>{
    'ameVersion': '0.3',
    'sServiceType': serviceType,
    'iActivityId': activityId,
    'sServiceDepartment': 'group_k',
    'sSDID': '',
    'isXhrPost': 'true',
    if (cfg.queryParams != null)
      for (final e in cfg.queryParams!.entries)
        e.key: interpolateTemplate(e.value, vars),
  };

  final form = <String, String>{
    'iActivityId': activityId,
    'iFlowId': interpolateTemplate(cfg.iFlowId, vars),
    'sServiceType': serviceType,
    'xhr': '1',
    'xhrPostKey': 'xhr_${DateTime.now().millisecondsSinceEpoch}',
    'isXhrPost': 'true',
    if (gtk != null) 'g_tk': gtk.toString(),
    if (account.areaId.isNotEmpty) 'sArea': account.areaId,
    if (cfg.extraParams != null)
      for (final e in cfg.extraParams!.entries)
        e.key: interpolateTemplate(e.value, vars),
  };

  return BuiltRequest(
    url: '$baseUrl?${encodeFormParams(query)}',
    method: 'POST',
    headers: {
      'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
      'X-Requested-With': 'XMLHttpRequest',
      'Referer': referer,
      'Origin': extractOrigin(referer),
      'User-Agent': kDesktopChromeUserAgent,
    },
    body: encodeFormParams(form),
  );
}

BuiltRequest _buildIdeRequest({
  required AccountProfile account,
  required ActivityConfig activity,
  required ActivityStep step,
  required CookieResolver cookieResolver,
}) {
  final cfg = step.ide!;
  final baseUrl = (cfg.endpoint?.trim().isNotEmpty ?? false)
      ? cfg.endpoint!.trim()
      : kDefaultIdeEndpoint;
  final referer = (cfg.referer?.trim().isNotEmpty ?? false)
      ? cfg.referer!.trim()
      : (activity.url.isNotEmpty ? activity.url : kDnfOfficialReferer);
  final cookies = cookieResolver.getCookiesForUrl(baseUrl);
  final gtkSecret = pickGtkSecret(cookies);
  final gtk = gtkSecret != null ? computeGtk(gtkSecret) : null;
  final vars = _buildTemplateVars(account, cookies, gtk);

  var uri = Uri.parse(baseUrl);
  if (cfg.queryParams != null && cfg.queryParams!.isNotEmpty) {
    final mergedQuery = Map<String, String>.from(uri.queryParameters);
    for (final e in cfg.queryParams!.entries) {
      mergedQuery[e.key] = interpolateTemplate(e.value, vars);
    }
    uri = uri.replace(queryParameters: mergedQuery);
  }

  final form = <String, String>{
    'iChartId': interpolateTemplate(cfg.iChartId, vars),
    'iSubChartId': interpolateTemplate(
      (cfg.iSubChartId?.isNotEmpty ?? false) ? cfg.iSubChartId! : cfg.iChartId,
      vars,
    ),
    'sIdeToken': interpolateTemplate(cfg.sIdeToken, vars),
    'e_code': '0',
    'g_code': '0',
    'eas_url': Uri.encodeComponent(cfg.easUrl ?? referer),
    'eas_refer': Uri.encodeComponent(referer),
    if ((cookies['openid']?.isNotEmpty ?? false) &&
        (cookies['access_token']?.isNotEmpty ?? false)) ...{
      'needGopenid': '1',
      'isPreengage': '1',
    },
    if (gtk != null) 'g_tk': gtk.toString(),
    if (cfg.extraParams != null)
      for (final e in cfg.extraParams!.entries)
        e.key: interpolateTemplate(e.value, vars),
  };

  return BuiltRequest(
    url: uri.toString(),
    method: 'POST',
    headers: {
      'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
      'X-Requested-With': 'XMLHttpRequest',
      'Referer': referer,
      'Origin': extractOrigin(referer),
      'User-Agent': kDesktopChromeUserAgent,
    },
    body: encodeFormParams(form),
  );
}

BuiltRequest _buildCeibaRequest({
  required AccountProfile account,
  required ActivityConfig activity,
  required ActivityStep step,
  required CookieResolver cookieResolver,
}) {
  final cfg = step.ceiba!;
  final baseEndpoint = (cfg.endpoint?.trim().isNotEmpty ?? false)
      ? cfg.endpoint!.trim()
      : kDefaultCeibaEndpoint;
  final referer = (cfg.referer?.trim().isNotEmpty ?? false)
      ? cfg.referer!.trim()
      : (activity.url.isNotEmpty ? activity.url : kXinyueReferer);
  final cookies = cookieResolver.getCookiesForUrl(baseEndpoint);
  final gtkSecret = pickGtkSecret(cookies);
  final gtk = gtkSecret != null ? computeGtk(gtkSecret) : null;
  final vars = _buildTemplateVars(account, cookies, gtk);

  final headers = <String, String>{
    'Content-Type': 'application/json; charset=UTF-8',
    'T-MODE': 'true',
    'Referer': referer,
    'Origin': extractOrigin(referer),
    'User-Agent': kDesktopChromeUserAgent,
  };

  if ((cookies['openid']?.isNotEmpty ?? false) &&
      (cookies['access_token']?.isNotEmpty ?? false)) {
    headers['T-OPENID'] = cookies['openid']!;
    headers['T-APPID'] = cookies['appid'] ?? kDnfQqConnectAppId;
    headers['T-ACCESS-TOKEN'] = cookies['access_token']!;
    headers['T-ACCOUNT-TYPE'] = cookies['acctype'] ?? 'qc';
  } else if ((cookies['uin']?.isNotEmpty ?? false) &&
      (cookies['skey']?.isNotEmpty ?? false)) {
    headers['T-OPENID'] = cookies['uin']!.replaceFirst(_leadingZeroOrORe, '');
    headers['T-APPID'] = '';
    headers['T-ACCESS-TOKEN'] = cookies['skey']!;
    headers['T-ACCOUNT-TYPE'] = 'qq';
  }

  final extra = cfg.extraData != null
      ? _interpolateDynamic(cfg.extraData!, vars) as Map<String, dynamic>
      : null;
  final innerData = <String, dynamic>{
    'ceiba_plat_id': 'android',
    ...?extra,
  };

  final actId = interpolateTemplate(cfg.actId, vars);
  final flowId = interpolateTemplate(cfg.flowId, vars);
  final payload = {
    'biz_id': cfg.bizId.isNotEmpty
        ? interpolateTemplate(cfg.bizId, vars)
        : 'tgclub',
    'act_id': actId,
    'flow_id': flowId,
    'data': jsonEncode(innerData),
  };

  final parsedBase = Uri.parse(baseEndpoint);
  final uri = parsedBase.replace(
    queryParameters: {
      ...parsedBase.queryParameters,
      'flowId': flowId,
      'actId': actId,
    },
  );

  return BuiltRequest(
    url: uri.toString(),
    method: 'POST',
    headers: headers,
    body: jsonEncode(payload),
  );
}

BuiltRequest _buildHttpRequest({
  required AccountProfile account,
  required ActivityConfig activity,
  required ActivityStep step,
  required CookieResolver cookieResolver,
}) {
  final cfg = step.http!;
  final cookies = cookieResolver.getCookiesForUrl(cfg.url);
  final gtkSecret = pickGtkSecret(cookies);
  final gtk = gtkSecret != null ? computeGtk(gtkSecret) : null;
  final vars = _buildTemplateVars(account, cookies, gtk);

  final targetUrl = interpolateTemplate(cfg.url, vars);
  final referer = interpolateTemplate(
    (cfg.referer?.isNotEmpty ?? false)
        ? cfg.referer!
        : (activity.url.isNotEmpty ? activity.url : kDnfOfficialReferer),
    vars,
  );

  final headers = <String, String>{
    'Referer': referer,
    'Origin': extractOrigin(referer),
    'User-Agent': kDesktopChromeUserAgent,
    if (cfg.headers != null)
      for (final e in cfg.headers!.entries)
        e.key: interpolateTemplate(e.value, vars),
  };

  final method = cfg.method.toUpperCase();
  String? body;
  if (method == 'POST' || method == 'PUT' || method == 'PATCH') {
    final bodyType = cfg.bodyType.trim().toLowerCase();
    if (bodyType == 'form' && cfg.bodyMap != null) {
      final form = <String, String>{
        for (final e in cfg.bodyMap!.entries)
          e.key: interpolateTemplate(e.value, vars),
      };
      body = encodeFormParams(form);
      headers.putIfAbsent(
        'Content-Type',
        () => 'application/x-www-form-urlencoded; charset=UTF-8',
      );
    } else if (bodyType == 'json') {
      if (cfg.bodyRaw != null) {
        body = interpolateTemplate(cfg.bodyRaw!, vars);
      } else if (cfg.bodyJson != null) {
        body = jsonEncode(_interpolateDynamic(cfg.bodyJson, vars));
      } else if (cfg.bodyMap != null) {
        body = jsonEncode(_interpolateDynamic(cfg.bodyMap, vars));
      }
      headers.putIfAbsent(
        'Content-Type',
        () => 'application/json; charset=UTF-8',
      );
    } else if (bodyType == 'raw' && cfg.bodyRaw != null) {
      body = interpolateTemplate(cfg.bodyRaw!, vars);
    }
  }

  return BuiltRequest(
    url: targetUrl,
    method: method,
    headers: headers,
    body: body,
  );
}

bool _hasRequestConfig(ActivityStep step) => switch (step.kind) {
      StepKind.ams => step.ams != null,
      StepKind.ide => step.ide != null,
      StepKind.ceiba => step.ceiba != null,
      StepKind.http => step.http != null,
      _ => false,
    };

final Map<StepKind, StepRequestBuilder> defaultRequestBuilders = {
  StepKind.ams: _buildAmsRequest,
  StepKind.ide: _buildIdeRequest,
  StepKind.ceiba: _buildCeibaRequest,
  StepKind.http: _buildHttpRequest,
};

BuiltRequest buildStepRequest({
  required AccountProfile account,
  required ActivityConfig activity,
  required ActivityStep step,
  required CookieResolver cookieResolver,
}) {
  final builder = defaultRequestBuilders[step.kind];
  if (builder != null && _hasRequestConfig(step)) {
    return builder(
      account: account,
      activity: activity,
      step: step,
      cookieResolver: cookieResolver,
    );
  }
  throw StateError('步骤 "${step.name}" 缺少对应类型 (${step.kind.wireValue}) 的配置');
}

Future<StepExecutionResult> _executeIdeAutoBind(StepExecutionContext ctx) async {
  final cfg = ctx.step.ideBind;
  if (cfg == null) {
    return ctx.result(
      outcome: StepOutcome.error,
      message: '缺少 ideBind 配置',
    );
  }

  final endpoint = (cfg.endpoint?.trim().isNotEmpty ?? false)
      ? cfg.endpoint!.trim()
      : kDefaultIdeBindEndpoint;
  final referer = (cfg.referer?.trim().isNotEmpty ?? false)
      ? cfg.referer!.trim()
      : (ctx.activity.url.isNotEmpty ? ctx.activity.url : kDnfOfficialReferer);

  final queryStep = ActivityStep(
    id: '${ctx.step.id}-query',
    name: '查询绑定大区',
    kind: StepKind.ide,
    ide: IdeStepConfig(
      endpoint: endpoint,
      iChartId: cfg.queryChartId,
      iSubChartId: cfg.queryChartId,
      sIdeToken: cfg.queryToken,
      referer: referer,
      extraParams: const {'query': 'true'},
    ),
  );

  final queryBuilt = buildStepRequest(
    account: ctx.account,
    activity: ctx.activity,
    step: queryStep,
    cookieResolver: ctx.cookieResolver,
  );
  final queryResp = await ctx.fetcher(
    queryBuilt.url,
    method: queryBuilt.method,
    headers: queryBuilt.headers,
    body: queryBuilt.body,
    followRedirects: true,
  );
  final queryText = queryResp.textUtf8();
  final queryParsed = parseTencentApiResponse(queryText, queryResp.statusCode);

  if (queryParsed.outcome == StepOutcome.authExpired) {
    return ctx.result(
      outcome: StepOutcome.authExpired,
      retCode: queryParsed.retCode,
      message: queryParsed.message,
      rawPreview: queryParsed.rawPreview,
    );
  }

  final queryJson = queryParsed.data ?? parseLooseJson(queryText);
  final jData = queryJson?['jData'] is Map<String, dynamic>
      ? queryJson!['jData'] as Map<String, dynamic>
      : null;
  final bindData = (jData?['bindarea'] is Map<String, dynamic>
          ? jData!['bindarea'] as Map<String, dynamic>
          : null) ??
      (jData?['data'] is Map<String, dynamic>
          ? jData!['data'] as Map<String, dynamic>
          : null) ??
      jData;

  final existingArea = (bindData?['Farea'] ??
          bindData?['FPartition'] ??
          bindData?['area'] ??
          bindData?['partition'] ??
          bindData?['sArea'] ??
          '')
      .toString();
  final existingRole = (bindData?['FroleName'] ??
          bindData?['roleName'] ??
          bindData?['sRoleName'] ??
          '')
      .toString();

  if (existingArea.isNotEmpty && existingArea != '0') {
    var decodedRole = existingRole;
    try {
      decodedRole = Uri.decodeComponent(existingRole);
    } catch (_) {}
    return ctx.result(
      outcome: StepOutcome.alreadyClaimed,
      retCode: '0',
      message:
          '该活动已绑定大区 (area=$existingArea${decodedRole.isNotEmpty ? ', $decodedRole' : ''})，无需重复绑定',
      rawPreview: queryParsed.rawPreview,
    );
  }

  final account = ctx.account;
  if (account.areaId.isEmpty || account.roleId.isEmpty) {
    return ctx.result(
      outcome: StepOutcome.notQualified,
      retCode: 'NO_DEFAULT_ROLE',
      message: '活动未绑定角色，且尚未在「账号」页保存默认大区和角色',
      rawPreview: queryParsed.rawPreview,
    );
  }

  final roleProvider = ctx.roleProvider;
  if (roleProvider == null) {
    return ctx.result(
      outcome: StepOutcome.error,
      message: '缺少角色签名服务，无法自动提交绑定',
    );
  }

  final roleInfo = await roleProvider(account.areaId);
  if (!roleInfo.ok ||
      (roleInfo.checkparam?.isEmpty ?? true) ||
      (roleInfo.md5str?.isEmpty ?? true)) {
    return ctx.result(
      outcome: StepOutcome.notQualified,
      retCode: roleInfo.retCode ?? 'ACI_FAIL',
      message: '自动绑角前拉取角色签名失败：${roleInfo.message}',
      rawPreview: roleInfo.rawPreview ?? '',
    );
  }

  DnfRoleInfo? matched;
  for (final r in roleInfo.roles) {
    if (r.roleId == account.roleId) {
      matched = r;
      break;
    }
  }
  matched ??= roleInfo.roles.isNotEmpty ? roleInfo.roles.first : null;
  final roleId = matched?.roleId ?? account.roleId;
  final roleName = (matched?.roleName.isNotEmpty ?? false)
      ? matched!.roleName
      : (account.roleName.isNotEmpty ? account.roleName : roleId);
  final areaName =
      account.areaName.isNotEmpty ? account.areaName : account.areaId;

  final commitStep = ActivityStep(
    id: '${ctx.step.id}-commit',
    name: '提交绑定默认角色',
    kind: StepKind.ide,
    ide: IdeStepConfig(
      endpoint: endpoint,
      iChartId: cfg.commitChartId,
      iSubChartId: cfg.commitChartId,
      sIdeToken: cfg.commitToken,
      referer: referer,
      extraParams: {
        'query': 'false',
        'sArea': account.areaId,
        'sPartition': account.areaId,
        'sAreaName': Uri.encodeFull(areaName),
        'sRoleId': roleId,
        'sRoleName': Uri.encodeFull(roleName),
        'sMd5str': roleInfo.md5str!,
        'sCheckparam': roleInfo.checkparam!,
        'ams_md5str': roleInfo.md5str!,
        'ams_checkparam': roleInfo.checkparam!,
      },
    ),
  );

  final commitBuilt = buildStepRequest(
    account: account,
    activity: ctx.activity,
    step: commitStep,
    cookieResolver: ctx.cookieResolver,
  );
  final commitResp = await ctx.fetcher(
    commitBuilt.url,
    method: commitBuilt.method,
    headers: commitBuilt.headers,
    body: commitBuilt.body,
    followRedirects: true,
  );
  final commitParsed =
      parseTencentApiResponse(commitResp.textUtf8(), commitResp.statusCode);

  return ctx.result(
    outcome: commitParsed.outcome,
    retCode: commitParsed.retCode,
    message: commitParsed.outcome == StepOutcome.success
        ? '已自动绑定默认角色：$areaName · $roleName'
        : '自动绑定角色结果：${commitParsed.message}',
    rawPreview: commitParsed.rawPreview,
  );
}

Future<StepExecutionResult> _executeDirectRequestStep(
  StepExecutionContext ctx,
) async {
  final built = buildStepRequest(
    account: ctx.account,
    activity: ctx.activity,
    step: ctx.step,
    cookieResolver: ctx.cookieResolver,
  );
  final response = await ctx.fetcher(
    built.url,
    method: built.method,
    headers: built.headers,
    body: built.body,
    followRedirects: true,
  );
  final parsed =
      parseTencentApiResponse(response.textUtf8(), response.statusCode);
  return ctx.result(
    outcome: parsed.outcome,
    retCode: parsed.retCode,
    message: parsed.message,
    rewards: parsed.rewards,
    rawPreview: parsed.rawPreview,
  );
}

Future<StepExecutionResult> _executeHelperActStep(StepExecutionContext ctx) {
  return runHelperActAutomation(
    account: ctx.account,
    activityId: ctx.activity.id,
    activityName: ctx.activity.name,
    stepId: ctx.step.id,
    stepName: ctx.step.name,
    config: ctx.step.helperAct ?? const HelperActStepConfig(activityId: ''),
    fetcher: ctx.fetcher,
    onSubLog: ctx.onSubLog,
    sleep: ctx.sleep,
  );
}

Future<StepExecutionResult> _executeChronicleStep(StepExecutionContext ctx) {
  final dnfCookies = ctx.cookieResolver.getCookiesForUrl(kDnfOfficialReferer);
  final dzhuCookies = ctx.cookieResolver.getCookiesForUrl(kDzhuReferer);
  return runChronicleAutomation(
    account: ctx.account,
    activityId: ctx.activity.id,
    activityName: ctx.activity.name,
    stepId: ctx.step.id,
    stepName: ctx.step.name,
    config: ctx.step.chronicle ?? const ChronicleStepConfig(),
    fetcher: ctx.fetcher,
    sessionOpenid: dzhuCookies['appOpenid'] ??
        dzhuCookies['openid'] ??
        dnfCookies['openid'] ??
        '',
    sessionAccessToken: dzhuCookies['accessToken'] ??
        dzhuCookies['access_token'] ??
        dnfCookies['access_token'] ??
        '',
    onSubLog: ctx.onSubLog,
    sleep: ctx.sleep,
  );
}

/// Default extensible dispatch registry mapping every [StepKind] to its handler.
final Map<StepKind, ActivityStepHandler> defaultStepHandlers = {
  StepKind.ams: _executeDirectRequestStep,
  StepKind.ide: _executeDirectRequestStep,
  StepKind.ceiba: _executeDirectRequestStep,
  StepKind.http: _executeDirectRequestStep,
  StepKind.ideBind: _executeIdeAutoBind,
  StepKind.helperAct: _executeHelperActStep,
  StepKind.chronicle: _executeChronicleStep,
};

Future<StepExecutionResult> executeActivityStep({
  required AccountProfile account,
  required ActivityConfig activity,
  required ActivityStep step,
  required FetcherFn fetcher,
  required CookieResolver cookieResolver,
  RoleQueryProvider? roleProvider,
  SubLogCallback? onSubLog,
  SleepFn? sleep,
  Map<StepKind, ActivityStepHandler>? stepHandlers,
}) async {
  final sw = Stopwatch()..start();
  final timestamp = DateTime.now().toIso8601String();
  final ctx = StepExecutionContext(
    account: account,
    activity: activity,
    step: step,
    fetcher: fetcher,
    cookieResolver: cookieResolver,
    stopwatch: sw,
    timestamp: timestamp,
    roleProvider: roleProvider,
    onSubLog: onSubLog,
    sleep: sleep,
  );

  try {
    final handler = stepHandlers?[step.kind] ?? defaultStepHandlers[step.kind];
    if (handler == null) {
      return ctx.result(
        outcome: StepOutcome.error,
        message: '未注册的步骤处理器：${step.kind.wireValue}',
      );
    }
    return await handler(ctx);
  } catch (e) {
    return ctx.result(
      outcome: StepOutcome.error,
      message: '请求异常：$e',
      rawPreview: e.toString(),
    );
  }
}
