# Scan test sheet

Use `test-sheet.html` (vector) or `test-sheet.png`. Print it at 100% or show it on a second screen at full brightness.

| Code | Expected in KernalScan |
|---|---|
| EAN-13 | `4006381333931`, labelled EAN-13 |
| Code 128 | `KS-000042` |
| QR | `https://example.com/`. The sheet shows host `example.com`. Nothing opens until you tap **Open in Browser…** and confirm. |
| UPC-A | iOS reports EAN-13 `0012345678905`. The sheet shows "UPC-A form `012345678905`" separately. |
| Two codes | Single mode shows **Choose** and both outlines. You get `KS-LEFT-01` or `KS-RIGHT-02`, whichever you tap. |

## How it was verified

- Generated with `dart run tool/make_test_sheet.dart`, using package `barcode` 2.2.9.
- Rasterised with headless Chrome.
- Decoded with zxing-cpp 3.2.2, an independent C++ decoder used through Python.

Result on 2026-12-16 (all 6 matched):

```
EAN13    '4006381333931'
Code128  'KS-000042'
QRCode   'https://example.com/'
EAN13    '0012345678905'   (the UPC-A symbol, reported in EAN-13 form)
Code128  'KS-LEFT-01'
Code128  'KS-RIGHT-02'
```

To re-check, install `zxing-cpp` and `pillow` in a Python venv, then decode the PNG with `zxingcpp.read_barcodes(Image.open('test-sheet.png'))`.

This sheet checks the codes themselves. Decoding by the iPhone camera is still unverified until someone runs `docs/iphone-checklist.md`.
