import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dnf_helper/data/services/activity_runner.dart';
import 'package:dnf_helper/data/services/ams_engine.dart';
import 'package:dnf_helper/data/services/auth_service.dart';
import 'package:dnf_helper/data/services/cookie_jar_store.dart';
import 'package:dnf_helper/data/services/direct_http_client.dart';
import 'package:dnf_helper/data/services/file_logger.dart';
import 'package:dnf_helper/data/services/gtk_utils.dart';
import 'package:dnf_helper/data/services/helper_act_engine.dart';
import 'package:dnf_helper/data/services/response_parser.dart';
import 'package:dnf_helper/domain/models/account_models.dart';
import 'package:dnf_helper/domain/models/activity_models.dart';
import 'package:dnf_helper/domain/models/run_models.dart';
import 'package:dnf_helper/ui/app_controller.dart';
import 'package:dnf_helper/ui/core/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Schema validation & StepKind wire aliases', () {
    test('StepKind.tryFromWire accepts canonical snake_case and camelCase aliases', () {
      expect(StepKind.tryFromWire('ams'), StepKind.ams);
      expect(StepKind.tryFromWire('ide'), StepKind.ide);
      expect(StepKind.tryFromWire('ide_bind'), StepKind.ideBind);
      expect(StepKind.tryFromWire('ideBind'), StepKind.ideBind);
      expect(StepKind.tryFromWire('ceiba'), StepKind.ceiba);
      expect(StepKind.tryFromWire('chronicle'), StepKind.chronicle);
      expect(StepKind.tryFromWire('helper_act'), StepKind.helperAct);
      expect(StepKind.tryFromWire('helperAct'), StepKind.helperAct);
      expect(StepKind.tryFromWire('http'), StepKind.http);
      expect(StepKind.tryFromWire('unknown_kind'), isNull);

      expect(StepKind.chronicle.usesHelperAuth, isTrue);
      expect(StepKind.helperAct.usesHelperAuth, isTrue);
      expect(StepKind.ide.usesHelperAuth, isFalse);
    });

    test('parseAndValidateActivitiesPayload validates valid payloads and rejects malformed steps', () {
      final valid = parseAndValidateActivitiesPayload({
        'activities': [
          {
            'id': 'act-valid-1',
            'name': '助手扩展活动',
            'expiresAt': '2027.1.15',
            'steps': [
              {
                'id': 's1',
                'name': '鉴宝扩展',
                'kind': 'helperAct',
                'helperAct': {
                  'activityId': '2048',
                  'currencyField': 'coin',
                  'remainTimesField': 'drawCount',
                  'actions': {'getInfo': 'customGetInfo'},
                  'extraParams': {'channel': '{{areaId}}'},
                  'directCompleteTaskTypes': ['custom_share'],
                  'exchangeCatalog': [
                    {'key': 'box_1', 'label': '礼盒×1', 'cost': 100},
                  ],
                },
              },
            ],
          },
        ],
      });

      expect(valid, hasLength(1));
      expect(valid.single.expiresAt, '2027-01-15');
      final step = valid.single.steps.single;
      expect(step.kind, StepKind.helperAct);
      expect(step.helperAct!.currencyField, 'coin');
      expect(step.helperAct!.remainTimesField, 'drawCount');
      expect(step.helperAct!.resolveAction('getInfo'), 'customGetInfo');
      expect(step.helperAct!.resolveAction('lottery'), 'lottery');
      expect(step.helperAct!.directCompleteTaskTypes, ['custom_share']);

      // Reject duplicate activity IDs
      expect(
        () => parseAndValidateActivitiesPayload([
          {'id': 'dup', 'name': 'A', 'steps': []},
          {'id': 'dup', 'name': 'B', 'steps': []},
        ]),
        throwsFormatException,
      );

      // Reject unknown step kind
      expect(
        () => parseAndValidateActivitiesPayload([
          {
            'id': 'bad-kind',
            'name': '未知步骤活动',
            'steps': [
              {'id': 's1', 'name': '步骤', 'kind': 'magic_rpc'},
            ],
          },
        ]),
        throwsFormatException,
      );

      // Reject missing required section/field for ams, ide, ideBind, ceiba, helperAct, http
      for (final badStep in <Map<String, dynamic>>[
        {'id': 's1', 'name': 'AMS缺字段', 'kind': 'ams', 'ams': {'iActivityId': '1'}},
        {'id': 's1', 'name': 'IDE缺配置', 'kind': 'ide'},
        {
          'id': 's1',
          'name': '绑定缺字段',
          'kind': 'ide_bind',
          'ideBind': {'queryChartId': '1', 'queryToken': 't', 'commitChartId': '2'},
        },
        {'id': 's1', 'name': '心悦缺flow', 'kind': 'ceiba', 'ceiba': {'actId': '10'}},
        {
          'id': 's1',
          'name': '兑换重复key',
          'kind': 'helper_act',
          'helperAct': {
            'activityId': '100',
            'exchangeCatalog': [
              {'key': 'k1', 'label': 'A'},
              {'key': 'k1', 'label': 'B'},
            ],
          },
        },
        {
          'id': 's1',
          'name': '非法URL',
          'kind': 'http',
          'http': {'url': 'ftp://invalid.host/path'},
        },
        {
          'id': 's1',
          'name': '负延迟',
          'kind': 'chronicle',
          'delayMs': -5,
        },
        {
          'id': 's1',
          'name': '超大重试',
          'kind': 'chronicle',
          'maxRetries': 99,
        },
      ]) {
        expect(
          () => parseAndValidateActivitiesPayload([
            {
              'id': 'bad-step-act',
              'name': '测试活动',
              'steps': [badStep],
            },
          ]),
          throwsFormatException,
        );
      }
    });

    test('AppController.importActivitiesJson rejects invalid step schema cleanly', () async {
      final dir = await Directory.systemTemp.createTemp('dnf_schema_import_');
      addTearDown(() => dir.delete(recursive: true));

      final controller = AppController();
      addTearDown(controller.dispose);
      await controller.init(supportDirectory: dir, refreshRemote: false);

      final beforeCount = controller.activities.length;
      final importRes = await controller.importActivitiesJson(
        jsonEncode([
          {
            'id': 'broken-ide',
            'name': '损坏活动',
            'steps': [
              {
                'id': 's1',
                'name': '缺少sIdeToken',
                'kind': 'ide',
                'ide': {'iChartId': '12345'},
              },
            ],
          },
        ]),
      );
      expect(importRes.ok, isFalse);
      expect(importRes.message, contains('sIdeToken'));
      expect(controller.activities.length, beforeCount);
    });
  });

  group('Protocol builders, stepHandlers registry, and helper_act extensibility', () {
    test('Times33 g_tk / hash33 and template fast-path interpolation stay exact', () {
      expect(computeGtk('test'), 2090756197);
      expect(computeHash33('ptqrtoken_sample'), greaterThan(0));
      expect(interpolateTemplate('plain-no-braces', const {'uin': '1'}), 'plain-no-braces');
      expect(
        interpolateTemplate('{{areaName}}:{{roleName}}:{{unknown}}', const {
          'areaName': '跨五',
          'roleName': '剑魂',
        }),
        '跨五:剑魂:',
      );
    });

    test('buildStepRequest interpolates nested Ceiba extraData and HTTP PUT/PATCH bodies', () {
      final jar = CookieJarStore()
        ..setCookies(const [
          StoredCookie(name: 'p_skey', value: 'test', domain: '.qq.com'),
          StoredCookie(name: 'openid', value: 'OID_99', domain: '.qq.com'),
          StoredCookie(name: 'access_token', value: 'AT_99', domain: '.qq.com'),
        ]);
      final resolver = CookieJarResolver(jar);
      const account = AccountProfile(
        uin: '10001',
        areaId: '11',
        areaName: '浙江一区',
        roleId: '888',
        roleName: '红眼',
      );
      const activity = ActivityConfig(
        id: 'act-ceiba',
        name: '心悦测试',
        createdAt: '2027-01-01T00:00:00Z',
        updatedAt: '2027-01-01T00:00:00Z',
        steps: [],
      );

      final ceibaReq = buildStepRequest(
        account: account,
        activity: activity,
        cookieResolver: resolver,
        step: const ActivityStep(
          id: 'c1',
          name: '心悦领奖',
          kind: StepKind.ceiba,
          ceiba: CeibaStepConfig(
            bizId: 'tgclub',
            actId: '5001',
            flowId: 'abc_flow',
            extraData: {
              'partition': '{{areaId}}',
              'nested': {
                'areaLabel': '{{areaName}}',
                'tags': ['{{roleId}}', '{{openid}}'],
              },
            },
          ),
        ),
      );
      final ceibaOuter = jsonDecode(ceibaReq.body!) as Map<String, dynamic>;
      final ceibaInner = jsonDecode(ceibaOuter['data'] as String) as Map<String, dynamic>;
      expect(ceibaInner['partition'], '11');
      expect((ceibaInner['nested'] as Map)['areaLabel'], '浙江一区');
      expect((ceibaInner['nested'] as Map)['tags'], ['888', 'OID_99']);

      for (final verb in ['PUT', 'PATCH']) {
        final httpReq = buildStepRequest(
          account: account,
          activity: activity,
          cookieResolver: resolver,
          step: ActivityStep(
            id: 'h1',
            name: '自定义HTTP',
            kind: StepKind.http,
            http: HttpStepConfig(
              url: 'https://dnf.qq.com/api/custom?g_tk={{g_tk}}',
              method: verb,
              bodyType: 'raw',
              bodyRaw: '{"role":"{{roleId}}","area":"{{areaName}}"}',
            ),
          ),
        );
        expect(httpReq.method, verb);
        expect(httpReq.url, contains('g_tk=2090756197'));
        expect(httpReq.body, '{"role":"888","area":"浙江一区"}');
      }
    });

    test('runActivitiesBatch supports custom stepHandlers override injection', () async {
      var customInvocations = 0;
      final summary = await runActivitiesBatch(
        account: const AccountProfile(uin: '10001', areaId: '1', roleId: '2'),
        activities: const [
          ActivityConfig(
            id: 'act-custom-handler',
            name: '扩展Handler测试',
            createdAt: '2027-01-01T00:00:00Z',
            updatedAt: '2027-01-01T00:00:00Z',
            steps: [
              ActivityStep(
                id: 's1',
                name: '注入步骤',
                kind: StepKind.http,
                http: HttpStepConfig(url: 'https://example.com/noop'),
              ),
            ],
          ),
        ],
        settings: const AppSettings(minDelayMs: 0, maxDelayMs: 0),
        cookieResolver: CookieJarResolver(CookieJarStore()),
        sleep: (_) async {},
        stepHandlers: {
          StepKind.http: (ctx) async {
            customInvocations++;
            return ctx.result(
              outcome: StepOutcome.success,
              retCode: '0',
              message: '自定义Handler执行成功',
              rewards: const ['自定义深层模块奖励×1'],
            );
          },
        },
        fetcher: (url, {required method, required headers, body, followRedirects = true}) {
          throw StateError('Default HTTP fetcher must not run when handler is overridden');
        },
      );

      expect(customInvocations, 1);
      expect(summary.successCount, 1);
      expect(summary.rewards, ['自定义深层模块奖励×1']);
      expect(summary.resultsForActivity('act-custom-handler').single.message, '自定义Handler执行成功');
    });

    test('runHelperActAutomation honors custom actions, extraParams, currencyField, and directCompleteTaskTypes', () async {
      var coins = 900;
      var drawsLeft = 1;
      var customTaskStatus = 0;
      var boxPicked = 0;
      final seenUrls = <String>[];
      final seenExtraChannel = <String?>[];
      final redeemedIds = <String>[];

      const customCfg = HelperActStepConfig(
        baseUrl: 'https://dzhu.qq.com/zangyi/activity/act',
        routePrefix: 'spring2027',
        activityId: '3088',
        currencyName: '福币',
        currencyField: 'luckyCoin',
        remainTimesField: 'freeDraws',
        actions: {
          'getInfo': 'state',
          'taskComplete': 'finishTask',
          'pickUpTaskReward': 'claimTask',
          'lottery': 'drawOnce',
          'exchange': 'redeem',
        },
        extraParams: {
          'bindArea': '{{areaId}}',
          'bindRole': '{{roleId}}',
        },
        directCompleteTaskTypes: ['quiz_checkin'],
        truncateExchange: true,
        exchangeCatalog: [
          ExchangePriorityItem(
            key: 'high_box',
            label: '稀有礼盒×1',
            matchKeyword: '稀有礼盒',
            cost: 800,
            userLimit: 2,
          ),
          ExchangePriorityItem(
            key: 'cheap_potion',
            label: '疲劳药×1',
            matchKeyword: '疲劳药',
            cost: 300,
            userLimit: 5,
          ),
        ],
      );

      final result = await runHelperActAutomation(
        account: const AccountProfile(
          uin: '100000001',
          areaId: '16',
          roleId: '77777',
          helperAuth: DnfHelperCredentials(
            userId: '372928448',
            token: 'tok-ok',
            uin: '100000001',
          ),
        ),
        activityId: 'act-spring-2027',
        activityName: '新春助手活动',
        stepId: 's1',
        stepName: '全自动',
        config: customCfg,
        sleep: (_) async {},
        fetcher: (url, {required method, required headers, body, followRedirects = true}) async {
          seenUrls.add(url);
          final params = body != null ? Uri.splitQueryString(body) : <String, String>{};
          seenExtraChannel.add('${params['bindArea']}:${params['bindRole']}');

          late Map<String, dynamic> resp;
          if (url.contains('r=spring2027/state')) {
            resp = {
              'result': 0,
              'returnCode': 0,
              'data': {
                'luckyCoin': coins,
                'freeDraws': drawsLeft,
                'usedTimes': 0,
                'taskList': [
                  {
                    'id': 'task_quiz_1',
                    'type': 'quiz_checkin',
                    'title': '每日答题打卡',
                    'status': customTaskStatus,
                  },
                ],
                'cumRewardList': const [],
                'exchangeList': [
                  {
                    'id': 'ex_high',
                    'point': 800,
                    'totalLimit': 0,
                    'totalLimitReached': false,
                    'userLimit': 2,
                    'userPickedCount': boxPicked,
                    'userLimitReached': boxPicked >= 2,
                    'canRedeem': coins >= 800 && boxPicked < 2,
                    'rewardList': const [
                      {'name': '稀有礼盒', 'num': 1},
                    ],
                  },
                  {
                    'id': 'ex_cheap',
                    'point': 300,
                    'totalLimit': 0,
                    'totalLimitReached': false,
                    'userLimit': 5,
                    'userPickedCount': 0,
                    'userLimitReached': false,
                    'canRedeem': coins >= 300,
                    'rewardList': const [
                      {'name': '疲劳药', 'num': 1},
                    ],
                  },
                ],
              },
            };
          } else if (url.contains('r=spring2027/finishTask')) {
            customTaskStatus = 1;
            resp = {'result': 0, 'returnCode': 0, 'data': const {}};
          } else if (url.contains('r=spring2027/claimTask')) {
            customTaskStatus = 2;
            resp = {
              'result': 0,
              'returnCode': 0,
              'data': {
                'rewardList': const [
                  {'name': '抽奖券', 'num': 1},
                ],
              },
            };
          } else if (url.contains('r=spring2027/drawOnce')) {
            drawsLeft -= 1;
            coins += 300; // 900 + 300 = 1200 luckyCoin
            resp = {
              'result': 0,
              'returnCode': 0,
              'data': {'luckyCoin': coins, 'freeDraws': drawsLeft},
            };
          } else if (url.contains('r=spring2027/redeem')) {
            final rid = params['rewardId']!;
            redeemedIds.add(rid);
            coins -= 800; // 1200 - 800 = 400 left (< 800 for 2nd high_box -> must truncate!)
            boxPicked += 1;
            resp = {
              'result': 0,
              'returnCode': 0,
              'data': {
                'rewardList': const [
                  {'name': '稀有礼盒', 'num': 1},
                ],
              },
            };
          } else {
            throw StateError('Unexpected helper_act URL: $url');
          }

          return HttpResponseData(
            statusCode: 200,
            headers: const {},
            bytes: Uint8List.fromList(utf8.encode(jsonEncode(resp))),
          );
        },
      );

      expect(result.outcome, StepOutcome.success);
      expect(seenUrls.any((u) => u.contains('r=spring2027/finishTask')), isTrue);
      expect(seenUrls.any((u) => u.contains('r=spring2027/drawOnce')), isTrue);
      expect(seenExtraChannel, everyElement('16:77777'));
      // Truncated priority preserved: 400 remaining coins must NOT buy cheap_potion (300) while high_box is 1/2!
      expect(redeemedIds, ['ex_high']);
      expect(coins, 400);
      expect(result.rewards, contains('稀有礼盒×1'));
    });
  });

  group('Performance caches, batch logging, and granular UI listenables', () {
    test('CookieJarStore invalidates host cache on mutation and strips unsafe header characters', () async {
      final jar = CookieJarStore();
      jar.setCookies(const [
        StoredCookie(name: 'p_skey', value: 'v1', domain: '.qq.com'),
        StoredCookie(name: 'bad_ctrl', value: 'bad\r\nvalue', domain: '.qq.com'),
        StoredCookie(name: 'bad_utf8', value: '中文cookie', domain: '.qq.com'),
      ]);

      final initial = jar.getCookiesMapForUrl('https://dnf.qq.com/cp/a/');
      expect(initial['p_skey'], 'v1');

      final header = jar.buildCookieHeaderForUrl('https://dnf.qq.com/cp/a/');
      expect(header, 'p_skey=v1');

      // Mutate via setCookie -> cached host view must refresh immediately
      jar.setCookie(
        const StoredCookie(name: 'p_skey', value: 'v2_fresh', domain: '.qq.com'),
      );
      expect(jar.getCookiesMapForUrl('https://dnf.qq.com/cp/a/')['p_skey'], 'v2_fresh');

      // Delete via empty value & clear -> cached host view must drop removed cookie
      jar.setCookie(
        const StoredCookie(name: 'p_skey', value: '', domain: '.qq.com'),
      );
      expect(jar.getCookiesMapForUrl('https://dnf.qq.com/cp/a/'), isNot(contains('p_skey')));
      await jar.clear();
      expect(jar.getCookiesMapForUrl('https://dnf.qq.com/cp/a/'), isEmpty);
    });

    test('parseTencentApiResponse exposes decoded data map without re-parsing and classifies single-pass patterns', () {
      final ok = parseTencentApiResponse(
        '{"flowRet":{"iRet":"0","sMsg":"ok"},"modRet":{"iRet":"0","sMsg":"成功","sPackageName":"增幅器×5"}}',
        200,
      );
      expect(ok.outcome, StepOutcome.success);
      expect(ok.data, isNotNull);
      expect((ok.data!['modRet'] as Map)['sPackageName'], '增幅器×5');
      expect(ok.rewards, contains('增幅器×5'));

      expect(
        parseTencentApiResponse('{"ret":-1,"msg":"请先登录账号"}', 200).outcome,
        StepOutcome.authExpired,
      );
      expect(
        parseTencentApiResponse('{"ret":-1,"msg":"不能重复领取该奖励"}', 200).outcome,
        StepOutcome.alreadyClaimed,
      );
      expect(
        parseTencentApiResponse('{"ret":-1,"msg":"抱歉，当前角色不满足活动资格"}', 200).outcome,
        StepOutcome.notQualified,
      );
      expect(
        parseTencentApiResponse('{"ret":-1,"msg":"操作太快，系统繁忙"}', 200).outcome,
        StepOutcome.rateLimited,
      );
    });

    test('RunSummary.resultsForActivity groups results in O(1) lookup map', () {
      StepExecutionResult makeRes(String actId, String stepId) => StepExecutionResult(
        stepId: stepId,
        stepName: stepId,
        activityId: actId,
        activityName: actId,
        outcome: StepOutcome.success,
        retCode: '0',
        message: 'ok',
        rewards: const [],
        rawPreview: '',
        durationMs: 5,
        timestamp: '2027-01-01T00:00:00Z',
      );

      final summary = RunSummary(
        runId: 'r1',
        startedAt: '2027-01-01T00:00:00Z',
        finishedAt: '2027-01-01T00:00:01Z',
        accountUin: '10001',
        totalSteps: 3,
        successCount: 3,
        alreadyClaimedCount: 0,
        notQualifiedCount: 0,
        errorCount: 0,
        authExpired: false,
        rewards: const [],
        results: [
          makeRes('act-a', 's1'),
          makeRes('act-b', 's2'),
          makeRes('act-a', 's3'),
        ],
      );

      expect(
        summary.resultsForActivity('act-a').map((r) => r.stepId).toList(),
        ['s1', 's3'],
      );
      expect(
        summary.resultsForActivity('act-b').map((r) => r.stepId).toList(),
        ['s2'],
      );
      expect(summary.resultsForActivity('missing'), isEmpty);
    });

    test('FileLogger coalesces burst writes in order and flushes deterministically', () async {
      final dir = await Directory.systemTemp.createTemp('dnf_batch_logger_');
      addTearDown(() => dir.delete(recursive: true));

      final logger = FileLogger(logDirPath: dir.path);
      await logger.startRunLog('Batch Coalesce Test');
      for (var i = 0; i < 30; i++) {
        // Queue rapid synchronous burst without awaiting each write
        unawaited(
          logger.appendRunEvent(
            RunLogEvent(
              runId: 'r-burst',
              level: RunLogLevel.info,
              timestamp: '2027-01-01T00:00:$i',
              stepName: 'step-$i',
              message: 'line-$i',
            ),
          ),
        );
      }
      unawaited(logger.logApp('TEST', 'tail-marker'));
      await logger.flush();

      final runLines = await File('${dir.path}${Platform.pathSeparator}latest-run.log').readAsLines();
      final appLines = await File('${dir.path}${Platform.pathSeparator}app.log').readAsLines();
      // Header + 30 run events
      expect(runLines.length, 31);
      expect(runLines[1], contains('line-0'));
      expect(runLines.last, contains('line-29'));
      // 30 run events + 1 app log line
      expect(appLines.length, 31);
      expect(appLines.last, contains('tail-marker'));

      await logger.clear();
      expect(File('${dir.path}${Platform.pathSeparator}latest-run.log').existsSync(), isFalse);
    });

    test('AppTheme caches canonical light/dark ThemeData instances and AppController scopes appViewState', () async {
      expect(identical(AppTheme.light(), AppTheme.light()), isTrue);
      expect(identical(AppTheme.dark(), AppTheme.dark()), isTrue);

      final dir = await Directory.systemTemp.createTemp('dnf_listenables_');
      addTearDown(() => dir.delete(recursive: true));

      final controller = AppController();
      addTearDown(controller.dispose);

      var appViewEvents = 0;
      controller.appViewState.addListener(() => appViewEvents++);

      await controller.init(supportDirectory: dir, refreshRemote: false);
      expect(controller.appViewState.value.initialized, isTrue);
      expect(appViewEvents, 1);

      // Unrelated role selection updates controller listeners, NOT root MaterialApp appViewState!
      controller.selectDiscoveredArea(
        const DnfDiscoveredAreaRoles(
          regionId: '1',
          regionName: '跨一',
          areaId: '1',
          areaName: '广东一区',
          roles: [DnfRoleInfo(roleId: '1', roleName: '剑魂', roleLevel: '115')],
        ),
      );
      expect(appViewEvents, 1);

      await controller.toggleThemeMode();
      expect(controller.appViewState.value.themeMode, ThemeMode.dark);
      expect(appViewEvents, 2);
    });
  });
}
