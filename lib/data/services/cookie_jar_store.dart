import 'dart:convert';
import 'dart:io';

import '../../domain/models/account_models.dart';

class StoredCookie {
  const StoredCookie({
    required this.name,
    required this.value,
    required this.domain,
    this.path = '/',
    this.secure = false,
    this.httpOnly = false,
    this.expiresAtEpochSec,
  });

  final String name;
  final String value;
  final String domain; // e.g. ".qq.com" or "dnf.qq.com"
  final String path;
  final bool secure;
  final bool httpOnly;
  final int? expiresAtEpochSec;

  bool get isExpired {
    if (expiresAtEpochSec == null) return false;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return nowSec > expiresAtEpochSec!;
  }

  String get key => '${domain.toLowerCase()}|$path|$name';

  bool matchesHost(String host) {
    final target = host.toLowerCase();
    final dom = domain.toLowerCase();
    if (dom.startsWith('.')) {
      final bare = dom.substring(1);
      return target == bare || target.endsWith(dom);
    }
    return target == dom || target.endsWith('.$dom');
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'value': value,
        'domain': domain,
        'path': path,
        'secure': secure,
        'httpOnly': httpOnly,
        if (expiresAtEpochSec != null) 'expiresAtEpochSec': expiresAtEpochSec,
      };

  factory StoredCookie.fromJson(Map<String, dynamic> json) => StoredCookie(
        name: (json['name'] ?? '').toString(),
        value: (json['value'] ?? '').toString(),
        domain: (json['domain'] ?? '').toString(),
        path: (json['path'] ?? '/').toString(),
        secure: json['secure'] == true,
        httpOnly: json['httpOnly'] == true,
        expiresAtEpochSec: json['expiresAtEpochSec'] is num
            ? (json['expiresAtEpochSec'] as num).toInt()
            : null,
      );
}

/// Persistent local cookie jar stored strictly on device.
class CookieJarStore {
  CookieJarStore({this.filePath});

  final String? filePath;
  final Map<String, StoredCookie> _cookies = {};
  final Map<String, Map<String, String>> _hostCookieCache = {};
  int? _cacheValidUntilSec;
  Future<void> _writes = Future.value();

  static final RegExp asciiCookieValueRe = RegExp(r'^[\x20-\x7e]*$');
  static final RegExp cookieNameTokenRe =
      RegExp(r"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$");
  static final RegExp _nonDigitRe = RegExp(r'\D');

  static String formatCookieHeader(Map<String, String> cookies) {
    final parts = <String>[];
    for (final entry in cookies.entries) {
      if (entry.value.isNotEmpty &&
          cookieNameTokenRe.hasMatch(entry.key) &&
          asciiCookieValueRe.hasMatch(entry.value)) {
        parts.add('${entry.key}=${entry.value}');
      }
    }
    return parts.join('; ');
  }

  void _invalidateHostCache() {
    _hostCookieCache.clear();
    _cacheValidUntilSec = null;
  }

  Future<void> load() async {
    final path = filePath;
    if (path == null) return;
    final file = File(path);
    if (!await file.exists()) return;
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _cookies.clear();
        for (final item in decoded.whereType<Map<String, dynamic>>()) {
          final c = StoredCookie.fromJson(item);
          if (c.name.isNotEmpty && c.domain.isNotEmpty && !c.isExpired) {
            _cookies[c.key] = c;
          }
        }
        _invalidateHostCache();
      }
    } catch (_) {
      // Ignore corrupt cookie file
    }
  }

  Future<void> save() async {
    final path = filePath;
    if (path == null) return;
    final file = File(path);
    final body = const JsonEncoder.withIndent('  ').convert(exportCookiesJson());
    final write = _writes.then((_) async {
      await file.parent.create(recursive: true);
      final temp = File('$path.tmp');
      await temp.writeAsString(body, flush: true);
      await temp.rename(path);
    });
    _writes = write.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    await write;
  }

  Future<void> replaceCookies(Iterable<StoredCookie> cookies) async {
    final previous = getAllCookies();
    _cookies.clear();
    _invalidateHostCache();
    setCookies(cookies);
    try {
      await save();
    } catch (_) {
      _cookies.clear();
      _invalidateHostCache();
      setCookies(previous);
      rethrow;
    }
  }

  int get count => _cookies.values.where((c) => !c.isExpired).length;

  List<StoredCookie> getAllCookies() =>
      _cookies.values.where((c) => !c.isExpired).toList(growable: false);

  List<Map<String, dynamic>> exportCookiesJson() =>
      getAllCookies().map((c) => c.toJson()).toList(growable: false);

  void setCookie(StoredCookie cookie) {
    if (cookie.name.isEmpty || cookie.domain.isEmpty) return;
    if (cookie.value.isEmpty) {
      _cookies.remove(cookie.key);
    } else {
      _cookies[cookie.key] = cookie;
    }
    _invalidateHostCache();
  }

  void setCookies(Iterable<StoredCookie> cookies) {
    for (final c in cookies) {
      setCookie(c);
    }
  }

  /// Capture `Set-Cookie` headers from an HTTP response into the jar.
  void absorbSetCookies(Uri requestUri, List<Cookie> responseCookies) {
    final sevenDaysLater =
        DateTime.now().millisecondsSinceEpoch ~/ 1000 + 7 * 24 * 3600;
    for (final c in responseCookies) {
      final rawDomain = (c.domain?.trim().isNotEmpty ?? false)
          ? c.domain!.trim()
          : requestUri.host;
      final path = c.path?.isNotEmpty == true ? c.path! : '/';
      final exp = c.expires != null
          ? c.expires!.millisecondsSinceEpoch ~/ 1000
          : (c.maxAge != null
              ? DateTime.now().millisecondsSinceEpoch ~/ 1000 + c.maxAge!
              : sevenDaysLater);
      if (c.value.isEmpty || (c.maxAge != null && c.maxAge! <= 0)) {
        _cookies.remove('${rawDomain.toLowerCase()}|$path|${c.name}');
        _invalidateHostCache();
        continue;
      }
      setCookie(
        StoredCookie(
          name: c.name,
          value: c.value,
          domain: rawDomain,
          path: path,
          secure: c.secure,
          httpOnly: c.httpOnly,
          expiresAtEpochSec: exp,
        ),
      );
    }
  }

  static int _compareDomainSpecificity(StoredCookie a, StoredCookie b) {
    final aWildcard = a.domain.startsWith('.');
    final bWildcard = b.domain.startsWith('.');
    final aLen = aWildcard ? a.domain.length - 1 : a.domain.length;
    final bLen = bWildcard ? b.domain.length - 1 : b.domain.length;
    final cmp = aLen.compareTo(bLen);
    if (cmp != 0) return cmp;
    if (aWildcard == bWildcard) return 0;
    return aWildcard ? -1 : 1;
  }

  Map<String, String> getCookiesMapForUrl(String targetUrl) {
    final uri = Uri.tryParse(targetUrl);
    final rawHost = uri?.host.toLowerCase() ?? '';
    final targetHost = rawHost.isNotEmpty ? rawHost : 'dnf.qq.com';
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    if (_cacheValidUntilSec != null && nowSec > _cacheValidUntilSec!) {
      _invalidateHostCache();
    }
    final cached = _hostCookieCache[targetHost];
    if (cached != null) return Map<String, String>.from(cached);

    final valid = <StoredCookie>[];
    int? earliestExpiry;
    for (final c in _cookies.values) {
      final exp = c.expiresAtEpochSec;
      if (exp != null) {
        if (nowSec > exp) continue;
        if (earliestExpiry == null || exp < earliestExpiry) {
          earliestExpiry = exp;
        }
      }
      valid.add(c);
    }

    final map = <String, String>{};
    // 1. Broad .qq.com and dnf.qq.com cookies (least specific -> most specific)
    final matchedDnf = valid.where((c) => c.matchesHost('dnf.qq.com')).toList()
      ..sort(_compareDomainSpecificity);
    for (final c in matchedDnf) {
      map[c.name] = c.value;
    }
    // 2. Target host cookies (highest priority; more specific domain wins)
    if (targetHost != 'dnf.qq.com') {
      final matchedTarget =
          valid.where((c) => c.matchesHost(targetHost)).toList()
            ..sort(_compareDomainSpecificity);
      for (final c in matchedTarget) {
        map[c.name] = c.value;
      }
    }
    _cacheValidUntilSec = earliestExpiry;
    if (_hostCookieCache.length >= 64) _hostCookieCache.clear();
    _hostCookieCache[targetHost] = Map<String, String>.unmodifiable(map);
    return map;
  }

  String buildCookieHeaderForUrl(String url) =>
      formatCookieHeader(getCookiesMapForUrl(url));

  Map<String, String> getCookiesForExactDomain(String domainKeyword) {
    final lower = domainKeyword.toLowerCase();
    final map = <String, String>{};
    for (final c in _cookies.values) {
      if (c.isExpired) continue;
      if (c.domain.toLowerCase().contains(lower)) {
        map[c.name] = c.value;
      }
    }
    return map;
  }

  /// Mirror QQ Connect credentials onto `.dnf.qq.com`, `.game.qq.com`, `.dzhu.qq.com`.
  Future<void> syncQqConnectDomains({
    required QcAuthCredentials qc,
    String? numericUin,
    int ttlSeconds = 7 * 24 * 3600,
  }) async {
    final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 +
        ttlSeconds.clamp(7 * 24 * 3600, 30 * 24 * 3600);

    final basePairs = <String, String>{
      'acctype': qc.acctype,
      'openid': qc.openid,
      'access_token': qc.accessToken,
      'appid': qc.appid,
    };

    for (final domain in const ['.dnf.qq.com', '.game.qq.com']) {
      for (final entry in basePairs.entries) {
        setCookie(
          StoredCookie(
            name: entry.key,
            value: entry.value,
            domain: domain,
            secure: true,
            expiresAtEpochSec: exp,
          ),
        );
      }
    }

    final cleanUin = (numericUin ?? '').replaceAll(_nonDigitRe, '');
    final dzhuPairs = <String, String>{
      'acctype': qc.acctype,
      'openid': qc.openid,
      'openId': qc.openid,
      'appOpenid': qc.openid,
      'appOpenId': qc.openid,
      'access_token': qc.accessToken,
      'accessToken': qc.accessToken,
      'appid': qc.appid,
      'appId': qc.appid,
      if (cleanUin.isNotEmpty) 'uin': 'o0$cleanUin',
    };
    for (final entry in dzhuPairs.entries) {
      setCookie(
        StoredCookie(
          name: entry.key,
          value: entry.value,
          domain: '.dzhu.qq.com',
          secure: true,
          expiresAtEpochSec: exp,
        ),
      );
    }
    await save();
  }

  Future<void> clear() => replaceCookies(const []);
}
