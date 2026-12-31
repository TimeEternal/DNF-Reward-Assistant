import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../domain/models/account_models.dart';
import 'cookie_jar_store.dart';

/// XXTEA key extracted from DNF Helper Android `GameHelperBuildConfig` (`netTeaKey`).
const String kDnfHelperNetTeaKey = '502ccc35a0e27a28';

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

const int _xxteaDelta = 0x9e3779b9;

List<int> _toUint32List(Uint8List data, {required bool includeLength}) {
  final length = data.length;
  final n = (length + 3) >> 2;
  final result = List<int>.filled(includeLength ? n + 1 : n, 0);
  if (includeLength) {
    result[n] = length;
  }
  for (var i = 0; i < length; i++) {
    result[i >> 2] = (result[i >> 2] | (data[i] << ((i & 3) << 3))) & 0xffffffff;
  }
  return result;
}

Uint8List _toByteList(List<int> data, {required bool includeLength}) {
  var n = data.length << 2;
  if (includeLength) {
    if (data.isEmpty) return Uint8List(0);
    final m = data.last;
    final maxLen = (data.length - 1) << 2;
    if (m < 0 || m > maxLen) return Uint8List(0);
    n = m;
  }
  final out = Uint8List(n);
  for (var i = 0; i < n; i++) {
    out[i] = (data[i >> 2] >>> ((i & 3) << 3)) & 0xff;
  }
  return out;
}

/// Standard little-endian XXTEA encryption matching `com.tencent.common.util.i0`.
Uint8List xxteaEncrypt(Uint8List data, Uint8List key) {
  if (data.isEmpty) return Uint8List(0);
  final v = _toUint32List(data, includeLength: true);
  final rawKey = _toUint32List(key, includeLength: false);
  final k = rawKey.length < 4
      ? [...rawKey, ...List<int>.filled(4 - rawKey.length, 0)]
      : rawKey;
  final n = v.length - 1;
  if (n < 1) return data;

  var z = v[n];
  var y = v[0];
  var sum = 0;
  var q = 6 + 52 ~/ (n + 1);
  while (q-- > 0) {
    sum = (sum + _xxteaDelta) & 0xffffffff;
    final e = (sum >>> 2) & 3;
    for (var p = 0; p < n; p++) {
      y = v[p + 1];
      final mx =
          ((((z >>> 5) ^ ((y << 2) & 0xffffffff)) +
                  ((y >>> 3) ^ ((z << 4) & 0xffffffff))) &
              0xffffffff) ^
          ((((sum ^ y) & 0xffffffff) + ((k[(p & 3) ^ e] ^ z) & 0xffffffff)) &
              0xffffffff);
      z = v[p] = (v[p] + mx) & 0xffffffff;
    }
    y = v[0];
    final mx =
        ((((z >>> 5) ^ ((y << 2) & 0xffffffff)) +
                ((y >>> 3) ^ ((z << 4) & 0xffffffff))) &
            0xffffffff) ^
        ((((sum ^ y) & 0xffffffff) + ((k[(n & 3) ^ e] ^ z) & 0xffffffff)) &
            0xffffffff);
    z = v[n] = (v[n] + mx) & 0xffffffff;
  }
  return _toByteList(v, includeLength: false);
}

/// Standard little-endian XXTEA decryption matching `com.tencent.common.util.i0`.
Uint8List xxteaDecrypt(Uint8List data, Uint8List key) {
  if (data.isEmpty) return Uint8List(0);
  final v = _toUint32List(data, includeLength: false);
  final rawKey = _toUint32List(key, includeLength: false);
  final k = rawKey.length < 4
      ? [...rawKey, ...List<int>.filled(4 - rawKey.length, 0)]
      : rawKey;
  final n = v.length - 1;
  if (n < 1) return Uint8List(0);

  var z = v[n];
  var y = v[0];
  final q = 6 + 52 ~/ (n + 1);
  var sum = (q * _xxteaDelta) & 0xffffffff;
  while (sum != 0) {
    final e = (sum >>> 2) & 3;
    for (var p = n; p > 0; p--) {
      z = v[p - 1];
      final mx =
          ((((z >>> 5) ^ ((y << 2) & 0xffffffff)) +
                  ((y >>> 3) ^ ((z << 4) & 0xffffffff))) &
              0xffffffff) ^
          ((((sum ^ y) & 0xffffffff) + ((k[(p & 3) ^ e] ^ z) & 0xffffffff)) &
              0xffffffff);
      y = v[p] = (v[p] - mx) & 0xffffffff;
    }
    z = v[n];
    final mx =
        ((((z >>> 5) ^ ((y << 2) & 0xffffffff)) +
                ((y >>> 3) ^ ((z << 4) & 0xffffffff))) &
            0xffffffff) ^
        ((((sum ^ y) & 0xffffffff) + ((k[e] ^ z) & 0xffffffff)) & 0xffffffff);
    y = v[0] = (v[0] - mx) & 0xffffffff;
    sum = (sum - _xxteaDelta) & 0xffffffff;
  }
  return _toByteList(v, includeLength: true);
}

bool _looksLikePlaintextJson(Uint8List bytes) {
  for (final b in bytes) {
    if (b == 0x20 || b == 0x09 || b == 0x0a || b == 0x0d) continue;
    return b == 0x7b || b == 0x5b;
  }
  return false;
}

/// Decodes a DNF Helper XXTEA-encrypted (and optionally gzipped) API response.
/// Falls back to UTF-8 decoding if [bytes] is already plaintext JSON or decryption yields empty output.
String decodeHelperEncryptedResponse(
  Uint8List bytes,
  Map<String, String> headers,
) {
  if (bytes.isEmpty) return '';
  if (_looksLikePlaintextJson(bytes)) {
    return utf8.decode(bytes, allowMalformed: true);
  }
  final keyBytes = Uint8List.fromList(utf8.encode(kDnfHelperNetTeaKey));
  var plain = xxteaDecrypt(bytes, keyBytes);
  if (plain.isEmpty) {
    return utf8.decode(bytes, allowMalformed: true);
  }
  final isGzipHeader = (headers['gh-gzip'] ?? '').toLowerCase() == 'true';
  final hasGzipMagic =
      plain.length >= 2 && plain[0] == 0x1f && plain[1] == 0x8b;
  if (isGzipHeader || hasGzipMagic) {
    try {
      plain = Uint8List.fromList(gzip.decode(plain));
    } catch (_) {}
  }
  return utf8.decode(plain, allowMalformed: true);
}
