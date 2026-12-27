import 'dart:convert';

import '../../domain/models/account_models.dart';
import 'cookie_jar_store.dart';

/// Encodes [params] as `application/x-www-form-urlencoded`.
///
/// Set [skipEmpty] to omit entries with empty string values.
String encodeFormParams(
  Map<String, String> params, {
  bool skipEmpty = false,
}) {
  final entries = skipEmpty
      ? params.entries.where((e) => e.value.isNotEmpty)
      : params.entries;
  return entries
      .map(
        (e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
      )
      .join('&');
}

/// Parses dynamic JSON integer values (`int`, `double`, or numeric `String`).
int? parseDynamicInt(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

/// Parses dynamic JSON boolean flags (`bool`, non-zero `num`, `'true'`/`'1'`).
bool parseDynamicBool(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final lower = value.trim().toLowerCase();
    return lower == 'true' || lower == '1';
  }
  return false;
}

/// Cleans a helper account UIN, preserving 5-15 digit QQ numbers and stripping `QC:`.
String normalizeHelperUin(String? rawUin) {
  final trimmed = (rawUin ?? '').trim();
  if (trimmed.isEmpty) return '';
  if (RegExp(r'^\d{5,15}$').hasMatch(trimmed)) return trimmed;
  return trimmed.replaceFirst(RegExp(r'^QC:', caseSensitive: false), '');
}

/// Extracts `scheme://host[:port]` origin from [urlStr], falling back to [fallback].
String extractOrigin(String urlStr, {String fallback = 'https://dnf.qq.com'}) {
  final uri = Uri.tryParse(urlStr);
  if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
    return uri.origin;
  }
  return fallback;
}

/// Extracts QQ Connect credentials from `dnf.qq.com` cookies in [cookieJar].
QcAuthCredentials? extractQcCredentials(CookieJarStore cookieJar) {
  final map = cookieJar.getCookiesMapForUrl('https://dnf.qq.com/');
  final openid = map['openid'];
  final token = map['access_token'];
  if (openid != null &&
      openid.isNotEmpty &&
      token != null &&
      token.isNotEmpty) {
    return QcAuthCredentials(
      acctype: map['acctype'] ?? 'qc',
      openid: openid,
      accessToken: token,
      appid: map['appid'] ?? kDnfQqConnectAppId,
    );
  }
  return null;
}

/// Extracts the first usable `momentId` from a DNF Helper feed API response.
String? extractMomentIdFromPayload(dynamic payload) {
  if (payload is! Map) return null;
  final data = payload['data'];
  final candidates = <dynamic>[
    if (data is Map) ...[
      data['list'],
      data['moments'],
      data['momentList'],
      data['feedList'],
      data['feeds'],
      data['items'],
    ],
    payload['list'],
    if (data is List) data,
  ];
  for (final arr in candidates) {
    if (arr is! List) continue;
    for (final entry in arr) {
      if (entry is! Map) continue;
      final nested = entry['moment'] is Map ? entry['moment'] as Map : entry;
      final id =
          (nested['momentId'] ??
                  nested['id'] ??
                  nested['iId'] ??
                  entry['momentId'] ??
                  entry['id'] ??
                  '')
              .toString()
              .trim();
      if (id.isNotEmpty && id != '0') return id;
    }
  }
  return null;
}

/// Decodes a JSON object response or returns a normalized error payload map.
Map<String, dynamic> decodeJsonObjectOrError(
  String rawText, {
  String codeKey = 'returnCode',
  String messageKey = 'returnMsg',
  bool includeResult = false,
}) {
  try {
    final decoded = jsonDecode(rawText);
    if (decoded is Map<String, dynamic>) return decoded;
  } catch (_) {}
  final preview = rawText.length > 200 ? rawText.substring(0, 200) : rawText;
  return {
    if (includeResult) 'result': -1,
    codeKey: -1,
    messageKey: preview,
  };
}
