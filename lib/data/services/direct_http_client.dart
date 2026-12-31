import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:charset/charset.dart';

import 'cookie_jar_store.dart';

class HttpResponseData {
  const HttpResponseData({
    required this.statusCode,
    required this.bytes,
    required this.headers,
  });

  final int statusCode;
  final Uint8List bytes;
  final Map<String, String> headers;

  String textUtf8() => utf8.decode(bytes, allowMalformed: true);

  String textGbkOrUtf8() {
    try {
      return gbk.decode(bytes);
    } catch (_) {
      return utf8.decode(bytes, allowMalformed: true);
    }
  }
}

typedef FetcherFn = Future<HttpResponseData> Function(
  String url, {
  required String method,
  required Map<String, String> headers,
  String? body,
  bool followRedirects,
});

/// Direct-connection HTTP client mirroring Electron's Node HTTPS + direct proxy bypass.
class DirectHttpClient {
  static const Duration _connectTimeout = Duration(seconds: 20);
  static const Duration _responseTimeout = Duration(seconds: 20);
  static const Duration _bodyReadTimeout = Duration(seconds: 30);

  DirectHttpClient({required this.cookieJar}) {
    _client = HttpClient()
      ..connectionTimeout = _connectTimeout
      ..idleTimeout = const Duration(seconds: 15)
      ..autoUncompress = true
      ..findProxy = (_) => 'DIRECT';
  }

  final CookieJarStore cookieJar;
  late final HttpClient _client;

  static final RegExp _asciiValRe = RegExp(r'^[\x20-\x7e]*$');
  static final RegExp _cookieNameRe = RegExp(r"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$");

  String buildCookieHeaderForUrl(String url) {
    final merged = cookieJar.getCookiesMapForUrl(url);
    return merged.entries
        .where(
          (e) =>
              e.value.isNotEmpty &&
              _cookieNameRe.hasMatch(e.key) &&
              _asciiValRe.hasMatch(e.value),
        )
        .map((e) => '${e.key}=${e.value}')
        .join('; ');
  }

  Future<HttpResponseData> fetch(
    String url, {
    required String method,
    required Map<String, String> headers,
    String? body,
    Uint8List? bodyBytes,
    bool followRedirects = true,
    int maxRedirects = 4,
  }) async {
    var currentUrl = url;
    var currentMethod = method.toUpperCase();
    var currentBody = body;
    Uint8List? currentBodyBytes = bodyBytes;

    for (var hop = 0; hop <= maxRedirects; hop++) {
      final uri = Uri.parse(currentUrl);
      final req = await _client.openUrl(currentMethod, uri);
      req.followRedirects = false;

      var hasExplicitCookie = false;
      for (final entry in headers.entries) {
        if (!_asciiValRe.hasMatch(entry.value)) continue;
        if (entry.key.toLowerCase() == 'cookie') {
          hasExplicitCookie = true;
        }
        req.headers.set(entry.key, entry.value);
      }

      if (!hasExplicitCookie) {
        final cookieHeader = buildCookieHeaderForUrl(currentUrl);
        if (cookieHeader.isNotEmpty) {
          req.headers.set('Cookie', cookieHeader);
        }
      }

      if (currentMethod != 'GET' && currentMethod != 'HEAD') {
        final Uint8List? payload =
            currentBodyBytes ??
            (currentBody != null
                ? Uint8List.fromList(utf8.encode(currentBody))
                : null);
        if (payload != null) {
          req.headers.contentLength = payload.length;
          req.add(payload);
        }
      }

      final res = await req.close().timeout(_responseTimeout);
      if (res.cookies.isNotEmpty) {
        cookieJar.absorbSetCookies(uri, res.cookies);
      }

      final resHeaders = <String, String>{};
      res.headers.forEach((name, values) {
        resHeaders[name.toLowerCase()] = values.join(', ');
      });

      final status = res.statusCode;
      final loc = resHeaders['location'];
      if (followRedirects &&
          loc != null &&
          loc.isNotEmpty &&
          status >= 300 &&
          status < 400 &&
          hop < maxRedirects) {
        await res.drain<void>().timeout(_responseTimeout);
        currentUrl = uri.resolve(loc).toString();
        currentMethod = 'GET';
        currentBody = null;
        currentBodyBytes = null;
        continue;
      }

      final bytes = await _readResponseBytes(res).timeout(_bodyReadTimeout);
      return HttpResponseData(
        statusCode: status,
        bytes: bytes,
        headers: resHeaders,
      );
    }

    throw HttpException('重定向次数过多: $url');
  }

  Future<Uint8List> _readResponseBytes(HttpClientResponse res) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in res) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  void close() {
    _client.close(force: true);
  }
}
