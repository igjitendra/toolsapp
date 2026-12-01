import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

const MethodChannel _channel = MethodChannel('com.procsctools.toolsapp/native');

class NativeVisionResult {
  final String path;
  final int width;
  final int height;
  final String bgHex;

  const NativeVisionResult({
    required this.path,
    required this.width,
    required this.height,
    required this.bgHex,
  });
}

class NativeLiveDetect {
  final List<double>? corners;
  final String? qr;

  const NativeLiveDetect({this.corners, this.qr});
}

class NativePhotoDetect {
  final int width;
  final int height;
  final List<double>? corners;

  const NativePhotoDetect({
    required this.width,
    required this.height,
    this.corners,
  });
}

class NativePortraitSegment {
  final int width;
  final int height;
  final Uint8List alphaBytes;
  final List<double>? personBox; // [minX, minY, maxX, maxY] normalized 0..1

  const NativePortraitSegment({
    required this.width,
    required this.height,
    required this.alphaBytes,
    this.personBox,
  });
}

/// Bridge to the Android native OpenCV (`DocVision`/`DocModel` + `PageDetector`),
/// ZXing QR, Apache PDFBox, and ML Kit OCR engines.
class NativeAndroid {
  static bool get available => Platform.isAndroid;

  static Future<T?> _invoke<T>(String method, [Map<String, Object?>? args]) async {
    if (!available) return null;
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      if (e.code == 'USER_ERROR' && (e.message ?? '').isNotEmpty) {
        failUser(e.message!);
      }
      rethrow;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<Directory> _tempDir() async {
    final d = Directory(p.join(Directory.systemTemp.path, 'procsc_native'));
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  static Future<File> _writeTemp(Uint8List bytes, String ext) async {
    final d = await _tempDir();
    final f = File(p.join(d.path, '${uid()}.$ext'));
    await f.writeAsBytes(bytes, flush: true);
    return f;
  }

  static Future<Uint8List?> runSingleInOut(
    Uint8List pdfBytes,
    String method,
    Map<String, Object?> extraArgs,
  ) async {
    if (!available) return null;
    final inF = await _writeTemp(pdfBytes, 'pdf');
    final d = await _tempDir();
    final outF = File(p.join(d.path, '${uid()}-out.pdf'));
    try {
      final ok = await _invoke<bool>(method, {
        'path': inF.path,
        'outPath': outF.path,
        ...extraArgs,
      });
      if (ok != true || !outF.existsSync()) return null;
      return await outF.readAsBytes();
    } finally {
      if (inF.existsSync()) inF.deleteSync();
      if (outF.existsSync()) outF.deleteSync();
    }
  }

  static Future<Uint8List?> runMultiInOut(
    List<NamedBytes> files,
    String method,
    Map<String, Object?> extraArgs,
  ) async {
    if (!available) return null;
    final temps = <File>[];
    final d = await _tempDir();
    final outF = File(p.join(d.path, '${uid()}-out.pdf'));
    try {
      for (final f in files) {
        temps.add(await _writeTemp(f.bytes, 'pdf'));
      }
      final ok = await _invoke<bool>(method, {
        'paths': [for (final f in temps) f.path],
        'outPath': outF.path,
        ...extraArgs,
      });
      if (ok != true || !outF.existsSync()) return null;
      return await outF.readAsBytes();
    } finally {
      for (final f in temps) {
        if (f.existsSync()) f.deleteSync();
      }
      if (outF.existsSync()) outF.deleteSync();
    }
  }

  static Future<List<NamedBytes>?> runSplitOut(
    Uint8List pdfBytes,
    String method,
    Map<String, Object?> extraArgs,
  ) async {
    if (!available) return null;
    final inF = await _writeTemp(pdfBytes, 'pdf');
    final d = await _tempDir();
    final outDir = Directory(p.join(d.path, 'split-${uid()}'))..createSync(recursive: true);
    try {
      final raw = await _invoke<List<Object?>>(method, {
        'path': inF.path,
        'outDir': outDir.path,
        ...extraArgs,
      });
      if (raw == null) return null;
      final out = <NamedBytes>[];
      for (final entry in raw) {
        final m = (entry as Map).cast<String, Object?>();
        final name = m['name'] as String;
        final path = m['path'] as String;
        out.add(NamedBytes(name, await File(path).readAsBytes()));
      }
      return out;
    } finally {
      if (inF.existsSync()) inF.deleteSync();
      if (outDir.existsSync()) outDir.deleteSync(recursive: true);
    }
  }

  static Future<T?> runRead<T>(
    Uint8List pdfBytes,
    String method, [
    Map<String, Object?> extraArgs = const {},
  ]) async {
    if (!available) return null;
    final inF = await _writeTemp(pdfBytes, 'pdf');
    try {
      return await _invoke<T>(method, {'path': inF.path, ...extraArgs});
    } finally {
      if (inF.existsSync()) inF.deleteSync();
    }
  }

  static Future<Uint8List?> unlockPdf(Uint8List pdfBytes, String password) async {
    if (!available) return null;
    final inF = await _writeTemp(pdfBytes, 'pdf');
    final d = await _tempDir();
    final outF = File(p.join(d.path, '${uid()}-unlock.pdf'));
    try {
      final ok = await _invoke<bool>('unlockPdfFile', {
        'path': inF.path,
        'password': password,
        'outPath': outF.path,
      });
      if (ok != true || !outF.existsSync()) return null;
      return await outF.readAsBytes();
    } finally {
      if (inF.existsSync()) inF.deleteSync();
      if (outF.existsSync()) outF.deleteSync();
    }
  }

  static Future<Uint8List?> fillAndSign(
    Uint8List pdfBytes,
    List<SignItem> items,
    Map<String, Uint8List> images,
  ) async {
    if (!available) return null;
    final inF = await _writeTemp(pdfBytes, 'pdf');
    final d = await _tempDir();
    final outF = File(p.join(d.path, '${uid()}-sign.pdf'));
    final imgTemps = <File>[];
    final imagePaths = <String, String>{};
    try {
      for (final kv in images.entries) {
        final f = await _writeTemp(kv.value, 'img');
        imgTemps.add(f);
        imagePaths[kv.key] = f.path;
      }
      final ok = await _invoke<bool>('fillAndSignFile', {
        'path': inF.path,
        'items': [for (final it in items) it.toJson()],
        'imagePaths': imagePaths,
        'outPath': outF.path,
      });
      if (ok != true || !outF.existsSync()) return null;
      return await outF.readAsBytes();
    } finally {
      if (inF.existsSync()) inF.deleteSync();
      if (outF.existsSync()) outF.deleteSync();
      for (final f in imgTemps) {
        if (f.existsSync()) f.deleteSync();
      }
    }
  }

  static Future<Uint8List?> buildScanPdf(
    List<ScanSheet> sheets,
    List<String> imagePaths,
  ) async {
    if (!available) return null;
    final d = await _tempDir();
    final outF = File(p.join(d.path, '${uid()}-scan.pdf'));
    try {
      final ok = await _invoke<bool>('buildScanPdfFile', {
        'sheets': [
          for (final s in sheets)
            {
              'w': s.width,
              'h': s.height,
              'items': [
                for (final it in s.items)
                  {
                    'img': it.img,
                    'x': it.x,
                    'y': it.y,
                    'w': it.w,
                    'h': it.h,
                    'cx': it.crop.x,
                    'cy': it.crop.y,
                    'cw': it.crop.w,
                    'ch': it.crop.h,
                  },
              ],
            },
        ],
        'imagePaths': imagePaths,
        'outPath': outF.path,
      });
      if (ok != true || !outF.existsSync()) return null;
      return await outF.readAsBytes();
    } finally {
      if (outF.existsSync()) outF.deleteSync();
    }
  }

  static Future<NativePhotoDetect?> detectScanFile(String path) async {
    final res = await _invoke<Map<Object?, Object?>>('detectScanFile', {'path': path});
    if (res == null) return null;
    final m = res.cast<String, Object?>();
    final raw = m['corners'] as List?;
    return NativePhotoDetect(
      width: (m['width'] as num?)?.toInt() ?? 1,
      height: (m['height'] as num?)?.toInt() ?? 1,
      corners: raw?.map((e) => (e as num).toDouble()).toList(),
    );
  }

  static Future<List<double>?> detectAutoCropBitmapBytes(Uint8List imageBytes) async {
    if (!available) return null;
    final f = await _writeTemp(imageBytes, 'jpg');
    try {
      final raw = await _invoke<List<Object?>>('detectAutoCropFile', {'path': f.path});
      return raw?.map((e) => (e as num).toDouble()).toList();
    } finally {
      if (f.existsSync()) f.deleteSync();
    }
  }

  static Future<NativePortraitSegment?> segmentPortrait(Uint8List bakedJpgBytes) async {
    if (!available) return null;
    final f = await _writeTemp(bakedJpgBytes, 'jpg');
    try {
      final res = await _invoke<Map<Object?, Object?>>('segmentPortraitFile', {'path': f.path});
      if (res == null) return null;
      final m = res.cast<String, Object?>();
      final w = (m['width'] as num?)?.toInt();
      final h = (m['height'] as num?)?.toInt();
      final mask = m['maskBytes'] as Uint8List?;
      if (w == null || h == null || mask == null || mask.length < w * h) {
        return null;
      }
      final rawBox = m['box'] as List?;
      return NativePortraitSegment(
        width: w,
        height: h,
        alphaBytes: mask,
        personBox: rawBox?.map((e) => (e as num).toDouble()).toList(),
      );
    } finally {
      if (f.existsSync()) f.deleteSync();
    }
  }

  static Future<NativeLiveDetect?> detectLiveYuv({
    required Uint8List y,
    required Uint8List u,
    required Uint8List v,
    required int yRowStride,
    required int uvRowStride,
    required int uvPixelStride,
    required int width,
    required int height,
    required int rotation,
    required bool detectDoc,
    required bool detectQr,
  }) async {
    final res = await _invoke<Map<Object?, Object?>>('detectLiveYuv', {
      'y': y,
      'u': u,
      'v': v,
      'yRowStride': yRowStride,
      'uvRowStride': uvRowStride,
      'uvPixelStride': uvPixelStride,
      'width': width,
      'height': height,
      'rotation': rotation,
      'detectDoc': detectDoc,
      'detectQr': detectQr,
    });
    if (res == null) return null;
    final m = res.cast<String, Object?>();
    final rawCorners = m['corners'] as List?;
    return NativeLiveDetect(
      corners: rawCorners?.map((e) => (e as num).toDouble()).toList(),
      qr: m['qr'] as String?,
    );
  }

  static Future<NativeVisionResult?> processScanImage({
    required String srcPath,
    String? destPath,
    List<double>? corners,
    int rotation = 0,
    String filter = 'original',
    double brightness = 0,
    double contrast = 0,
    List<ScanStroke> strokes = const [],
    int maxSize = 2400,
  }) async {
    final res = await _invoke<Map<Object?, Object?>>('processScanImage', {
      'srcPath': srcPath,
      'destPath': destPath,
      'corners': corners,
      'rotation': rotation,
      'filter': filter,
      'brightness': brightness,
      'contrast': contrast,
      'strokes': [for (final s in strokes) s.toJson()],
      'maxSize': maxSize,
    });
    if (res == null) return null;
    final m = res.cast<String, Object?>();
    return NativeVisionResult(
      path: m['path'] as String,
      width: (m['width'] as num).toInt(),
      height: (m['height'] as num).toInt(),
      bgHex: m['bgHex'] as String? ?? '#FFFFFF',
    );
  }
}
