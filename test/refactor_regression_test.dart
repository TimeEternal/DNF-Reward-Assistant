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

class _LocalHostRedirectOverrides extends HttpOverrides {
  _LocalHostRedirectOverrides(this.port);
  final int port;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _RedirectClient(super.createHttpClient(context), port);
}

class _RedirectClient extends Fake implements HttpClient {
  _RedirectClient(this.delegate, this.port);
  final HttpClient delegate;
  final int port;

  @override
  set connectionTimeout(Duration? value) => delegate.connectionTimeout = value;
  @override
  set idleTimeout(Duration value) => delegate.idleTimeout = value;
  @override
  set autoUncompress(bool value) => delegate.autoUncompress = value;
  @override
  set findProxy(String Function(Uri)? value) => delegate.findProxy = value;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    if (url.host == '127.0.0.1') return delegate.openUrl(method, url);
    if (url.host == 'api.dnfhelper.qq.com' && url.path == '/user/login') {
      return delegate.openUrl(method, Uri.http('127.0.0.1:$port', url.path));
    }
    throw StateError('Unexpected host: ${url.host}${url.path}');
  }

  @override
  void close({bool force = false}) => delegate.close(force: force);
}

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

    test('xxteaEncrypt/xxteaDecrypt roundtrip covers empty, short, and UTF-8 payloads', () {
      final key = Uint8List.fromList(utf8.encode(kDnfHelperNetTeaKey));
      for (final sample in ['', 'a', '12345678', 'openid=abc&name=地下城与勇士助手']) {
        final plain = Uint8List.fromList(utf8.encode(sample));
        final enc = xxteaEncrypt(plain, key);
        if (sample.isEmpty) {
          expect(enc, isEmpty);
          expect(xxteaDecrypt(enc, key), isEmpty);
        } else {
          expect(enc, isNot(equals(plain)));
          expect(utf8.decode(xxteaDecrypt(enc, key)), sample);
        }
      }
    });

    test('decodeHelperEncryptedResponse handles XXTEA, XXTEA+gzip, and plaintext JSON', () {
      final key = Uint8List.fromList(utf8.encode(kDnfHelperNetTeaKey));
      const payload = '{"returnCode":0,"data":{"userName":"冒险家"}}';
      final plainBytes = Uint8List.fromList(utf8.encode(payload));

      // XXTEA-encrypted JSON
      final encrypted = xxteaEncrypt(plainBytes, key);
      expect(decodeHelperEncryptedResponse(encrypted, const {}), payload);

      // XXTEA + gzip
      final gzipped = Uint8List.fromList(gzip.encode(plainBytes));
      final encGzipped = xxteaEncrypt(gzipped, key);
      expect(
        decodeHelperEncryptedResponse(encGzipped, const {'gh-gzip': 'true'}),
        payload,
      );

      // Plaintext JSON fallback
      expect(decodeHelperEncryptedResponse(plainBytes, const {}), payload);
      expect(
        decodeHelperEncryptedResponse(
          Uint8List.fromList(utf8.encode('  $payload')),
          const {},
        ),
        '  $payload',
      );
    });
  });

  group('AuthService encrypted /user/login', () {
    test('returns descriptive error when returnMsg is empty string and data is empty list', () async {
      final key = Uint8List.fromList(utf8.encode(kDnfHelperNetTeaKey));
      const emptyDataResp =
          '{"result":0,"returnCode":0,"returnMsg":"","data":[]}';

      for (final encryptResponse in [false, true]) {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        server.listen((req) async {
          req.response.persistentConnection = false;
          expect(req.headers.value('content-encrypt'), isNotEmpty);
          expect(req.headers.value('accept-encrypt'), isNotEmpty);
          final reqBytes = Uint8List.fromList(
            await req.fold<List<int>>(<int>[], (a, b) => a..addAll(b)),
          );
          final form = Uri.splitQueryString(
            utf8.decode(xxteaDecrypt(reqBytes, key)),
          );
          expect(form['openid'], 'OID-TEST');
          if (encryptResponse) {
            req.response.add(
              xxteaEncrypt(Uint8List.fromList(utf8.encode(emptyDataResp)), key),
            );
          } else {
            req.response.write(emptyDataResp);
          }
          await req.response.close();
        });

        final overrides = _LocalHostRedirectOverrides(server.port);
        final res = await HttpOverrides.runWithHttpOverrides(() {
          final jar = CookieJarStore();
          final client = DirectHttpClient(cookieJar: jar);
          addTearDown(client.close);
          final service = AuthService(
            readAccount: () => const AccountProfile(),
            writeAccount: (a) async => a,
            cookieJar: jar,
            httpClient: client,
          );
          return service.exchangeForHelperCredentials(
            const OAuthTokenFragment(
              accessToken: 'AT-TEST',
              expiresIn: '7776000',
              payToken: 'PT-TEST',
              openid: 'OID-TEST',
            ),
          );
        }, overrides);

        expect(res.ok, isFalse);
        expect(res.message, contains('code=0'));
        expect(res.message, contains('空数据'));
      }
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
