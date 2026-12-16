import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

enum ShareOutcome { shared, dismissed, unavailable }

abstract interface class ShareService {
  Future<ShareOutcome> shareFile(
    String path, {
    required String mimeType,
    String? subject,
    Rect? origin,
  });
  Future<ShareOutcome> shareText(String text, {Rect? origin});
}

abstract interface class LinkOpener {
  /// Opens an already validated http(s) URL in the default browser.
  Future<bool> openWeb(Uri uri);

  /// Opens KernalScan's page in the iOS Settings app.
  Future<bool> openAppSettings();
}

abstract interface class MediaPicker {
  /// One image from the iOS photo picker (no library permission needed);
  /// null when cancelled. The returned file is a temporary copy.
  Future<String?> pickImage();

  /// One CSV/TSV/TXT file from Files; null when cancelled.
  Future<Uint8List?> pickCatalogFile();
}

abstract interface class FileStore {
  /// Writes [bytes] to a fresh temporary file for sharing.
  Future<String> writeTemp(String fileName, Uint8List bytes);
  Future<void> deleteQuietly(String path);
}

class Haptics {
  Haptics({required this.enabled});
  bool Function() enabled;

  Future<void> success() async {
    if (enabled()) await HapticFeedback.lightImpact();
  }

  Future<void> selection() async {
    if (enabled()) await HapticFeedback.selectionClick();
  }

  Future<void> warning() async {
    if (enabled()) await HapticFeedback.mediumImpact();
  }
}

// ---- real implementations --------------------------------------------------

class SystemShareService implements ShareService {
  ShareOutcome _map(ShareResult r) => switch (r.status) {
    ShareResultStatus.success => ShareOutcome.shared,
    ShareResultStatus.dismissed => ShareOutcome.dismissed,
    ShareResultStatus.unavailable => ShareOutcome.unavailable,
  };

  @override
  Future<ShareOutcome> shareFile(
    String path, {
    required String mimeType,
    String? subject,
    Rect? origin,
  }) async => _map(
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, mimeType: mimeType)],
        subject: subject,
        sharePositionOrigin: origin,
      ),
    ),
  );

  @override
  Future<ShareOutcome> shareText(String text, {Rect? origin}) async => _map(
    await SharePlus.instance.share(
      ShareParams(text: text, sharePositionOrigin: origin),
    ),
  );
}

class SystemLinkOpener implements LinkOpener {
  @override
  Future<bool> openWeb(Uri uri) {
    final s = uri.scheme.toLowerCase();
    if (s != 'http' && s != 'https') return Future.value(false);
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Future<bool> openAppSettings() => launchUrl(Uri.parse('app-settings:'));
}

class SystemMediaPicker implements MediaPicker {
  final _picker = ImagePicker();

  @override
  Future<String?> pickImage() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      // PHPicker without full metadata: no Photos permission prompt.
      requestFullMetadata: false,
    );
    return file?.path;
  }

  @override
  Future<Uint8List?> pickCatalogFile() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'tsv', 'txt'],
    );
    if (file == null) return null;
    return file.readAsBytes();
  }
}

class TempFileStore implements FileStore {
  @override
  Future<String> writeTemp(String fileName, Uint8List bytes) async {
    final dir = await getTemporaryDirectory();
    final sub = Directory('${dir.path}/exports')..createSync(recursive: true);
    final f = File('${sub.path}/$fileName');
    await f.writeAsBytes(bytes, flush: true);
    return f.path;
  }

  @override
  Future<void> deleteQuietly(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}
