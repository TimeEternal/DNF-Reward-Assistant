final RegExp _leadingORe = RegExp(r'^o', caseSensitive: false);
final RegExp _leadingZerosRe = RegExp(r'^0+');
final RegExp _uinDigitsRe = RegExp(r'^\d{5,15}$');
final RegExp _templatePlaceholderRe = RegExp(r'\{\{\s*([a-zA-Z0-9_]+)\s*\}\}');

int _times33Hash(String input, {required int seed}) {
  var hash = seed;
  for (var i = 0; i < input.length; i++) {
    final shifted = (hash << 5).toSigned(32);
    hash = (hash + shifted + input.codeUnitAt(i)).toSigned(32);
  }
  return hash & 0x7fffffff;
}

/// Tencent g_tk / bkn (Times33 hash) algorithm.
/// Matches JavaScript 32-bit bitwise semantics used across qq.com / game.qq.com APIs.
int computeGtk(String skeyOrPSkey) => _times33Hash(skeyOrPSkey, seed: 5381);

/// Tencent pt4_auth hash33 algorithm (initial seed = 0).
int computeHash33(String str) => _times33Hash(str, seed: 0);

/// Clean Tencent uin cookie value like "o0123456789" into "123456789".
String? normalizeUin(String? rawUin) {
  if (rawUin == null) return null;
  final trimmed = rawUin
      .trim()
      .replaceFirst(_leadingORe, '')
      .replaceFirst(_leadingZerosRe, '');
  return _uinDigitsRe.hasMatch(trimmed) ? trimmed : null;
}

/// Pick best key for g_tk calculation (prefers p_skey > skey > rv2).
String? pickGtkSecret(Map<String, String> cookies) {
  for (final key in const ['p_skey', 'skey', 'rv2']) {
    final val = cookies[key]?.trim();
    if (val != null && val.isNotEmpty) return val;
  }
  return null;
}

/// Replace `{{variable}}` placeholders in templates.
String interpolateTemplate(String input, Map<String, String> variables) {
  if (!input.contains('{{')) return input;
  return input.replaceAllMapped(_templatePlaceholderRe, (m) {
    final key = m.group(1) ?? '';
    return variables[key] ?? '';
  });
}

/// Build Tencent QQ public avatar URL from uin.
String? getQqAvatarUrl(String? uin) {
  if (uin == null || uin.trim().isEmpty) return null;
  return 'https://q1.qlogo.cn/g?b=qq&nk=${Uri.encodeQueryComponent(uin)}&s=100';
}
