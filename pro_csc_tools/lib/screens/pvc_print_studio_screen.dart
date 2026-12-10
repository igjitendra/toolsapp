import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

// Top-level isolate launchers prevent capturing `State` / `BuildContext` in AOT builds.
Future<Uint8List> _isolateBuildPvcPdf(
  List<PvcCardPair> pairs,
  PvcSheetOptions opts,
) =>
    Isolate.run(() => buildPvcPrintSheetPdfBytes(pairs, opts));

Future<List<Uint8List>> _isolateBuildPvcJpegs(
  List<PvcCardPair> pairs,
  PvcSheetOptions opts,
) =>
    Isolate.run(() => buildPvcPrintSheetJpegs(pairs, opts));

class PvcPrintStudioScreen extends StatefulWidget {
  final AppState appState;
  final void Function(String path, String name) onOpenViewer;
  final VoidCallback onOpenFiles;

  const PvcPrintStudioScreen({
    super.key,
    required this.appState,
    required this.onOpenViewer,
    required this.onOpenFiles,
  });

  @override
  State<PvcPrintStudioScreen> createState() => _PvcPrintStudioScreenState();
}

class _PvcPrintStudioScreenState extends State<PvcPrintStudioScreen> {
  int _tab = 0; // 0 = Cards & PDF, 1 = Layout & Clean, 2 = Export
  int _cardSeq = 2;
  final List<PvcCardPair> _pairs = [
    const PvcCardPair(
      id: 'card_1',
      preset: PvcCardPreset.aadhaar,
      label: 'Aadhaar Card',
    ),
  ];
  PvcSheetOptions _opts = const PvcSheetOptions();

  bool _busy = false;
  String? _statusMsg;
  String? _savedPdfPath;
  String? _savedPdfName;

  Directory get _pvcOutDir {
    final d = Directory(p.join(widget.appState.storage.rootFolder.path, 'PVC Print'));
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  void _invalidate() {
    _savedPdfPath = null;
    _savedPdfName = null;
    _statusMsg = null;
  }

  void _updatePair(int idx, PvcCardPair next) {
    setState(() {
      _pairs[idx] = next;
      _invalidate();
    });
  }

  void _toast(String msg, {bool error = false}) {
    final c = PaletteScope.of(context);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(msg, style: AppType.small(Colors.white)),
          backgroundColor: error ? c.accent : c.ink,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<Uint8List?> _pickRawImage(String source) async {
    if (source == 'camera') {
      final x = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 95,
      );
      if (x == null) return null;
      return x.readAsBytes();
    }
    final picked = source == 'gallery'
        ? await PlatformFiles.pickImages(multi: false)
        : await PlatformFiles.pickImageFiles(multi: false);
    if (picked.isEmpty) return null;
    return File(picked.first.path).readAsBytes();
  }

  Future<void> _pickCardFaceImage(
    int idx, {
    required bool isBack,
    required String source,
  }) async {
    try {
      final raw = await _pickRawImage(source);
      if (raw == null || raw.isEmpty || !mounted) return;
      final edited = await _openFaceEditorDialog(
        PvcCardFace(
          sourceBytes: raw,
          filter: _opts.whatsappFullPageMode
              ? PvcToneFilter.cleanDocBW
              : PvcToneFilter.crispColor,
        ),
        title: isBack ? 'Crop Back Side' : 'Crop Front Side',
      );
      if (edited == null || !mounted) return;
      final cur = _pairs[idx];
      _updatePair(
        idx,
        isBack ? cur.copyWith(back: edited) : cur.copyWith(front: edited),
      );
    } catch (e) {
      if (mounted) _toast('Could not load image: $e', error: true);
    }
  }

  Future<void> _importFromPdf(int idx) async {
    try {
      final picked = await PlatformFiles.pickPdfs(multi: false);
      if (picked.isEmpty || !mounted) return;
      setState(() => _busy = true);
      var bytes = await File(picked.first.path).readAsBytes();
      final backend = widget.appState.backend;

      if (await backend.isEncrypted(bytes)) {
        // Try empty password first for owner-locked e-Aadhaar/PAN PDFs
        var unlocked = await backend.unlockPdf(bytes, '');
        if (unlocked == null) {
          for (var attempt = 0; attempt < 3; attempt++) {
            if (!mounted) return;
            final pwd = await showPromptDialog(
              context,
              title: attempt == 0 ? 'PDF Password Required' : 'Wrong Password, Retry',
              subtitle: 'e.g. first 4 letters + birth year (Aadhaar)',
              obscure: true,
              submitLabel: 'Unlock PDF',
            );
            if (pwd == null) {
              setState(() => _busy = false);
              return;
            }
            unlocked = await backend.unlockPdf(bytes, pwd);
            if (unlocked != null) break;
          }
        }
        if (unlocked == null) {
          if (mounted) _toast('Could not unlock PDF.', error: true);
          return;
        }
        bytes = unlocked;
      }

      final pages = await backend.pageCount(bytes);
      if (pages <= 0) {
        if (mounted) _toast('PDF has zero pages.', error: true);
        return;
      }

      final pageJpegs = <Uint8List>[];
      final limit = math.min(pages, 4);
      for (var i = 0; i < limit; i++) {
        pageJpegs.add(await backend.renderPageJpeg(bytes, i, maxWidth: 1800, quality: 95));
      }
      if (!mounted) return;
      setState(() => _busy = false);

      Uint8List selectedPage = pageJpegs.first;
      if (pageJpegs.length > 1) {
        final chosen = await showDialog<Uint8List>(
          context: context,
          builder: (dCtx) {
            final c = PaletteScope.of(dCtx);
            return AlertDialog(
              backgroundColor: c.surface,
              title: Text('Choose PDF Page', style: AppType.title(c.ink).copyWith(fontSize: 18)),
              content: SizedBox(
                width: 300,
                height: 240,
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: pageJpegs.length,
                  itemBuilder: (_, pi) => GestureDetector(
                    onTap: () => Navigator.pop(dCtx, pageJpegs[pi]),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: c.lineStrong),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Image.memory(pageJpegs[pi], fit: BoxFit.contain),
                    ),
                  ),
                ),
              ),
            );
          },
        );
        if (chosen == null || !mounted) return;
        selectedPage = chosen;
      }

      // Step 1: Crop Front
      final front = await _openFaceEditorDialog(
        PvcCardFace(sourceBytes: selectedPage, filter: PvcToneFilter.crispColor),
        title: 'Step 1: Crop Front Side',
      );
      if (front == null || !mounted) return;
      _updatePair(idx, _pairs[idx].copyWith(front: front));

      // Step 2: Optional Crop Back from same PDF page (very common for e-Aadhaar)
      final wantBack = await showDialog<bool>(
        context: context,
        builder: (dCtx) {
          final c = PaletteScope.of(dCtx);
          return AlertDialog(
            backgroundColor: c.surface,
            title: Text('Crop Back Side too?', style: AppType.title(c.ink).copyWith(fontSize: 18)),
            content: Text(
              'Is the Back side on the same PDF page? Tap "Crop Back" to cut it out now.',
              style: AppType.small(c.sub),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dCtx, false),
                child: Text('Front Only', style: AppType.label(c.sub)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dCtx, true),
                child: Text('Crop Back', style: AppType.label(c.accent)),
              ),
            ],
          );
        },
      );
      if (wantBack == true && mounted) {
        final back = await _openFaceEditorDialog(
          PvcCardFace(sourceBytes: selectedPage, filter: PvcToneFilter.crispColor),
          title: 'Step 2: Crop Back Side',
        );
        if (back != null && mounted) {
          _updatePair(idx, _pairs[idx].copyWith(back: back));
        }
      }
    } catch (e) {
      if (mounted) _toast('PDF error: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<PvcCardFace?> _openFaceEditorDialog(
    PvcCardFace initial, {
    required String title,
  }) {
    return showDialog<PvcCardFace>(
      context: context,
      builder: (_) => _PvcFaceCropDialog(face: initial, title: title),
    );
  }

  bool get _hasAnyFace => _pairs.any((p) => p.front != null || p.back != null);

  Future<void> _exportSheet({required bool asPdf, bool shareAfter = false}) async {
    if (!_hasAnyFace) {
      setState(() => _statusMsg = 'Upload or extract at least one card side first.');
      return;
    }
    setState(() {
      _busy = true;
      _statusMsg = null;
    });
    try {
      final pairsCopy = List<PvcCardPair>.of(_pairs);
      final optsCopy = _opts;
      if (asPdf) {
        final bytes = await _isolateBuildPvcPdf(pairsCopy, optsCopy);
        final stem = _opts.whatsappFullPageMode
            ? 'WA_Doc_Clean'
            : 'PVC_Sheet_${_opts.paper == PvcSheetPaper.photo4x6 ? '4x6' : 'A4'}';
        final outFile = widget.appState.storage.freeFile(stem, 'pdf', _pvcOutDir);
        await outFile.writeAsBytes(bytes, flush: true);
        widget.appState.storage.notifyChanged();
        final name = p.basename(outFile.path);
        if (!mounted) return;
        setState(() {
          _savedPdfPath = outFile.path;
          _savedPdfName = name;
        });
        if (shareAfter) {
          await PlatformFiles.shareFile(outFile.path, title: name);
        } else {
          widget.onOpenViewer(outFile.path, name);
        }
      } else {
        final jpgPages = await _isolateBuildPvcJpegs(pairsCopy, optsCopy);
        String? lastPath;
        for (var i = 0; i < jpgPages.length; i++) {
          final outFile = widget.appState.storage.freeFile(
            'PVC_Sheet_${i + 1}',
            'jpg',
            _pvcOutDir,
          );
          await outFile.writeAsBytes(jpgPages[i], flush: true);
          lastPath = outFile.path;
        }
        widget.appState.storage.notifyChanged();
        if (!mounted) return;
        if (shareAfter && lastPath != null) {
          await PlatformFiles.shareFile(lastPath, title: 'PVC Sheet');
        } else {
          _toast('Saved ${jpgPages.length} sheet JPG(s) to PVC Print folder');
        }
      }
    } catch (e) {
      if (mounted) setState(() => _statusMsg = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final wide = MediaQuery.of(context).size.width >= 820;
    final placed = computePvcSheetLayout(_pairs, _opts);
    final pageCount = placed.isEmpty
        ? 0
        : placed.fold<int>(0, (m, e) => math.max(m, e.pageIndex)) + 1;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 14, 4),
              child: Row(
                children: [
                  IconButton(
                    icon: MdiIcon(Mdi.arrowLeft, color: c.ink),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('PVC & Multi-ID Print Studio',
                            style: AppType.bold(c.ink).copyWith(fontSize: 17)),
                        Text(
                          '${_opts.paper == PvcSheetPaper.a4 ? 'A4' : '4×6'} • ${placed.length} faces on ${math.max(1, pageCount)} page(s)${_opts.mirrorAll ? ' • Mirrored' : ''}',
                          style: AppType.small(c.sub).copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  if (_savedPdfPath != null)
                    TapBounce(
                      scaleTo: 0.94,
                      borderRadius: BorderRadius.circular(999),
                      onTap: () {
                        Navigator.of(context).pop();
                        widget.onOpenFiles();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: c.accentSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text('Files', style: AppType.label(c.accentInk)),
                      ),
                    ),
                ],
              ),
            ),

            Expanded(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 5,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: _buildSheetPreview(c, placed),
                          ),
                        ),
                        Container(width: 0.7, color: c.line),
                        Expanded(flex: 6, child: _buildControlsPane(c)),
                      ],
                    )
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                          child: SizedBox(
                            height: 205,
                            child: _buildSheetPreview(c, placed),
                          ),
                        ),
                        Expanded(child: _buildControlsPane(c)),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSheetPreview(AppPalette c, List<PvcPlacedItem> placed) {
    final (wMm, hMm) = _opts.paperSizeMm;
    final page0 = placed.where((e) => e.pageIndex == 0).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadii.group),
        border: Border.all(color: c.lineStrong, width: 0.7),
      ),
      child: Center(
        child: AspectRatio(
          aspectRatio: wMm / hMm,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: c.lineStrong, width: 1),
            ),
            child: LayoutBuilder(
              builder: (_, box) {
                if (page0.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MdiIcon(Mdi.printerOutline, size: 28, color: c.accent),
                        const SizedBox(height: 4),
                        Text('Sheet Preview', style: AppType.caption(c.sub)),
                      ],
                    ),
                  );
                }
                final sx = box.maxWidth / wMm;
                final sy = box.maxHeight / hMm;
                return Stack(
                  children: [
                    for (final it in page0)
                      Positioned(
                        left: it.xMm * sx,
                        top: it.yMm * sy,
                        width: it.wMm * sx,
                        height: it.hMm * sy,
                        child: Container(
                          decoration: BoxDecoration(
                            border: _opts.cutMarks == PvcCutMarks.none
                                ? null
                                : Border.all(color: const Color(0xFF94A3B8), width: 0.6),
                          ),
                          child: Transform(
                            alignment: Alignment.center,
                            transform: (it.face.mirrorH || _opts.mirrorAll)
                                ? (Matrix4.identity()..scale(-1.0, 1.0, 1.0))
                                : Matrix4.identity(),
                            child: RotatedBox(
                              quarterTurns: it.face.rotateTurns % 4,
                              child: Image.memory(
                                it.face.sourceBytes,
                                fit: _opts.whatsappFullPageMode
                                    ? BoxFit.contain
                                    : BoxFit.cover,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildControlsPane(AppPalette c) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SegmentedPill<int>(
            items: const [
              (0, '1. Cards & PDF'),
              (1, '2. Layout'),
              (2, '3. Print / Save'),
            ],
            value: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
        ),
        if (_statusMsg != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: c.accentSoft,
                borderRadius: BorderRadius.circular(AppRadii.control),
              ),
              child: Text(_statusMsg!, style: AppType.small(c.accentInk)),
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            children: [
              if (_tab == 0) _buildCardsTab(c),
              if (_tab == 1) _buildLayoutTab(c),
              if (_tab == 2) _buildExportTab(c),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: c.surface,
            border: Border(top: BorderSide(color: c.line, width: 0.7)),
          ),
          child: Row(
            children: [
              Expanded(
                child: AppBtn(
                  'Print PDF Sheet',
                  icon: Mdi.filePdfBox,
                  kind: BtnKind.accent,
                  busy: _busy,
                  enabled: _hasAnyFace,
                  onTap: () => _exportSheet(asPdf: true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppBtn(
                  'Share',
                  icon: Mdi.shareVariantOutline,
                  kind: BtnKind.primary,
                  busy: _busy,
                  enabled: _hasAnyFace,
                  onTap: () => _exportSheet(asPdf: true, shareAfter: true),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCardsTab(AppPalette c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < _pairs.length; i++) ...[
          _buildCardPairGroup(c, _pairs[i], i),
          const SizedBox(height: 12),
        ],
        AppBtn(
          '+ Add Another Card / Doc (${_pairs.length})',
          icon: Mdi.plus,
          kind: BtnKind.secondary,
          onTap: () => setState(() {
            _pairs.add(
              PvcCardPair(
                id: 'card_${_cardSeq++}',
                preset: PvcCardPreset.pan,
                label: 'Card ${_pairs.length + 1}',
              ),
            );
            _invalidate();
          }),
        ),
      ],
    );
  }

  Widget _buildCardPairGroup(AppPalette c, PvcCardPair card, int idx) {
    return GroupCard(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: Text('${idx + 1}. ${card.label}', style: AppType.bold(c.ink)),
              ),
              // Copies counter
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    icon: MdiIcon(Mdi.chevronDown, size: 18, color: c.sub),
                    onPressed: card.copies <= 1
                        ? null
                        : () => _updatePair(idx, card.copyWith(copies: card.copies - 1)),
                  ),
                  Text('×${card.copies}', style: AppType.label(c.accentInk)),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    icon: MdiIcon(Mdi.chevronUp, size: 18, color: c.sub),
                    onPressed: card.copies >= 5
                        ? null
                        : () => _updatePair(idx, card.copyWith(copies: card.copies + 1)),
                  ),
                ],
              ),
              if (_pairs.length > 1)
                IconButton(
                  icon: MdiIcon(Mdi.trashCanOutline, size: 18, color: c.sub),
                  onPressed: () => setState(() {
                    _pairs.removeAt(idx);
                    _invalidate();
                  }),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 36,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            scrollDirection: Axis.horizontal,
            children: [
              for (final preset in PvcCardPreset.values) ...[
                _pill(
                  c,
                  pvcPresetLabel(preset),
                  card.preset == preset,
                  () => _updatePair(
                    idx,
                    card.copyWith(preset: preset, label: pvcPresetLabel(preset)),
                  ),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: _faceSlotTile(
                  c,
                  label: 'Front Side',
                  face: card.front,
                  onPickGallery: () => _pickCardFaceImage(idx, isBack: false, source: 'gallery'),
                  onPickCamera: () => _pickCardFaceImage(idx, isBack: false, source: 'camera'),
                  onEdit: card.front == null
                      ? null
                      : () async {
                          final ed = await _openFaceEditorDialog(
                            card.front!,
                            title: 'Edit Front Side',
                          );
                          if (ed != null && mounted) {
                            _updatePair(idx, card.copyWith(front: ed));
                          }
                        },
                  onClear: () => _updatePair(idx, card.copyWith(clearFront: true)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _faceSlotTile(
                  c,
                  label: 'Back Side',
                  face: card.back,
                  onPickGallery: () => _pickCardFaceImage(idx, isBack: true, source: 'gallery'),
                  onPickCamera: () => _pickCardFaceImage(idx, isBack: true, source: 'camera'),
                  onEdit: card.back == null
                      ? null
                      : () async {
                          final ed = await _openFaceEditorDialog(
                            card.back!,
                            title: 'Edit Back Side',
                          );
                          if (ed != null && mounted) {
                            _updatePair(idx, card.copyWith(back: ed));
                          }
                        },
                  onClear: () => _updatePair(idx, card.copyWith(clearBack: true)),
                ),
              ),
            ],
          ),
        ),
        ListRow(
          leading: MdiIcon(Mdi.shieldCheckOutline, color: c.accent),
          title: 'Import from PDF (e-Aadhaar / e-PAN)',
          subtitle: 'Auto unlocks locked PDFs & crops Front/Back',
          chevron: true,
          onTap: () => _importFromPdf(idx),
        ),
      ],
    );
  }

  Widget _faceSlotTile(
    AppPalette c, {
    required String label,
    required PvcCardFace? face,
    required VoidCallback onPickGallery,
    required VoidCallback onPickCamera,
    VoidCallback? onEdit,
    required VoidCallback onClear,
  }) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: c.lineStrong, width: 0.7),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label, style: AppType.label(c.ink).copyWith(fontSize: 11.5)),
              ),
              if (face != null)
                GestureDetector(
                  onTap: onClear,
                  child: MdiIcon(Mdi.close, size: 16, color: c.sub),
                ),
            ],
          ),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: onEdit ?? onPickGallery,
            child: Container(
              height: 58,
              width: double.infinity,
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(8),
              ),
              child: face == null
                  ? IconButton(
                      icon: MdiIcon(Mdi.imageMultipleOutline, size: 22, color: c.accent),
                      onPressed: onPickGallery,
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(face.sourceBytes, fit: BoxFit.cover),
                    ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TapBounce(
                  onTap: onPickGallery,
                  child: Center(
                    child: Text('Gallery', style: AppType.caption(c.accentInk)),
                  ),
                ),
              ),
              Container(width: 0.6, height: 14, color: c.lineStrong),
              Expanded(
                child: TapBounce(
                  onTap: onPickCamera,
                  child: Center(
                    child: Text('Camera', style: AppType.caption(c.accentInk)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLayoutTab(AppPalette c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupLabel('Print Mode & Paper Size', first: true),
        GroupCard(
          children: [
            ListRow(
              title: 'WhatsApp Full-Page Clean Print',
              subtitle: 'Fits cleaned document/image full-page instead of CR-80 ID grid',
              trailing: Switch(
                value: _opts.whatsappFullPageMode,
                activeThumbColor: Colors.white,
                activeTrackColor: c.accent,
                onChanged: (v) {
                  setState(() {
                    _opts = _opts.copyWith(whatsappFullPageMode: v);
                    _invalidate();
                  });
                },
              ),
            ),
            ListRow(
              title: 'Mirror Flip All (PVC Inkjet Tray)',
              subtitle: 'Horizontally mirrors cards for thermal/inkjet PVC transfer',
              trailing: Switch(
                value: _opts.mirrorAll,
                activeThumbColor: Colors.white,
                activeTrackColor: c.accent,
                onChanged: (v) {
                  setState(() {
                    _opts = _opts.copyWith(mirrorAll: v);
                    _invalidate();
                  });
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Paper Sheet', style: AppType.caption(c.sub)),
                  const SizedBox(height: 6),
                  SegmentedPill<PvcSheetPaper>(
                    items: const [
                      (PvcSheetPaper.a4, 'A4 (210×297 mm)'),
                      (PvcSheetPaper.photo4x6, '4×6 Photo / Tray'),
                    ],
                    value: _opts.paper,
                    onChanged: (p) {
                      setState(() {
                        _opts = _opts.copyWith(paper: p);
                        _invalidate();
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  Text('Cut Guides', style: AppType.caption(c.sub)),
                  const SizedBox(height: 6),
                  SegmentedPill<PvcCutMarks>(
                    items: const [
                      (PvcCutMarks.none, 'None'),
                      (PvcCutMarks.hairlineBorder, 'Border'),
                      (PvcCutMarks.cornerTicks, 'Corner Ticks'),
                    ],
                    value: _opts.cutMarks,
                    onChanged: (cm) {
                      setState(() {
                        _opts = _opts.copyWith(cutMarks: cm);
                        _invalidate();
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Page Margin', style: AppType.item(c.ink)),
                      Text('${_opts.marginMm.round()} mm', style: AppType.label(c.accent)),
                    ],
                  ),
                  Slider(
                    value: _opts.marginMm,
                    min: 4,
                    max: 14,
                    divisions: 10,
                    activeColor: c.accent,
                    onChanged: (v) {
                      setState(() {
                        _opts = _opts.copyWith(marginMm: v.roundToDouble());
                        _invalidate();
                      });
                    },
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Card Gap', style: AppType.item(c.ink)),
                      Text('${_opts.gapMm.round()} mm', style: AppType.label(c.accent)),
                    ],
                  ),
                  Slider(
                    value: _opts.gapMm,
                    min: 2,
                    max: 10,
                    divisions: 8,
                    activeColor: c.accent,
                    onChanged: (v) {
                      setState(() {
                        _opts = _opts.copyWith(gapMm: v.roundToDouble());
                        _invalidate();
                      });
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildExportTab(AppPalette c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupLabel('Print & Export Options', first: true),
        GroupCard(
          children: [
            ListRow(
              leading: MdiIcon(Mdi.filePdfBox, color: c.accent),
              title: 'Save & Open A4 / 4×6 Print PDF',
              subtitle: 'Exact mm CR-80 (85.6 × 53.98 mm) vector sheet in Files',
              chevron: true,
              onTap: _busy ? null : () => _exportSheet(asPdf: true),
            ),
            ListRow(
              leading: MdiIcon(Mdi.imageOutline, color: c.accent),
              title: 'Export High-DPI Sheet JPG',
              subtitle: 'Ready for direct mobile photo-printer apps',
              chevron: true,
              onTap: _busy ? null : () => _exportSheet(asPdf: false),
            ),
            ListRow(
              leading: MdiIcon(Mdi.shareVariantOutline, color: c.accent),
              title: 'Share PDF via WhatsApp / Print',
              subtitle: 'Send ready-to-print sheet immediately',
              chevron: true,
              onTap: _busy ? null : () => _exportSheet(asPdf: true, shareAfter: true),
            ),
          ],
        ),
      ],
    );
  }

  Widget _pill(AppPalette c, String label, bool selected, VoidCallback onTap) =>
      TapBounce(
        scaleTo: 0.94,
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? c.accent : c.sunken,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? c.accent : c.lineStrong, width: 0.8),
          ),
          child: Text(
            label,
            style: AppType.label(selected ? Colors.white : c.ink).copyWith(fontSize: 11.5),
          ),
        ),
      );
}

class _PvcFaceCropDialog extends StatefulWidget {
  final PvcCardFace face;
  final String title;

  const _PvcFaceCropDialog({required this.face, required this.title});

  @override
  State<_PvcFaceCropDialog> createState() => _PvcFaceCropDialogState();
}

class _PvcFaceCropDialogState extends State<_PvcFaceCropDialog> {
  late PvcCardFace _f;

  @override
  void initState() {
    super.initState();
    _f = widget.face;
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.card)),
      title: Text(widget.title, style: AppType.title(c.ink).copyWith(fontSize: 18)),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 200,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(AppRadii.control),
                ),
                child: LayoutBuilder(
                  builder: (_, box) => Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(
                        child: Transform(
                          alignment: Alignment.center,
                          transform: _f.mirrorH
                              ? (Matrix4.identity()..scale(-1.0, 1.0, 1.0))
                              : Matrix4.identity(),
                          child: RotatedBox(
                            quarterTurns: _f.rotateTurns % 4,
                            child: Image.memory(_f.sourceBytes, fit: BoxFit.contain),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onPanUpdate: (d) {
                          final dx = d.delta.dx / math.max(1, box.maxWidth);
                          final dy = d.delta.dy / math.max(1, box.maxHeight);
                          final w = _f.cropRight - _f.cropLeft;
                          final h = _f.cropBottom - _f.cropTop;
                          final nl = (_f.cropLeft + dx).clamp(0.0, 1.0 - w).toDouble();
                          final nt = (_f.cropTop + dy).clamp(0.0, 1.0 - h).toDouble();
                          setState(() {
                            _f = _f.copyWith(
                              cropLeft: nl,
                              cropTop: nt,
                              cropRight: nl + w,
                              cropBottom: nt + h,
                            );
                          });
                        },
                        child: CustomPaint(painter: _FaceCropPainter(_f, c.accent)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text('Trim Area', style: AppType.small(c.sub)),
                  Expanded(
                    child: Slider(
                      value: (1.0 - (_f.cropRight - _f.cropLeft)).clamp(0.0, 0.72).toDouble(),
                      min: 0.0,
                      max: 0.72,
                      activeColor: c.accent,
                      onChanged: (trim) {
                        final cx = (_f.cropLeft + _f.cropRight) / 2;
                        final cy = (_f.cropTop + _f.cropBottom) / 2;
                        final half = (1.0 - trim) / 2;
                        final l = (cx - half).clamp(0.0, 1.0 - 2 * half).toDouble();
                        final t = (cy - half).clamp(0.0, 1.0 - 2 * half).toDouble();
                        setState(() {
                          _f = _f.copyWith(
                            cropLeft: l,
                            cropTop: t,
                            cropRight: (l + 2 * half).clamp(0.1, 1.0).toDouble(),
                            cropBottom: (t + 2 * half).clamp(0.1, 1.0).toDouble(),
                          );
                        });
                      },
                    ),
                  ),
                ],
              ),
              SegmentedPill<PvcToneFilter>(
                items: const [
                  (PvcToneFilter.original, 'Original'),
                  (PvcToneFilter.crispColor, 'Crisp Color'),
                  (PvcToneFilter.cleanDocBW, 'Clean B&W'),
                ],
                value: _f.filter,
                onChanged: (flt) => setState(() => _f = _f.copyWith(filter: flt)),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    icon: MdiIcon(Mdi.rotateRight, size: 17, color: c.accent),
                    label: Text('90°', style: AppType.label(c.ink)),
                    onPressed: () =>
                        setState(() => _f = _f.copyWith(rotateTurns: (_f.rotateTurns + 1) % 4)),
                  ),
                  TextButton.icon(
                    icon: MdiIcon(Mdi.swapHorizontal, size: 17, color: c.accent),
                    label: Text(_f.mirrorH ? 'Mirrored' : 'Mirror', style: AppType.label(c.ink)),
                    onPressed: () => setState(() => _f = _f.copyWith(mirrorH: !_f.mirrorH)),
                  ),
                  TextButton(
                    onPressed: () => setState(
                      () => _f = _f.copyWith(
                        cropLeft: 0,
                        cropTop: 0,
                        cropRight: 1,
                        cropBottom: 1,
                        rotateTurns: 0,
                      ),
                    ),
                    child: Text('Reset', style: AppType.label(c.sub)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel', style: AppType.label(c.sub)),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_f),
          child: Text('Apply', style: AppType.label(c.accent)),
        ),
      ],
    );
  }
}

class _FaceCropPainter extends CustomPainter {
  final PvcCardFace face;
  final Color accent;
  _FaceCropPainter(this.face, this.accent);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTRB(
      face.cropLeft * size.width,
      face.cropTop * size.height,
      face.cropRight * size.width,
      face.cropBottom * size.height,
    );
    final scrim = Path()
      ..addRect(Offset.zero & size)
      ..addRect(rect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(scrim, Paint()..color = Colors.black.withValues(alpha: 0.5));
    canvas.drawRect(
      rect,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_FaceCropPainter old) => old.face != face;
}
