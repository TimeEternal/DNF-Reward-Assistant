import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dnf_helper/data/services/activity_runner.dart';
import 'package:dnf_helper/data/services/auth_service.dart';
import 'package:dnf_helper/data/services/cookie_jar_store.dart';
import 'package:dnf_helper/data/services/direct_http_client.dart';
import 'package:dnf_helper/data/services/protocol_utils.dart';
import 'package:dnf_helper/domain/models/account_models.dart';
import 'package:dnf_helper/domain/models/activity_models.dart';
import 'package:dnf_helper/domain/models/run_models.dart';
import 'package:dnf_helper/ui/app_controller.dart';
import 'package:dnf_helper/ui/core/theme/app_theme.dart';
import 'package:dnf_helper/ui/features/dashboard/report_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('protocol_utils', () {
    test('encodeFormParams encodes query pairs and honors skipEmpty', () {
      expect(
        encodeFormParams({'a': '1 2', 'b': '', 'c': 'x&y'}),
        'a=1+2&b=&c=x%26y',
      );
      expect(
        encodeFormParams({'a': '1', 'b': '', 'c': '2'}, skipEmpty: true),
        'a=1&c=2',
      );
    });

    test('parseDynamicInt and parseDynamicBool handle heterogeneous JSON values', () {
      expect(parseDynamicInt(42), 42);
      expect(parseDynamicInt(3.9), 3);
      expect(parseDynamicInt(' 108 '), 108);
      expect(parseDynamicInt('bad'), isNull);

      expect(parseDynamicBool(true), isTrue);
      expect(parseDynamicBool(1), isTrue);
      expect(parseDynamicBool(0), isFalse);
      expect(parseDynamicBool('TRUE'), isTrue);
      expect(parseDynamicBool('1'), isTrue);
      expect(parseDynamicBool('false'), isFalse);
    });

    test('normalizeHelperUin strips QC prefix and preserves numeric QQ', () {
      expect(normalizeHelperUin('123456789'), '123456789');
      expect(normalizeHelperUin('QC:ABCDEF12'), 'ABCDEF12');
      expect(normalizeHelperUin('qc:xyz'), 'xyz');
      expect(normalizeHelperUin('  '), '');
    });

    test('extractOrigin falls back safely for malformed URLs', () {
      expect(
        extractOrigin('https://x6m5.ams.game.qq.com/ide/?a=1'),
        'https://x6m5.ams.game.qq.com',
      );
      expect(extractOrigin('not a url'), 'https://dnf.qq.com');
    });

    test('extractQcCredentials reads QQ Connect cookies from jar', () {
      final jar = CookieJarStore();
      expect(extractQcCredentials(jar), isNull);
      jar.setCookies(const [
        StoredCookie(name: 'openid', value: 'OID1', domain: '.dnf.qq.com'),
        StoredCookie(name: 'access_token', value: 'TOK1', domain: '.dnf.qq.com'),
        StoredCookie(name: 'appid', value: '101491592', domain: '.dnf.qq.com'),
      ]);
      final qc = extractQcCredentials(jar);
      expect(qc, isNotNull);
      expect(qc!.openid, 'OID1');
      expect(qc.accessToken, 'TOK1');
      expect(qc.acctype, 'qc');
    });

    test('extractMomentIdFromPayload skips 0 and resolves nested moment objects', () {
      expect(
        extractMomentIdFromPayload({
          'data': {
            'moments': [
              {'momentId': '0'},
              {
                'moment': {'id': '987654'},
              },
            ],
          },
        }),
        '987654',
      );
      expect(extractMomentIdFromPayload({'data': []}), isNull);
    });

    test('decodeJsonObjectOrError falls back cleanly on non-JSON body', () {
      expect(decodeJsonObjectOrError('{"returnCode":0}')['returnCode'], 0);
      final err = decodeJsonObjectOrError(
        '<html>bad gateway</html>',
        includeResult: true,
      );
      expect(err['returnCode'], -1);
      expect(err['result'], -1);
      expect(err['returnMsg'], '<html>bad gateway</html>');
    });
  });

  group('CookieJarStore hardening', () {
    test('more specific domain always wins regardless of insertion order', () {
      final jar = CookieJarStore();
      // Insert more specific cookies BEFORE broader wildcard cookies.
      jar.setCookies(const [
        StoredCookie(name: 'p_skey', value: 'host_exact', domain: 'dnf.qq.com'),
        StoredCookie(name: 'p_skey', value: 'sub_wildcard', domain: '.dnf.qq.com'),
        StoredCookie(name: 'p_skey', value: 'root_wildcard', domain: '.qq.com'),
        StoredCookie(
          name: 'p_skey',
          value: 'ams_specific',
          domain: 'comm.ams.game.qq.com',
        ),
      ]);

      final dnfMap = jar.getCookiesMapForUrl('https://dnf.qq.com/cp/test/');
      expect(dnfMap['p_skey'], 'host_exact');

      final amsMap = jar.getCookiesMapForUrl('https://comm.ams.game.qq.com/ide/');
      expect(amsMap['p_skey'], 'ams_specific');
    });

    test('absorbSetCookies removes cookie even when path is empty', () {
      final jar = CookieJarStore();
      jar.setCookie(
        const StoredCookie(name: 'skey', value: 'alive', domain: 'dnf.qq.com'),
      );
      expect(jar.count, 1);

      final expireCookie = Cookie('skey', '')
        ..domain = 'dnf.qq.com'
        ..path = ''
        ..maxAge = 0;
      jar.absorbSetCookies(Uri.parse('https://dnf.qq.com/'), [expireCookie]);
      expect(jar.count, 0);
    });
  });

  group('activity_runner hardening', () {
    test('cancelling during retry backoff aborts before next HTTP attempt', () async {
      final cancelToken = CancelToken();
      var attempts = 0;

      final summary = await runActivitiesBatch(
        account: const AccountProfile(uin: '10001'),
        activities: const [
          ActivityConfig(
            id: 'act-retry',
            name: '重试测试',
            createdAt: '2026-12-01T00:00:00Z',
            updatedAt: '2026-12-01T00:00:00Z',
            steps: [
              ActivityStep(
                id: 's1',
                name: '步骤1',
                maxRetries: 2,
                kind: StepKind.http,
                http: HttpStepConfig(url: 'https://example.com', method: 'GET'),
              ),
            ],
          ),
        ],
        settings: const AppSettings(minDelayMs: 0, maxDelayMs: 0),
        cookieResolver: CookieJarResolver(CookieJarStore()),
        cancelToken: cancelToken,
        sleep: (_) async {
          cancelToken.cancel();
        },
        fetcher: (url, {required method, required headers, body, followRedirects = true}) async {
          attempts++;
          return HttpResponseData(
            statusCode: 429,
            bytes: Uint8List.fromList(utf8.encode('{"ret":429,"msg":"系统繁忙"}')),
            headers: const {},
          );
        },
      );

      expect(attempts, 1);
      expect(summary.totalSteps, 0);
    });

    test('stopOnAuthExpired advances progress past skipped steps in activity', () async {
      final progressEvents = <(int, int)>[];

      final summary = await runActivitiesBatch(
        account: const AccountProfile(uin: '10001'),
        activities: const [
          ActivityConfig(
            id: 'act-auth',
            name: '登录态失效测试',
            createdAt: '2026-12-01T00:00:00Z',
            updatedAt: '2026-12-01T00:00:00Z',
            steps: [
              ActivityStep(
                id: 's1',
                name: '步骤1',
                kind: StepKind.http,
                http: HttpStepConfig(url: 'https://example.com/1', method: 'GET'),
              ),
              ActivityStep(
                id: 's2',
                name: '步骤2',
                kind: StepKind.http,
                http: HttpStepConfig(url: 'https://example.com/2', method: 'GET'),
              ),
              ActivityStep(
                id: 's3',
                name: '步骤3',
                kind: StepKind.http,
                http: HttpStepConfig(url: 'https://example.com/3', method: 'GET'),
              ),
            ],
          ),
        ],
        settings: const AppSettings(
          minDelayMs: 0,
          maxDelayMs: 0,
          stopOnAuthExpired: true,
        ),
        cookieResolver: CookieJarResolver(CookieJarStore()),
        sleep: (_) async {},
        onProgress: (done, total, _) => progressEvents.add((done, total)),
        fetcher: (url, {required method, required headers, body, followRedirects = true}) async {
          return HttpResponseData(
            statusCode: 401,
            bytes: Uint8List.fromList(utf8.encode('{"ret":401,"msg":"未登录"}')),
            headers: const {},
          );
        },
      );

      expect(summary.authExpired, isTrue);
      expect(summary.totalSteps, 1);
      expect(progressEvents.last, (3, 3));
    });
  });

  group('AppController lifecycle & role selection', () {
    test('dispose before init completes safely without throwing', () {
      final controller = AppController();
      expect(controller.dispose, returnsNormally);
    });

    test('selectDiscoveredArea updates roles, message, and notifies listeners', () async {
      final dir = await Directory.systemTemp.createTemp('dnf_role_select_');
      addTearDown(() => dir.delete(recursive: true));

      final controller = AppController();
      addTearDown(controller.dispose);
      await controller.init(supportDirectory: dir, refreshRemote: false);

      var notifications = 0;
      controller.addListener(() => notifications++);
      controller.loadingRoles = true;
      controller.selectDiscoveredArea(
        const DnfDiscoveredAreaRoles(
          regionId: '1',
          regionName: '广东',
          areaId: '101',
          areaName: '广东一区',
          roles: [DnfRoleInfo(roleId: '999', roleName: '剑魂', roleLevel: '110')],
        ),
      );

      expect(controller.loadingRoles, isFalse);
      expect(controller.roles.single.roleName, '剑魂');
      expect(controller.roleMessage, contains('广东一区'));
      expect(notifications, greaterThan(0));
    });
  });

  testWidgets('ReportSheetContent filter pills immediately filter logs inside dialog', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('dnf_report_sheet_');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    final controller = AppController();
    addTearDown(controller.dispose);
    await tester.runAsync(
      () => controller.init(supportDirectory: dir, refreshRemote: false),
    );

    controller.logs.addAll(const [
      RunLogEvent(
        runId: 'r1',
        level: RunLogLevel.info,
        timestamp: '2026-12-27T12:00:01',
        stepName: '初始化',
        message: '普通信息日志',
      ),
      RunLogEvent(
        runId: 'r1',
        level: RunLogLevel.success,
        timestamp: '2026-12-27T12:00:02',
        stepName: '领奖步骤',
        message: '成功领取黑钻',
      ),
      RunLogEvent(
        runId: 'r1',
        level: RunLogLevel.error,
        timestamp: '2026-12-27T12:00:03',
        stepName: '异常步骤',
        message: '接口返回超时',
      ),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => FilledButton(
              onPressed: () {
                showDialog<void>(
                  context: ctx,
                  builder: (_) => Dialog(
                    child: SizedBox(
                      width: 420,
                      height: 600,
                      child: ReportSheetContent(
                        controller: controller,
                        isSideDrawer: true,
                        onRunAll: () {},
                      ),
                    ),
                  ),
                );
              },
              child: const Text('打开战报'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开战报'));
    await tester.pumpAndSettle();

    expect(find.text('普通信息日志'), findsOneWidget);
    expect(find.text('成功领取黑钻'), findsOneWidget);
    expect(find.text('接口返回超时'), findsOneWidget);

    await tester.tap(find.text('成功'));
    await tester.pumpAndSettle();
    expect(find.text('成功领取黑钻'), findsOneWidget);
    expect(find.text('普通信息日志'), findsNothing);
    expect(find.text('接口返回超时'), findsNothing);

    await tester.tap(find.text('异常'));
    await tester.pumpAndSettle();
    expect(find.text('接口返回超时'), findsOneWidget);
    expect(find.text('成功领取黑钻'), findsNothing);

    await tester.tap(find.text('全部 (3)'));
    await tester.pumpAndSettle();
    expect(find.text('普通信息日志'), findsOneWidget);
    expect(find.text('成功领取黑钻'), findsOneWidget);
    expect(find.text('接口返回超时'), findsOneWidget);
  });
}
