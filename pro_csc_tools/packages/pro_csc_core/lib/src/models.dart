import 'dart:typed_data';

/// Human-readable error meant to be displayed directly in the UI.
class UserError implements Exception {
  final String message;
  const UserError(this.message);
  @override
  String toString() => message;
}

Never failUser(String message) => throw UserError(message);

class NamedBytes {
  final String name;
  final Uint8List bytes;
  const NamedBytes(this.name, this.bytes);
}

enum ToolInputKind { pdf, pdfs, images }

class ToolOutput {
  final String name;
  final Uint8List bytes;
  final String ext;
  final bool fullName;

  const ToolOutput(
    this.name,
    this.bytes, {
    this.ext = 'pdf',
    this.fullName = false,
  });
}

typedef OptsMap = Map<String, Object?>;
typedef OptVisible = bool Function(OptsMap opts);

sealed class OptDef {
  final String key;
  final String label;
  final OptVisible? visible;
  const OptDef(this.key, this.label, [this.visible]);
}

class SegOpt extends OptDef {
  final List<(String, String)> choices;
  final String defaultValue;
  const SegOpt(
    super.key,
    super.label,
    this.choices,
    this.defaultValue, [
    super.visible,
  ]);
}

enum FieldKind { text, decimal, integer, pageList, password, multiline }

class TextOpt extends OptDef {
  final String defaultValue;
  final String placeholder;
  final FieldKind fieldKind;
  final RegExp? stripPattern;

  const TextOpt(
    String key,
    String label,
    this.defaultValue, {
    this.placeholder = '',
    this.fieldKind = FieldKind.text,
    this.stripPattern,
    OptVisible? visible,
  }) : super(key, label, visible);
}

class ToggleOpt extends OptDef {
  final bool defaultValue;
  const ToggleOpt(
    super.key,
    super.label,
    this.defaultValue, [
    super.visible,
  ]);
}

OptsMap defaultOpts(List<OptDef> defs) {
  final out = <String, Object?>{};
  for (final d in defs) {
    out[d.key] = switch (d) {
      SegOpt(:final defaultValue) => defaultValue,
      TextOpt(:final defaultValue) => defaultValue,
      ToggleOpt(:final defaultValue) => defaultValue,
    };
  }
  return out;
}

extension OptsLookup on OptsMap {
  String str(String key, [String fallback = '']) {
    final v = this[key];
    return v is String ? v : (v?.toString() ?? fallback);
  }

  bool flag(String key, [bool fallback = false]) {
    final v = this[key];
    if (v is bool) return v;
    if (v is String) return v == 'true';
    return fallback;
  }

  double numVal(String key, [double fallback = 0]) {
    final v = this[key];
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }

  int intVal(String key, [int fallback = 0]) {
    final v = this[key];
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }
}

class StepSpec {
  final String title;
  final List<OptDef> opts;
  final OptsMap fixed;
  const StepSpec(this.title, this.opts, this.fixed);
}

class WorkflowStep {
  final String id;
  final String op;
  final OptsMap opts;

  const WorkflowStep({required this.id, required this.op, required this.opts});

  WorkflowStep copyWith({String? id, String? op, OptsMap? opts}) =>
      WorkflowStep(id: id ?? this.id, op: op ?? this.op, opts: opts ?? this.opts);

  Map<String, Object?> toJson() => {'id': id, 'op': op, 'opts': opts};

  factory WorkflowStep.fromJson(Map<String, Object?> json) => WorkflowStep(
        id: (json['id'] as String?) ?? '',
        op: (json['op'] as String?) ?? '',
        opts: (json['opts'] as Map?)?.cast<String, Object?>() ?? const {},
      );
}

class PageOrder {
  final int index;
  final int rot;
  final bool deleted;

  const PageOrder({required this.index, this.rot = 0, this.deleted = false});

  PageOrder copyWith({int? index, int? rot, bool? deleted}) => PageOrder(
        index: index ?? this.index,
        rot: rot ?? this.rot,
        deleted: deleted ?? this.deleted,
      );

  Map<String, Object?> toJson() => {'i': index, 'rot': rot, 'del': deleted};

  factory PageOrder.fromJson(Map<String, Object?> json) => PageOrder(
        index: (json['i'] as num?)?.toInt() ?? 0,
        rot: (json['rot'] as num?)?.toInt() ?? 0,
        deleted: (json['del'] as bool?) ?? false,
      );
}

const String defaultPenHex = '#0F172A';

class SignItem {
  final int page;
  final String kind; // 'text' | 'image'
  final double x;
  final double y;
  final double size;
  final String text;
  final String? color;
  final double w;
  final double h;
  final String path;
  final double angle;
  final double opacity;

  const SignItem({
    required this.page,
    required this.kind,
    required this.x,
    required this.y,
    this.size = 0,
    this.text = '',
    this.color,
    this.w = 0,
    this.h = 0,
    this.path = '',
    this.angle = 0,
    this.opacity = 1,
  });

  SignItem copyWith({
    int? page,
    String? kind,
    double? x,
    double? y,
    double? size,
    String? text,
    String? color,
    double? w,
    double? h,
    String? path,
    double? angle,
    double? opacity,
  }) =>
      SignItem(
        page: page ?? this.page,
        kind: kind ?? this.kind,
        x: x ?? this.x,
        y: y ?? this.y,
        size: size ?? this.size,
        text: text ?? this.text,
        color: color ?? this.color,
        w: w ?? this.w,
        h: h ?? this.h,
        path: path ?? this.path,
        angle: angle ?? this.angle,
        opacity: opacity ?? this.opacity,
      );

  Map<String, Object?> toJson() => {
        'page': page,
        'kind': kind,
        'x': x,
        'y': y,
        'size': size,
        'text': text,
        if (color != null) 'color': color,
        'w': w,
        'h': h,
        'uri': path,
        'angle': angle,
        'opacity': opacity,
      };

  factory SignItem.fromJson(Map<String, Object?> json) => SignItem(
        page: (json['page'] as num?)?.toInt() ?? 0,
        kind: (json['kind'] as String?) ?? 'text',
        x: (json['x'] as num?)?.toDouble() ?? 0.1,
        y: (json['y'] as num?)?.toDouble() ?? 0.1,
        size: (json['size'] as num?)?.toDouble() ?? 0.028,
        text: (json['text'] as String?) ?? '',
        color: json['color'] as String?,
        w: (json['w'] as num?)?.toDouble() ?? 0,
        h: (json['h'] as num?)?.toDouble() ?? 0,
        path: (json['uri'] as String?) ?? '',
        angle: (json['angle'] as num?)?.toDouble() ?? 0,
        opacity: (json['opacity'] as num?)?.toDouble() ?? 1,
      );
}

// ── Scanner & Review models ──────────────────────────────────────────────────

class ScanCrop {
  final double x;
  final double y;
  final double w;
  final double h;

  const ScanCrop(this.x, this.y, this.w, this.h);

  @override
  bool operator ==(Object other) =>
      other is ScanCrop &&
      other.x == x &&
      other.y == y &&
      other.w == w &&
      other.h == h;

  @override
  int get hashCode => Object.hash(x, y, w, h);
}

class ScanPlaced {
  final int img;
  final ScanCrop crop;
  final double x;
  final double y;
  final double w;
  final double h;
  const ScanPlaced(this.img, this.crop, this.x, this.y, this.w, this.h);
}

class ScanSheet {
  final double width;
  final double height;
  final List<ScanPlaced> items;
  const ScanSheet(this.width, this.height, this.items);
}

class ScanStroke {
  final String shape; // 'path' | 'rect' | 'fill' | 'ellipse'
  final List<double> points;
  final double width;
  final String color;

  const ScanStroke({
    this.shape = 'path',
    this.points = const [],
    this.width = 0.01,
    this.color = '#000000',
  });

  Map<String, Object?> toJson() => {
        'shape': shape,
        'points': points,
        'width': width,
        'color': color,
      };

  factory ScanStroke.fromJson(Map<String, Object?> json) => ScanStroke(
        shape: (json['shape'] as String?) ?? 'path',
        points: ((json['points'] as List?) ?? const [])
            .map((e) => (e as num).toDouble())
            .toList(),
        width: (json['width'] as num?)?.toDouble() ?? 0.01,
        color: (json['color'] as String?) ?? '#000000',
      );
}

class ScanShot {
  final String src;
  final int width;
  final int height;
  final List<double>? detected;
  final List<double>? corners;
  final int rotation;
  final String filter;
  final double brightness;
  final double contrast;
  final List<ScanStroke> strokes;
  final int rev;
  final String? out;
  final int? outRev;
  final int? outW;
  final int? outH;
  final String? bg;

  const ScanShot({
    required this.src,
    required this.width,
    required this.height,
    this.detected,
    this.corners,
    this.rotation = 0,
    this.filter = 'original',
    this.brightness = 0,
    this.contrast = 0,
    this.strokes = const [],
    this.rev = 1,
    this.out,
    this.outRev,
    this.outW,
    this.outH,
    this.bg,
  });

  bool get rendered => out != null && outRev == rev;
  int get shownW => outW ?? width;
  int get shownH => outH ?? height;

  ScanShot withDefaults(String kind, List<double>? detectedCorners) => copyWith(
        corners: kind == 'whiteboard' ? null : detectedCorners,
        clearCorners: kind == 'whiteboard',
        rotation: 0,
        filter: switch (kind) {
          'whiteboard' => 'whiteboard',
          'id' || 'card' => 'original',
          _ => 'auto',
        },
        brightness: 0,
        contrast: 0,
        strokes: const [],
        rev: rev + 1,
      );

  ScanShot copyWith({
    String? src,
    int? width,
    int? height,
    List<double>? detected,
    List<double>? corners,
    bool clearCorners = false,
    int? rotation,
    String? filter,
    double? brightness,
    double? contrast,
    List<ScanStroke>? strokes,
    int? rev,
    String? out,
    int? outRev,
    int? outW,
    int? outH,
    String? bg,
  }) =>
      ScanShot(
        src: src ?? this.src,
        width: width ?? this.width,
        height: height ?? this.height,
        detected: detected ?? this.detected,
        corners: clearCorners ? null : (corners ?? this.corners),
        rotation: rotation ?? this.rotation,
        filter: filter ?? this.filter,
        brightness: brightness ?? this.brightness,
        contrast: contrast ?? this.contrast,
        strokes: strokes ?? this.strokes,
        rev: rev ?? this.rev,
        out: out ?? this.out,
        outRev: outRev ?? this.outRev,
        outW: outW ?? this.outW,
        outH: outH ?? this.outH,
        bg: bg ?? this.bg,
      );

  Map<String, Object?> toJson() => {
        'src': src,
        'width': width,
        'height': height,
        if (detected != null) 'detected': detected,
        if (corners != null) 'corners': corners,
        'rotation': rotation,
        'filter': filter,
        'brightness': brightness,
        'contrast': contrast,
        'strokes': strokes.map((s) => s.toJson()).toList(),
        'rev': rev,
        if (out != null) 'out': out,
        if (outRev != null) 'outRev': outRev,
        if (outW != null) 'outW': outW,
        if (outH != null) 'outH': outH,
        if (bg != null) 'bg': bg,
      };

  factory ScanShot.fromJson(Map<String, Object?> json) => ScanShot(
        src: (json['src'] as String?) ?? '',
        width: (json['width'] as num?)?.toInt() ?? 1,
        height: (json['height'] as num?)?.toInt() ?? 1,
        detected: (json['detected'] as List?)
            ?.map((e) => (e as num).toDouble())
            .toList(),
        corners: (json['corners'] as List?)
            ?.map((e) => (e as num).toDouble())
            .toList(),
        rotation: (json['rotation'] as num?)?.toInt() ?? 0,
        filter: (json['filter'] as String?) ?? 'original',
        brightness: (json['brightness'] as num?)?.toDouble() ?? 0,
        contrast: (json['contrast'] as num?)?.toDouble() ?? 0,
        strokes: ((json['strokes'] as List?) ?? const [])
            .map((e) => ScanStroke.fromJson((e as Map).cast<String, Object?>()))
            .toList(),
        rev: (json['rev'] as num?)?.toInt() ?? 1,
        out: json['out'] as String?,
        outRev: (json['outRev'] as num?)?.toInt(),
        outW: (json['outW'] as num?)?.toInt(),
        outH: (json['outH'] as num?)?.toInt(),
        bg: json['bg'] as String?,
      );
}

class ScanPage {
  final String id;
  final String kind; // 'whiteboard' | 'book' | 'doc' | 'id' | 'card'
  final String size; // 'fit' | 'A4-portrait' | ...
  final List<ScanShot> shots;

  const ScanPage({
    required this.id,
    required this.kind,
    required this.size,
    required this.shots,
  });

  ScanPage copyWith({String? id, String? kind, String? size, List<ScanShot>? shots}) =>
      ScanPage(
        id: id ?? this.id,
        kind: kind ?? this.kind,
        size: size ?? this.size,
        shots: shots ?? this.shots,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind,
        'size': size,
        'shots': shots.map((s) => s.toJson()).toList(),
      };

  factory ScanPage.fromJson(Map<String, Object?> json) => ScanPage(
        id: (json['id'] as String?) ?? '',
        kind: (json['kind'] as String?) ?? 'doc',
        size: (json['size'] as String?) ?? 'fit',
        shots: ((json['shots'] as List?) ?? const [])
            .map((e) => ScanShot.fromJson((e as Map).cast<String, Object?>()))
            .toList(),
      );
}

class PdfRef {
  final String path;
  final String name;
  const PdfRef(this.path, this.name);

  Map<String, Object?> toJson() => {'uri': path, 'name': name};
  factory PdfRef.fromJson(Map<String, Object?> json) =>
      PdfRef((json['uri'] as String?) ?? '', (json['name'] as String?) ?? '');
}

class SavedScanSnapshot {
  final String name;
  final List<ScanPage> pages;
  const SavedScanSnapshot(this.name, this.pages);

  Map<String, Object?> toJson() => {
        'name': name,
        'pages': pages.map((p) => p.toJson()).toList(),
      };

  factory SavedScanSnapshot.fromJson(Map<String, Object?> json) =>
      SavedScanSnapshot(
        (json['name'] as String?) ?? '',
        ((json['pages'] as List?) ?? const [])
            .map((e) => ScanPage.fromJson((e as Map).cast<String, Object?>()))
            .toList(),
      );
}

class ScanDoc {
  final String id;
  final String name;
  final int created;
  final int modified;
  final List<ScanPage> pages;
  final PdfRef? pdf;
  final SavedScanSnapshot? saved;

  const ScanDoc({
    required this.id,
    required this.name,
    required this.created,
    required this.modified,
    required this.pages,
    this.pdf,
    this.saved,
  });

  bool get isRendered => pages.every((p) => p.shots.every((s) => s.rendered));

  bool get isDirty {
    if (saved == null) return true;
    if (saved!.name != name) return true;
    if (saved!.pages.length != pages.length) return true;
    for (var i = 0; i < pages.length; i++) {
      final a = saved!.pages[i];
      final b = pages[i];
      if (a.id != b.id || a.kind != b.kind || a.size != b.size) return true;
      if (a.shots.length != b.shots.length) return true;
      for (var j = 0; j < a.shots.length; j++) {
        final sa = a.shots[j];
        final sb = b.shots[j];
        if (sa.src != sb.src ||
            sa.rotation != sb.rotation ||
            sa.filter != sb.filter ||
            sa.brightness != sb.brightness ||
            sa.contrast != sb.contrast ||
            '${sa.corners}' != '${sb.corners}' ||
            '${sa.strokes.map((s) => s.toJson()).toList()}' !=
                '${sb.strokes.map((s) => s.toJson()).toList()}') {
          return true;
        }
      }
    }
    return false;
  }

  ScanDoc copyWith({
    String? id,
    String? name,
    int? created,
    int? modified,
    List<ScanPage>? pages,
    PdfRef? pdf,
    SavedScanSnapshot? saved,
  }) =>
      ScanDoc(
        id: id ?? this.id,
        name: name ?? this.name,
        created: created ?? this.created,
        modified: modified ?? this.modified,
        pages: pages ?? this.pages,
        pdf: pdf ?? this.pdf,
        saved: saved ?? this.saved,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'created': created,
        'modified': modified,
        'pages': pages.map((p) => p.toJson()).toList(),
        if (pdf != null) 'pdf': pdf!.toJson(),
        if (saved != null) 'saved': saved!.toJson(),
      };

  factory ScanDoc.fromJson(Map<String, Object?> json) => ScanDoc(
        id: (json['id'] as String?) ?? '',
        name: (json['name'] as String?) ?? 'Scan',
        created: (json['created'] as num?)?.toInt() ?? 0,
        modified: (json['modified'] as num?)?.toInt() ?? 0,
        pages: ((json['pages'] as List?) ?? const [])
            .map((e) => ScanPage.fromJson((e as Map).cast<String, Object?>()))
            .toList(),
        pdf: json['pdf'] is Map
            ? PdfRef.fromJson((json['pdf'] as Map).cast<String, Object?>())
            : null,
        saved: json['saved'] is Map
            ? SavedScanSnapshot.fromJson(
                (json['saved'] as Map).cast<String, Object?>(),
              )
            : null,
      );
}

// ── File & Drive models ──────────────────────────────────────────────────────

class SavedFile {
  final String name;
  final String path;
  final int size;
  final int modified;
  const SavedFile({
    required this.name,
    required this.path,
    required this.size,
    required this.modified,
  });
}

class SavedFolder {
  final String name;
  final String path;
  const SavedFolder({required this.name, required this.path});
}

class PickedFile {
  final String name;
  final String path;
  final int? size;
  const PickedFile({required this.name, required this.path, this.size});

  Map<String, Object?> toJson() => {'name': name, 'uri': path, 'size': size};
  factory PickedFile.fromJson(Map<String, Object?> json) => PickedFile(
        name: (json['name'] as String?) ?? '',
        path: (json['uri'] as String?) ?? '',
        size: (json['size'] as num?)?.toInt(),
      );
}

class ToolDraft {
  final String tool;
  final List<PickedFile> files;
  final OptsMap opts;
  const ToolDraft({required this.tool, required this.files, required this.opts});

  Map<String, Object?> toJson() => {
        'tool': tool,
        'files': files.map((f) => f.toJson()).toList(),
        'opts': opts,
      };

  factory ToolDraft.fromJson(Map<String, Object?> json) => ToolDraft(
        tool: (json['tool'] as String?) ?? '',
        files: ((json['files'] as List?) ?? const [])
            .map((e) => PickedFile.fromJson((e as Map).cast<String, Object?>()))
            .toList(),
        opts: (json['opts'] as Map?)?.cast<String, Object?>() ?? const {},
      );
}

class SyncedEntry {
  final String id;
  final String driveModified;
  final int localModified;
  final int size;

  const SyncedEntry({
    required this.id,
    required this.driveModified,
    required this.localModified,
    required this.size,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'driveModified': driveModified,
        'localModified': localModified,
        'size': size,
      };

  factory SyncedEntry.fromJson(Map<String, Object?> json) => SyncedEntry(
        id: (json['id'] as String?) ?? '',
        driveModified: (json['driveModified'] as String?) ?? '',
        localModified: (json['localModified'] as num?)?.toInt() ?? 0,
        size: (json['size'] as num?)?.toInt() ?? 0,
      );
}

class BackupState {
  final bool enabled;
  final String? email;
  final String? folderId;
  final Map<String, SyncedEntry> entries;
  final Map<String, String> folders;
  final Map<String, bool> driveOnly;
  final int? lastSync;
  final String? error;

  const BackupState({
    this.enabled = false,
    this.email,
    this.folderId,
    this.entries = const {},
    this.folders = const {},
    this.driveOnly = const {},
    this.lastSync,
    this.error,
  });

  BackupState copyWith({
    bool? enabled,
    String? email,
    String? folderId,
    Map<String, SyncedEntry>? entries,
    Map<String, String>? folders,
    Map<String, bool>? driveOnly,
    int? lastSync,
    String? error,
    bool clearError = false,
  }) =>
      BackupState(
        enabled: enabled ?? this.enabled,
        email: email ?? this.email,
        folderId: folderId ?? this.folderId,
        entries: entries ?? this.entries,
        folders: folders ?? this.folders,
        driveOnly: driveOnly ?? this.driveOnly,
        lastSync: lastSync ?? this.lastSync,
        error: clearError ? null : (error ?? this.error),
      );

  Map<String, Object?> toJson() => {
        'enabled': enabled,
        if (email != null) 'email': email,
        if (folderId != null) 'folderId': folderId,
        'entries': entries.map((k, v) => MapEntry(k, v.toJson())),
        'folders': folders,
        'driveOnly': driveOnly,
        if (lastSync != null) 'lastSync': lastSync,
        if (error != null) 'error': error,
      };

  factory BackupState.fromJson(Map<String, Object?> json) => BackupState(
        enabled: (json['enabled'] as bool?) ?? false,
        email: json['email'] as String?,
        folderId: json['folderId'] as String?,
        entries: ((json['entries'] as Map?) ?? const {}).map(
          (k, v) => MapEntry(
            k.toString(),
            SyncedEntry.fromJson((v as Map).cast<String, Object?>()),
          ),
        ),
        folders: ((json['folders'] as Map?) ?? const {})
            .map((k, v) => MapEntry(k.toString(), v.toString())),
        driveOnly: ((json['driveOnly'] as Map?) ?? const {})
            .map((k, v) => MapEntry(k.toString(), v == true)),
        lastSync: (json['lastSync'] as num?)?.toInt(),
        error: json['error'] as String?,
      );
}

class DriveFile {
  final String id;
  final String name;
  final String folder;
  final int size;
  final int modified;
  final String modifiedTime;

  const DriveFile({
    required this.id,
    required this.name,
    required this.folder,
    required this.size,
    required this.modified,
    required this.modifiedTime,
  });
}

class DriveListing {
  final List<String> folders;
  final List<DriveFile> files;
  const DriveListing(this.folders, this.files);
}
