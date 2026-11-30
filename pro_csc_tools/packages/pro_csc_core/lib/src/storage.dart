import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'backend.dart';
import 'geometry.dart';
import 'models.dart';

enum ThemePref { system, light, dark }

/// Cross-platform file storage rooted at an app-data directory (`ProCscTools`).
/// Keeps flat files + 1 level of folders, matching the original storage layout.
class StorageManager {
  final Directory baseDir;
  int version = 0;
  void Function()? onChanged;

  StorageManager(this.baseDir);

  Directory get rootFolder {
    final d = Directory(p.join(baseDir.path, 'PDF Tools'));
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  Directory get cacheDir {
    final d = Directory(p.join(baseDir.path, 'cache'));
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  Directory get scansDir {
    final d = Directory(p.join(baseDir.path, 'scans'));
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  void notifyChanged() {
    version++;
    onChanged?.call();
  }

  void refreshOnly() {
    version++;
  }

  SavedFolder createFolder(String name) {
    final clean = cleanFileName(name);
    final base = clean.isEmpty ? 'New Folder' : clean;
    var candidate = Directory(p.join(rootFolder.path, base));
    var i = 2;
    while (candidate.existsSync()) {
      candidate = Directory(p.join(rootFolder.path, '$base (${i++})'));
    }
    candidate.createSync(recursive: true);
    notifyChanged();
    return SavedFolder(name: p.basename(candidate.path), path: candidate.path);
  }

  List<SavedFolder> listFolders() {
    if (!rootFolder.existsSync()) return const [];
    return rootFolder
        .listSync()
        .whereType<Directory>()
        .map((d) => SavedFolder(name: p.basename(d.path), path: d.path))
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  void renameFolder(String path, String newName) {
    final clean = cleanFileName(newName);
    final dir = Directory(path);
    if (clean.isEmpty || !dir.existsSync() || p.basename(path) == clean) return;
    final target = Directory(p.join(rootFolder.path, clean));
    if (target.existsSync()) return;
    dir.renameSync(target.path);
    relinkScanFolder(path, target.path);
    notifyChanged();
  }

  bool _insideRoot(String targetPath) {
    final rootCanon = rootFolder.resolveSymbolicLinksSync();
    final targetNorm = p.normalize(File(targetPath).absolute.path);
    return p.isWithin(rootCanon, targetNorm);
  }

  void removeFolder(String path) {
    if (!_insideRoot(path)) return;
    final dir = Directory(path);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    notifyChanged();
  }

  void removeFile(String path) {
    if (!_insideRoot(path)) return;
    final file = File(path);
    if (file.existsSync()) file.deleteSync();
    notifyChanged();
  }

  void clearFiles() {
    if (rootFolder.existsSync()) rootFolder.deleteSync(recursive: true);
    rootFolder;
    notifyChanged();
  }

  File freeFile(String base, String ext, [Directory? dir]) {
    final targetDir = dir ?? rootFolder;
    if (!targetDir.existsSync()) targetDir.createSync(recursive: true);
    final clean = cleanFileName(base);
    final stem = clean.isEmpty ? 'document' : clean;
    var f = File(p.join(targetDir.path, '$stem.$ext'));
    var i = 2;
    while (f.existsSync()) {
      f = File(p.join(targetDir.path, '$stem (${i++}).$ext'));
    }
    return f;
  }

  SavedFile saveBytes(
    String base,
    String ext,
    Uint8List bytes, {
    String? folderPath,
  }) {
    final f = freeFile(base, ext, folderPath == null ? null : Directory(folderPath));
    f.writeAsBytesSync(bytes);
    notifyChanged();
    return _toSaved(f);
  }

  SavedFile renameFile(SavedFile file, String newName) {
    final ext = p.extension(file.name).replaceFirst('.', '');
    final actualExt = ext.isEmpty ? 'pdf' : ext;
    final base = newName
        .trim()
        .replaceAll(RegExp('\\.$actualExt\$', caseSensitive: false), '');
    if (base.isEmpty || '$base.$actualExt' == file.name) return file;
    final src = File(file.path);
    final dest = freeFile(base, actualExt, src.parent);
    src.renameSync(dest.path);
    final updated = _toSaved(dest);
    relinkScanPdf(file.path, updated);
    notifyChanged();
    return updated;
  }

  void moveFile(String filePath, String folderPath) {
    final f = File(filePath);
    if (!f.existsSync()) return;
    final base = p.basenameWithoutExtension(f.path);
    final ext = p.extension(f.path).replaceFirst('.', '');
    final target = freeFile(base, ext.isEmpty ? 'pdf' : ext, Directory(folderPath));
    try {
      f.renameSync(target.path);
    } catch (_) {
      f.copySync(target.path);
      f.deleteSync();
    }
    relinkScanPdf(filePath, _toSaved(target));
    notifyChanged();
  }

  void moveFileToRoot(String filePath) => moveFile(filePath, rootFolder.path);

  List<SavedFile> listFiles([String? folderPath]) {
    final dir = folderPath == null ? rootFolder : Directory(folderPath);
    if (!dir.existsSync()) return const [];
    return dir
        .listSync()
        .whereType<File>()
        .map(_toSaved)
        .toList()
      ..sort((a, b) => b.modified.compareTo(a.modified));
  }

  List<SavedFile> listAllFiles() {
    final out = <SavedFile>[
      ...listFiles(),
      for (final f in listFolders()) ...listFiles(f.path),
    ];
    out.sort((a, b) => b.modified.compareTo(a.modified));
    return out;
  }

  File saveTempPreview(String name, Uint8List bytes) {
    final dir = Directory(p.join(cacheDir.path, 'preview'))..createSync(recursive: true);
    final existing = dir.listSync().whereType<File>().toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    for (final old in existing.skip(6)) {
      try {
        old.deleteSync();
      } catch (_) {}
    }
    final out = File(
      p.join(dir.path, '${DateTime.now().millisecondsSinceEpoch}-${cleanFileName(name)}'),
    )..writeAsBytesSync(bytes);
    return out;
  }

  SavedFile _toSaved(File f) {
    final st = f.statSync();
    return SavedFile(
      name: p.basename(f.path),
      path: f.path,
      size: st.size,
      modified: st.modified.millisecondsSinceEpoch,
    );
  }

  // ── Scan drafts ────────────────────────────────────────────────────────────

  ScanDoc newScanDoc() {
    final now = DateTime.now();
    final name =
        'Scan ${now.year}-${pad2(now.month)}-${pad2(now.day)} ${pad2(now.hour)}.${pad2(now.minute)}';
    final ms = now.millisecondsSinceEpoch;
    return ScanDoc(id: uid(), name: name, created: ms, modified: ms, pages: const []);
  }

  Directory scanDirOf(String id) =>
      Directory(p.join(scansDir.path, id))..createSync(recursive: true);

  void saveScanDoc(ScanDoc doc) {
    try {
      final next = doc.copyWith(modified: DateTime.now().millisecondsSinceEpoch);
      File(p.join(scanDirOf(doc.id).path, 'doc.json'))
          .writeAsStringSync(jsonEncode(next.toJson()));
    } catch (_) {}
  }

  ScanDoc? loadScanDoc(String id) {
    try {
      final f = File(p.join(scansDir.path, id, 'doc.json'));
      if (!f.existsSync()) return null;
      return ScanDoc.fromJson(
        (jsonDecode(f.readAsStringSync()) as Map).cast<String, Object?>(),
      );
    } catch (_) {
      return null;
    }
  }

  List<ScanDoc> listScanDocs() {
    if (!scansDir.existsSync()) return const [];
    final out = <ScanDoc>[];
    for (final d in scansDir.listSync().whereType<Directory>()) {
      final doc = loadScanDoc(p.basename(d.path));
      if (doc != null && doc.pages.isNotEmpty) out.add(doc);
    }
    out.sort((a, b) => b.modified.compareTo(a.modified));
    return out;
  }

  void deleteScanDoc(String id) {
    try {
      final d = Directory(p.join(scansDir.path, id));
      if (d.existsSync()) d.deleteSync(recursive: true);
    } catch (_) {}
  }

  ScanDoc? latestScanDraft() {
    for (final d in listScanDocs()) {
      if (d.isDirty) return d;
    }
    return null;
  }

  void cleanScanFiles(ScanDoc doc) {
    final keep = <String>{};
    final allPages = [...doc.pages, ...?doc.saved?.pages];
    for (final page in allPages) {
      for (final sh in page.shots) {
        keep.add(p.basename(sh.src));
        if (sh.out != null) keep.add(p.basename(sh.out!));
      }
    }
    try {
      for (final f in scanDirOf(doc.id).listSync().whereType<File>()) {
        final name = p.basename(f.path);
        if (name != 'doc.json' && !keep.contains(name)) f.deleteSync();
      }
    } catch (_) {}
  }

  void relinkScanPdf(String oldPath, SavedFile nextPdf) {
    for (final doc in listScanDocs()) {
      if (doc.pdf?.path != oldPath) continue;
      final name = stripPdfExt(nextPdf.name);
      final clean = doc.saved != null && !doc.isDirty;
      final next = doc.copyWith(
        name: name,
        pdf: PdfRef(nextPdf.path, nextPdf.name),
        saved: clean ? SavedScanSnapshot(name, doc.saved!.pages) : doc.saved,
      );
      saveScanDoc(next);
      return;
    }
  }

  void relinkScanFolder(String oldDir, String newDir) {
    for (final doc in listScanDocs()) {
      final pdf = doc.pdf;
      if (pdf == null) continue;
      if (pdf.path.startsWith('$oldDir${Platform.pathSeparator}')) {
        final rel = pdf.path.substring(oldDir.length);
        saveScanDoc(doc.copyWith(pdf: PdfRef('$newDir$rel', pdf.name)));
      }
    }
  }

  // ── App preferences & state files ──────────────────────────────────────────

  File get _pinsFile => File(p.join(baseDir.path, 'pinned-tools.txt'));
  File get _draftFile => File(p.join(baseDir.path, 'tool-draft.json'));
  File get _consentFile => File(p.join(baseDir.path, 'consent.json'));
  File get _themeFile => File(p.join(baseDir.path, 'theme.txt'));
  File get _scanOcrFile => File(p.join(baseDir.path, 'scan-ocr.txt'));

  static const int termsVersion = 2;
  static const String termsUpdated = '20 October 2026';

  List<String> readPins() {
    try {
      if (!_pinsFile.existsSync()) return const [];
      return _pinsFile
          .readAsLinesSync()
          .map((s) => s.trim())
          .where((id) => toolById(id) != null)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  List<String> togglePin(List<String> current, String id) {
    final next = current.contains(id)
        ? current.where((x) => x != id).toList()
        : [...current, id];
    try {
      _pinsFile.writeAsStringSync(next.join('\n'));
    } catch (_) {}
    return next;
  }

  ToolDraft? readDraft() {
    try {
      if (!_draftFile.existsSync()) return null;
      final d = ToolDraft.fromJson(
        (jsonDecode(_draftFile.readAsStringSync()) as Map).cast<String, Object?>(),
      );
      final live = d.files.where((f) => File(f.path).existsSync()).toList();
      if (live.isEmpty) return null;
      return ToolDraft(tool: d.tool, files: live, opts: d.opts);
    } catch (_) {
      return null;
    }
  }

  void writeDraft(ToolDraft? draft) {
    try {
      if (draft == null) {
        if (_draftFile.existsSync()) _draftFile.deleteSync();
      } else {
        _draftFile.writeAsStringSync(jsonEncode(draft.toJson()));
      }
    } catch (_) {}
  }

  bool termsAccepted() {
    try {
      if (!_consentFile.existsSync()) return false;
      final m = (jsonDecode(_consentFile.readAsStringSync()) as Map)
          .cast<String, Object?>();
      return (m['version'] as num?)?.toInt() == termsVersion;
    } catch (_) {
      return false;
    }
  }

  void acceptTerms() {
    try {
      _consentFile.writeAsStringSync(
        jsonEncode({
          'version': termsVersion,
          'at': DateTime.now().millisecondsSinceEpoch,
        }),
      );
    } catch (_) {}
  }

  ThemePref readThemePref() {
    try {
      if (!_themeFile.existsSync()) return ThemePref.system;
      return switch (_themeFile.readAsStringSync().trim()) {
        'light' => ThemePref.light,
        'dark' => ThemePref.dark,
        _ => ThemePref.system,
      };
    } catch (_) {
      return ThemePref.system;
    }
  }

  void writeThemePref(ThemePref pref) {
    try {
      _themeFile.writeAsStringSync(pref.name);
    } catch (_) {}
  }

  bool readScanSearchable() {
    try {
      if (!_scanOcrFile.existsSync()) return true;
      return _scanOcrFile.readAsStringSync().trim() != 'off';
    } catch (_) {
      return true;
    }
  }

  void writeScanSearchable(bool on) {
    try {
      _scanOcrFile.writeAsStringSync(on ? 'on' : 'off');
    } catch (_) {}
  }
}
