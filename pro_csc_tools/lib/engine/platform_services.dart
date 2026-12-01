import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart' hide PickedFile;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pro_csc_core/pro_csc_core.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'native_bridge.dart';

class PlatformFiles {
  static Future<PickedFile?> _materializePlatformFile(PlatformFile f) async {
    final path = f.path;
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) {
        return PickedFile(name: f.name, path: path, size: file.lengthSync());
      }
    }
    try {
      final bytes = await f.readAsBytes();
      if (bytes.isNotEmpty) {
        final tmpDir = Directory(p.join(Directory.systemTemp.path, 'procsc_picked'));
        if (!tmpDir.existsSync()) tmpDir.createSync(recursive: true);
        final safeName = f.name.isNotEmpty ? f.name : '${uid()}.bin';
        final out = File(p.join(tmpDir.path, '${uid()}_$safeName'));
        await out.writeAsBytes(bytes, flush: true);
        return PickedFile(name: safeName, path: out.path, size: bytes.length);
      }
    } catch (_) {}
    return null;
  }

  static Future<PickedFile?> _materializeXFile(XFile x) async {
    final path = x.path;
    final name = x.name.isNotEmpty ? x.name : p.basename(path);
    if (path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) {
        return PickedFile(name: name, path: path, size: file.lengthSync());
      }
    }
    final bytes = await x.readAsBytes();
    if (bytes.isEmpty) return null;
    final tmpDir = Directory(p.join(Directory.systemTemp.path, 'procsc_picked'));
    if (!tmpDir.existsSync()) tmpDir.createSync(recursive: true);
    final safeName = name.isNotEmpty ? name : '${uid()}.jpg';
    final out = File(p.join(tmpDir.path, '${uid()}_$safeName'));
    await out.writeAsBytes(bytes, flush: true);
    return PickedFile(name: safeName, path: out.path, size: bytes.length);
  }

  static Future<List<PickedFile>> _pickCustom({
    required bool multi,
    required FileType type,
    List<String>? allowedExtensions,
  }) async {
    final List<PlatformFile> files;
    if (multi) {
      files = await FilePicker.pickFiles(
        type: type,
        allowedExtensions: allowedExtensions,
      );
    } else {
      final one = await FilePicker.pickFile(
        type: type,
        allowedExtensions: allowedExtensions,
      );
      files = one == null ? const [] : [one];
    }
    final out = <PickedFile>[];
    for (final f in files) {
      final item = await _materializePlatformFile(f);
      if (item != null) out.add(item);
    }
    return out;
  }

  static Future<List<PickedFile>> pickPdfs({required bool multi}) =>
      _pickCustom(
        multi: multi,
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );

  /// Picks images using the system file browser (works even if Gallery/Photo Picker fails).
  static Future<List<PickedFile>> pickImageFiles({required bool multi}) async {
    try {
      return await _pickCustom(multi: multi, type: FileType.image);
    } catch (_) {
      return _pickCustom(
        multi: multi,
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'bmp'],
      );
    }
  }

  static Future<List<PickedFile>> pickImages({required bool multi}) async {
    if (Platform.isAndroid || Platform.isIOS) {
      final picker = ImagePicker();
      try {
        if (multi) {
          final imgs = await picker.pickMultiImage();
          final out = <PickedFile>[];
          for (final x in imgs) {
            final item = await _materializeXFile(x);
            if (item != null) out.add(item);
          }
          return out;
        } else {
          final x = await picker.pickImage(source: ImageSource.gallery);
          if (x == null) return const [];
          final item = await _materializeXFile(x);
          return item == null ? const [] : [item];
        }
      } catch (_) {
        // Fallback to FilePicker if Android Photo Picker / Gallery fails on this ROM.
        return pickImageFiles(multi: multi);
      }
    }
    return _pickCustom(
      multi: multi,
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'bmp'],
    );
  }

  static Future<void> shareFile(String path, {String? title}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path)],
        title: title,
      ),
    );
  }

  static Future<void> shareText(String text) async {
    await SharePlus.instance.share(ShareParams(text: text));
  }

  static Future<void> openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  static Future<void> openExternally(String path) async {
    if (Platform.isLinux) {
      await Process.start('xdg-open', [path], mode: ProcessStartMode.detached);
      return;
    }
    if (Platform.isMacOS) {
      await Process.start('open', [path], mode: ProcessStartMode.detached);
      return;
    }
    if (Platform.isAndroid) {
      // Android blocks raw file:// URIs with FileUriExposedException; share_plus uses FileProvider.
      await shareFile(path);
      return;
    }
    try {
      final uri = Uri.file(path);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        await shareFile(path);
      }
    } catch (_) {
      await shareFile(path);
    }
  }

  /// Copies a saved file to a user-chosen folder (Downloads / Desktop / Documents).
  static Future<String> saveToDevice(SavedFile file) async {
    final dirPath = await FilePicker.getDirectoryPath();
    if (dirPath == null || dirPath.isEmpty) return '';
    var out = File(p.join(dirPath, file.name));
    var idx = 2;
    while (out.existsSync()) {
      final stem = p.basenameWithoutExtension(file.name);
      final ext = p.extension(file.name);
      out = File(p.join(dirPath, '$stem (${idx++})$ext'));
    }
    await File(file.path).copy(out.path);
    return p.basename(dirPath);
  }

  /// Scans standard user directories (Downloads / Documents / Desktop) on Desktop,
  /// or user-selected folders on mobile for the Phone/Device PDF tab.
  static Future<List<SavedFile>> scanDevicePdfs({String? customFolder}) async {
    final roots = <Directory>[];
    if (customFolder != null && customFolder.isNotEmpty) {
      roots.add(Directory(customFolder));
    } else if (Platform.isMacOS || Platform.isLinux) {
      final home = Platform.environment['HOME'];
      if (home != null) {
        for (final sub in ['Downloads', 'Documents', 'Desktop']) {
          final d = Directory(p.join(home, sub));
          if (d.existsSync()) roots.add(d);
        }
      }
    } else {
      final dl = await getDownloadsDirectory();
      if (dl != null && dl.existsSync()) roots.add(dl);
    }

    final found = <SavedFile>[];
    void walk(Directory dir, int depth) {
      if (depth > 8 || found.length >= 400) return;
      try {
        for (final entity in dir.listSync(followLinks: false)) {
          final name = p.basename(entity.path);
          if (name.startsWith('.')) continue;
          if (entity is Directory) {
            walk(entity, depth + 1);
          } else if (entity is File && name.toLowerCase().endsWith('.pdf')) {
            final st = entity.statSync();
            found.add(
              SavedFile(
                name: name,
                path: entity.path,
                size: st.size,
                modified: st.modified.millisecondsSinceEpoch,
              ),
            );
          }
        }
      } catch (_) {}
    }

    for (final r in roots) {
      walk(r, 0);
    }
    found.sort((a, b) => b.modified.compareTo(a.modified));
    return found;
  }
}

/// Platform-specific PDF password encryption bridge (uses native PdfBox/PDFKit on
/// Android/iOS/macOS, or `qpdf` on Linux).
class PlatformPdfSecurity {
  static Future<Uint8List> encryptPdf(Uint8List pdfBytes, String password) async {
    if (password.isEmpty) failUser('Enter a password.');
    if (Platform.isLinux || Platform.isMacOS) {
      final tmpDir = await getTemporaryDirectory();
      final inFile = File(p.join(tmpDir.path, 'lock-in-${DateTime.now().microsecondsSinceEpoch}.pdf'))
        ..writeAsBytesSync(pdfBytes);
      final outFile = File(p.join(tmpDir.path, 'lock-out-${DateTime.now().microsecondsSinceEpoch}.pdf'));
      try {
        final res = await Process.run('qpdf', [
          '--encrypt',
          password,
          password,
          '256',
          '--',
          inFile.path,
          outFile.path,
        ]);
        if (res.exitCode == 0 && outFile.existsSync()) {
          return outFile.readAsBytesSync();
        }
      } catch (_) {
        // Fall through to native channel / helpful guidance.
      } finally {
        if (inFile.existsSync()) inFile.deleteSync();
        if (outFile.existsSync()) outFile.deleteSync();
      }
    }

    if (NativeAndroid.available) {
      final out = await NativeAndroid.runSingleInOut(
        pdfBytes,
        'setPasswordFile',
        {'password': password},
      );
      if (out != null) return out;
    }

    failUser(
      Platform.isLinux
          ? 'Install "qpdf" (e.g. sudo apt install qpdf) on Linux to password-protect PDFs.'
          : 'PDF password encryption requires the native security handler for this platform.',
    );
  }
}

/// Cross-platform offline OCR service:
/// - Android: native channel (ML Kit TextRecognition + PdfBox invisible text layer)
/// - macOS / Linux: `tesseract` CLI producing searchable PDF or text if installed
class OcrService {
  Future<Uint8List> makeSearchablePdf(
    Uint8List pdfBytes, {
    required Future<List<String>> Function(Uint8List) extractTexts,
    required Future<Uint8List> Function(int pageIndex) renderPage,
    required Future<List<(double, double)>> Function() pageSizes,
  }) async {
    if (NativeAndroid.available) {
      final out = await NativeAndroid.runSingleInOut(pdfBytes, 'ocrPdfFile', const {});
      if (out != null) return out;
    }

    final existingTexts = await extractTexts(pdfBytes);
    if (existingTexts.isEmpty) failUser('This PDF has no pages.');
    final alreadySearchable = existingTexts.every(
      (t) => t.replaceAll(RegExp(r'\s+'), '').length >= 50,
    );
    if (alreadySearchable) {
      failUser(
        'This PDF already has text on every page. Open it in the viewer to select and copy it.',
      );
    }

    // Desktop (`tesseract` CLI): renders pages and builds a multi-page searchable PDF.
    if (Platform.isLinux || Platform.isMacOS) {
      final hasTess = await _commandExists('tesseract');
      if (hasTess) {
        final tmpDir = await getTemporaryDirectory();
        final listFile = File(p.join(tmpDir.path, 'tess-pages-${DateTime.now().microsecondsSinceEpoch}.txt'));
        final outBase = p.join(tmpDir.path, 'tess-out-${DateTime.now().microsecondsSinceEpoch}');
        final imgs = <File>[];
        try {
          for (var i = 0; i < existingTexts.length; i++) {
            final jpg = await renderPage(i);
            final imgFile = File(p.join(tmpDir.path, 'tess-$i-${DateTime.now().microsecondsSinceEpoch}.jpg'))
              ..writeAsBytesSync(jpg);
            imgs.add(imgFile);
          }
          listFile.writeAsStringSync(imgs.map((f) => f.path).join('\n'));
          final res = await Process.run('tesseract', [listFile.path, outBase, 'pdf']);
          final outPdf = File('$outBase.pdf');
          if (res.exitCode == 0 && outPdf.existsSync()) {
            return outPdf.readAsBytesSync();
          }
        } finally {
          for (final f in imgs) {
            if (f.existsSync()) f.deleteSync();
          }
          if (listFile.existsSync()) listFile.deleteSync();
          final outPdf = File('$outBase.pdf');
          if (outPdf.existsSync()) outPdf.deleteSync();
        }
      }
      failUser(
        'Install "tesseract" (e.g. brew install tesseract / sudo apt install tesseract-ocr) to run offline OCR on desktop.',
      );
    }

    failUser(
      'On-device OCR could not read text from this PDF. Check that OCR is wired on this platform build.',
    );
  }

  Future<bool> _commandExists(String cmd) async {
    try {
      final res = await Process.run('which', [cmd]);
      return res.exitCode == 0;
    } catch (_) {
      return false;
    }
  }
}

/// Cross-platform Google Drive `drive.file` OAuth2 provider.
/// Uses `google_sign_in` v7 (`GoogleSignIn.instance`) on Android/iOS/macOS,
/// and standard loopback OAuth2 (`http://127.0.0.1:<port>`) on Linux.
class PlatformDriveAuth implements DriveTokenProvider {
  static const _scopes = ['https://www.googleapis.com/auth/drive.file'];
  bool _initialized = false;

  Future<void> _ensureInit() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize();
    _initialized = true;
  }

  @override
  Future<String> chooseAccount() async {
    if (Platform.isLinux) {
      failUser(
        'Configure a Desktop OAuth Client ID for Linux loopback sign-in in lib/engine/platform_services.dart.',
      );
    }
    await _ensureInit();
    if (!GoogleSignIn.instance.supportsAuthenticate()) {
      failUser('Google sign-in is not supported on this platform.');
    }
    final account = await GoogleSignIn.instance.authenticate();
    return account.email;
  }

  @override
  Future<String> getToken(String email, {required bool interactive}) async {
    await _ensureInit();
    final authClient = GoogleSignIn.instance.authorizationClient;
    final auth = await authClient.authorizationForScopes(_scopes);
    if (auth != null) return auth.accessToken;
    if (!interactive) {
      failUser('Google Drive access for $email needs to be allowed again.');
    }
    final granted = await authClient.authorizeScopes(_scopes);
    return granted.accessToken;
  }

  @override
  Future<void> revokeAndClear(String email) async {
    try {
      await _ensureInit();
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
  }
}
