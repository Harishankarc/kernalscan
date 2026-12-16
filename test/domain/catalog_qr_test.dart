import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kernalscan/features/catalog/domain/catalog_import.dart';
import 'package:kernalscan/features/generator/domain/qr_content.dart';
import 'package:kernalscan/features/history/data/history_store.dart';
import 'package:kernalscan/features/settings/data/settings_controller.dart';

void main() {
  group('catalogue CSV import', () {
    test('maps header synonyms and keeps leading zeros', () {
      final r = importCatalogCsv(
        utf8.encode(
          '\uFEFFEAN;Description;Item Code;UOM;MRP\r\n'
          '0012345678905;"Tea; green";T-1;pcs;"1,50"\r\n'
          '4006381333931;Pen;;;\r\n',
        ),
      );
      expect(r.products.length, 2);
      final tea = r.products.firstWhere((p) => p.barcode == '0012345678905');
      expect(tea.name, 'Tea; green');
      expect(tea.sku, 'T-1');
      expect(tea.unit, 'pcs');
      expect(tea.price, '1,50');
      expect(r.columnsUsed['barcode'], 'EAN');
    });

    test('quoted newlines, skipped rows and duplicates', () {
      final r = importCatalogCsv(
        utf8.encode(
          'barcode,name\n'
          'A,"multi\nline"\n'
          ',no barcode\n'
          'B,\n'
          'A,replaced\n',
        ),
      );
      expect(r.products.single.name, 'replaced');
      expect(r.skippedRows, [3, 4]); // CSV record numbers (header = 1)
      expect(r.duplicateBarcodes, 1);
    });

    test('missing required columns gives a clear error', () {
      expect(
        () => importCatalogCsv(utf8.encode('sku,name\nX,Y\n')),
        throwsA(isA<CatalogImportException>()),
      );
      expect(
        () => importCatalogCsv(utf8.encode('barcode,sku\nX,Y\n')),
        throwsA(isA<CatalogImportException>()),
      );
      expect(
        () => importCatalogCsv(const []),
        throwsA(isA<CatalogImportException>()),
      );
    });

    test('Latin-1 fallback', () {
      final r = importCatalogCsv(latin1.encode('barcode,name\n1,Café\n'));
      expect(r.products.single.name, 'Café');
    });
  });

  group('QR content', () {
    test('Wi-Fi payload escapes special characters', () {
      expect(
        buildWifiPayload(
          ssid: r'My;Net:"1"\',
          password: 'a,b',
          security: WifiSecurity.wpa,
        ),
        r'WIFI:T:WPA;S:My\;Net\:\"1\"\\;P:a\,b;;',
      );
      expect(
        buildWifiPayload(
          ssid: 'Open',
          password: 'ignored',
          security: WifiSecurity.none,
          hidden: true,
        ),
        'WIFI:T:nopass;S:Open;H:true;;',
      );
    });

    test('validation', () {
      expect(validateQrInput(QrKind.text, ''), isNotNull);
      expect(validateQrInput(QrKind.link, 'example.com'), isNotNull);
      expect(validateQrInput(QrKind.link, 'https://example.com/'), isNull);
      expect(validateQrInput(QrKind.text, 'x' * 2100), isNotNull);
    });
  });

  group('history save policy', () {
    test('history off → nothing saved automatically', () {
      const s = AppSettings(saveHistory: false);
      expect(shouldAutoSave(s, '4006381333931'), isFalse);
    });

    test('sensitive payloads are skipped unless allowed', () {
      const wifi = 'WIFI:T:WPA;S:Home;P:secret;;';
      expect(shouldAutoSave(const AppSettings(), wifi), isFalse);
      expect(
        shouldAutoSave(const AppSettings(saveSensitive: true), wifi),
        isTrue,
      );
      expect(
        shouldAutoSave(const AppSettings(), 'WIFI:T:nopass;S:Lobby;;'),
        isTrue,
      );
    });
  });
}
