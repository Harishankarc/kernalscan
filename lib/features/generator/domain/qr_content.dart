import '../../scanner/domain/payload.dart';

enum QrKind { text, link, wifi }

enum WifiSecurity {
  wpa('WPA', 'WPA2/3'),
  wep('WEP', 'WEP'),
  none('nopass', 'None');

  const WifiSecurity(this.code, this.label);
  final String code;
  final String label;
}

/// Escapes a value for the `WIFI:` QR format (backslash before \ ; , : ").
String escapeWifiField(String s) =>
    s.replaceAllMapped(RegExp(r'([\\;,:"])'), (m) => '\\${m[1]}');

String buildWifiPayload({
  required String ssid,
  required String password,
  required WifiSecurity security,
  bool hidden = false,
}) {
  final b = StringBuffer('WIFI:T:${security.code};S:${escapeWifiField(ssid)};');
  if (security != WifiSecurity.none) {
    b.write('P:${escapeWifiField(password)};');
  }
  if (hidden) b.write('H:true;');
  b.write(';');
  return b.toString();
}

/// Validation message for generator input, or null when it can be encoded.
String? validateQrInput(QrKind kind, String primary, {String password = ''}) {
  switch (kind) {
    case QrKind.text:
      if (primary.isEmpty) return 'Enter some text.';
    case QrKind.link:
      if (WebLink.tryParse(primary) == null) {
        return 'Enter a full http:// or https:// address without spaces.';
      }
    case QrKind.wifi:
      if (primary.isEmpty) return 'Enter the network name.';
  }
  // QR version 40, byte mode, level M holds 2331 bytes.
  if (primary.length + password.length > 2000) {
    return 'Too long for a reliably scannable QR code (max ~2000 characters).';
  }
  return null;
}
