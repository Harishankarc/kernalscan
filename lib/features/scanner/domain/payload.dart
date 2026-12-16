import 'code_format.dart';

/// What a decoded value *looks like*. Classification never changes the
/// stored value and never triggers an action on its own.
sealed class Payload {
  const Payload(this.raw);
  final String raw;

  /// Payloads that carry secrets (Wi-Fi passwords, one-time-password seeds).
  /// They are masked on screen and not saved unless the user opts in.
  bool get isSensitive => false;

  static Payload classify(String raw) {
    final link = WebLink.tryParse(raw);
    if (link != null) return link;
    final wifi = WifiPayload.tryParse(raw);
    if (wifi != null) return wifi;
    if (raw.trimLeft().toLowerCase().startsWith('otpauth://')) {
      return OneTimePasswordPayload(raw);
    }
    return TextPayload(raw);
  }
}

class TextPayload extends Payload {
  const TextPayload(super.raw);
}

/// A validated http(s) link. Anything else (javascript:, tel:, file:, custom
/// schemes, malformed URLs) is treated as plain text.
class WebLink extends Payload {
  const WebLink._(super.raw, this.uri, {required this.warnings});

  final Uri uri;
  final List<String> warnings;

  String get host => uri.host;

  /// Full destination shown before opening.
  String get destination => uri.toString();

  static final _controlOrSpace = RegExp(r'[\x00-\x20\x7F]');

  static WebLink? tryParse(String raw) {
    // The raw value must be exactly a URL: no surrounding or embedded
    // whitespace/control characters (a line break could hide a second URL).
    if (raw.isEmpty || _controlOrSpace.hasMatch(raw)) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return null;
    if (!uri.hasAuthority || uri.host.isEmpty) return null;
    if (uri.host.contains('..') || uri.host.startsWith('.')) return null;
    final warnings = <String>[];
    if (uri.userInfo.isNotEmpty) {
      warnings.add(
        'The link contains “${uri.userInfo}@” before the address. '
        'It really goes to ${uri.host}.',
      );
    }
    if (scheme == 'http') {
      warnings.add('Not encrypted (http).');
    }
    if (uri.host.runes.any((r) => r > 0x7F) || uri.host.contains('xn--')) {
      warnings.add('The address uses international characters. Check it.');
    }
    if (RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(uri.host)) {
      warnings.add('The address is a numeric IP, not a name.');
    }
    return WebLink._(raw, uri, warnings: warnings);
  }
}

/// Wi-Fi network QR (`WIFI:T:WPA;S:name;P:secret;H:false;;`).
class WifiPayload extends Payload {
  const WifiPayload(
    super.raw, {
    required this.ssid,
    required this.password,
    required this.security,
    required this.hidden,
  });

  final String ssid;
  final String? password;
  final String security;
  final bool hidden;

  @override
  bool get isSensitive => password != null && password!.isNotEmpty;

  static WifiPayload? tryParse(String raw) {
    if (!raw.toUpperCase().startsWith('WIFI:')) return null;
    final fields = <String, String>{};
    final body = raw.substring(5);
    var i = 0;
    while (i < body.length) {
      final colon = body.indexOf(':', i);
      if (colon < 0) break;
      final key = body.substring(i, colon).toUpperCase();
      final value = StringBuffer();
      var j = colon + 1;
      while (j < body.length && body[j] != ';') {
        if (body[j] == r'\' && j + 1 < body.length) {
          value.write(body[j + 1]);
          j += 2;
        } else {
          value.write(body[j]);
          j++;
        }
      }
      if (key.isNotEmpty) fields[key] = value.toString();
      i = j + 1;
      if (i < body.length && body[i] == ';') break;
    }
    final ssid = fields['S'];
    if (ssid == null) return null;
    return WifiPayload(
      raw,
      ssid: ssid,
      password: fields['P'],
      security: (fields['T'] ?? 'nopass').toUpperCase(),
      hidden: (fields['H'] ?? '').toLowerCase() == 'true',
    );
  }
}

class OneTimePasswordPayload extends Payload {
  const OneTimePasswordPayload(super.raw);
  @override
  bool get isSensitive => true;
}

/// Text safe to show in lists for a possibly sensitive value.
String maskedPreview(String raw) {
  final p = Payload.classify(raw);
  return switch (p) {
    WifiPayload(:final ssid, :final password) =>
      'Wi-Fi “$ssid”${password == null || password.isEmpty ? '' : ' · password hidden'}',
    OneTimePasswordPayload() => 'One-time password setup · hidden',
    _ => raw,
  };
}

/// iOS reports UPC-A as a 13-digit EAN-13 starting with 0. Returns the
/// 12-digit UPC-A representation, labelled separately; the stored value is
/// never changed.
String? upcAAlternate(String value, CodeFormat format) {
  if (format != CodeFormat.ean13) return null;
  if (value.length != 13 || !value.startsWith('0')) return null;
  if (!RegExp(r'^\d{13}$').hasMatch(value)) return null;
  return value.substring(1);
}
