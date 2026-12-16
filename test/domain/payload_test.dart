import 'package:flutter_test/flutter_test.dart';
import 'package:kernalscan/core/theme/ks_colors.dart';
import 'package:kernalscan/features/catalog/domain/product.dart';
import 'package:kernalscan/features/scanner/domain/code_format.dart';
import 'package:kernalscan/features/scanner/domain/payload.dart';

void main() {
  group('URL validation', () {
    test('accepts plain http and https with a host', () {
      final l = WebLink.tryParse('https://example.com/');
      expect(l, isNotNull);
      expect(l!.host, 'example.com');
      expect(l.destination, 'https://example.com/');
      expect(l.warnings, isEmpty);
      expect(WebLink.tryParse('HTTPS://EXAMPLE.com/a?b=1#c'), isNotNull);
      expect(
        WebLink.tryParse('http://example.com')!.warnings,
        contains('Not encrypted (http).'),
      );
    });

    test('rejects every other scheme (treated as text)', () {
      for (final v in [
        'javascript:alert(1)',
        'tel:+15551234',
        'sms:123',
        'file:///etc/passwd',
        'ftp://example.com/',
        'data:text/html,<b>x</b>',
        'mailto:a@b.c',
        'intent://x#Intent;end',
        'example.com',
        'https://',
        'https:///path',
      ]) {
        expect(WebLink.tryParse(v), isNull, reason: v);
        expect(Payload.classify(v), isNot(isA<WebLink>()), reason: v);
      }
    });

    test('rejects whitespace or control characters anywhere', () {
      expect(WebLink.tryParse(' https://example.com/'), isNull);
      expect(
        WebLink.tryParse('https://example.com/\nhttps://evil.test'),
        isNull,
      );
      expect(WebLink.tryParse('https://exa mple.com/'), isNull);
      expect(WebLink.tryParse('https://example.com/\u0000'), isNull);
    });

    test('shows the real host when userinfo disguises it', () {
      final l = WebLink.tryParse('https://bank.example@evil.test/login')!;
      expect(l.host, 'evil.test');
      expect(l.warnings.first, contains('really goes to evil.test'));
    });

    test('flags numeric and international hosts', () {
      expect(
        WebLink.tryParse('http://192.168.0.1/')!.warnings.join(),
        contains('numeric IP'),
      );
      expect(
        WebLink.tryParse('https://xn--pple-43d.com/')!.warnings.join(),
        contains('international'),
      );
    });
  });

  group('raw values are preserved', () {
    test('leading zeros, whitespace and line breaks are untouched', () {
      for (final v in [
        '0012345678905',
        '  padded  ',
        'line1\nline2\r\n',
        '\t',
      ]) {
        expect(Payload.classify(v).raw, v);
        expect(maskedPreview(v), v);
      }
    });
  });

  group('Wi-Fi', () {
    test('parses and masks credentials', () {
      final p = Payload.classify(
        r'WIFI:T:WPA;S:Cafe\;Guest;P:p\:ss\\word;H:true;;',
      );
      expect(p, isA<WifiPayload>());
      final w = p as WifiPayload;
      expect(w.ssid, 'Cafe;Guest');
      expect(w.password, r'p:ss\word');
      expect(w.security, 'WPA');
      expect(w.hidden, isTrue);
      expect(w.isSensitive, isTrue);
      final preview = maskedPreview(w.raw);
      expect(preview, contains('Cafe;Guest'));
      expect(preview, isNot(contains(r'p:ss')));
    });

    test('open network is not sensitive', () {
      final w = Payload.classify('WIFI:T:nopass;S:Lobby;;') as WifiPayload;
      expect(w.isSensitive, isFalse);
    });

    test('otpauth is sensitive', () {
      expect(
        Payload.classify('otpauth://totp/x?secret=ABC').isSensitive,
        isTrue,
      );
    });
  });

  group('UPC-A reported as EAN-13', () {
    test('alternate is labelled separately, value unchanged', () {
      expect(upcAAlternate('0012345678905', CodeFormat.ean13), '012345678905');
      expect(upcAAlternate('4006381333931', CodeFormat.ean13), isNull);
      expect(upcAAlternate('0012345678905', CodeFormat.code128), isNull);
    });

    test('catalogue keys try exact first, then UPC-A / padded forms', () {
      expect(catalogKeysFor('0012345678905', CodeFormat.ean13), [
        '0012345678905',
        '012345678905',
      ]);
      expect(catalogKeysFor('012345678905', CodeFormat.upcA), [
        '012345678905',
        '0012345678905',
      ]);
    });
  });

  group('contrast', () {
    test('key colour pairs meet WCAG AA (4.5:1)', () {
      expect(contrastRatio(KsColors.ink, KsColors.mint), greaterThan(4.5));
      expect(
        contrastRatio(KsColors.tealOnLight, KsColors.white),
        greaterThan(4.5),
      );
      expect(
        contrastRatio(KsColors.tealOnLight, KsColors.frost),
        greaterThan(4.5),
      );
      expect(contrastRatio(KsColors.mint, KsColors.ink), greaterThan(4.5));
      expect(contrastRatio(KsColors.mint, KsColors.graphite), greaterThan(4.5));
      expect(
        contrastRatio(KsColors.mutedOnDark, KsColors.graphite),
        greaterThan(4.5),
      );
      expect(
        contrastRatio(KsColors.mutedOnLight, KsColors.white),
        greaterThan(4.5),
      );
      expect(
        contrastRatio(KsColors.frost, KsColors.graphite),
        greaterThan(4.5),
      );
      // Mint on white is NOT AA, which is why light mode uses tealOnLight.
      expect(contrastRatio(KsColors.mint, KsColors.white), lessThan(4.5));
    });
  });
}
