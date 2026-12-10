import 'dart:io';
import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

class _PickedImageItem {
  final String name;
  final String path;
  final int? size;
  int quarterTurns;

  _PickedImageItem({
    required this.name,
    required this.path,
    this.size,
    this.quarterTurns = 0,
  });
}

class _BuildImagesArgs {
  final List<(String name, Uint8List bytes, int quarterTurns)> items;
  final String pageSize;
  final ImagePdfOrientation orientation;
  final ImagePdfMargin margin;
  final int quality;

  const _BuildImagesArgs({
    required this.items,
    required this.pageSize,
    required this.orientation,
    required this.margin,
    required this.quality,
  });
}

// Top-level isolate launcher prevents capturing `State` / `BuildContext` in AOT builds.
Future<Uint8List> _isolateBuildImagesPdf(_BuildImagesArgs args) =>
    Isolate.run(() => _buildImagesPdfWorker(args));

Future<Uint8List> _buildImagesPdfWorker(_BuildImagesArgs args) {
  return buildImagesPdfFromItems(
    [
      for (final e in args.items)
        ImagePdfItem(name: e.$1, bytes: e.$2, quarterTurns: e.$3),
    ],
    pageSize: args.pageSize,
    orientation: args.orientation,
    margin: args.margin,
    quality: args.quality,
  );
}

/// ProCscTools Native Image-to-PDF Studio matching all functional capabilities
/// of `procsctools.in/tools/image-to-pdf/` using Dark Red ProCscTools UI/UX.
class ImagesToPdfScreen extends StatefulWidget {
  final AppState appState;
  final void Function(String path, String name) onOpenViewer;
  final VoidCallback onOpenFiles;

  const ImagesToPdfScreen({
    super.key,
    required this.appState,
    required this.onOpenViewer,
    required this.onOpenFiles,
  });

  @override
  State<ImagesToPdfScreen> createState() => _ImagesToPdfScreenState();
}

class _ImagesToPdfScreenState extends State<ImagesToPdfScreen> {
  final List<_PickedImageItem> _items = [];
  final _nameCtrl = TextEditingController(text: 'Images_PDF');

  String _pageSize = 'A4';
  ImagePdfOrientation _orientation = ImagePdfOrientation.auto;
  ImagePdfMargin _margin = ImagePdfMargin.normal;
  int _quality = 85;

  bool _busy = false;
  String _busyLabel = '';
  String? _error;
  SavedFile? _savedPdf;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickGallery() async {
    try {
      final picked = await PlatformFiles.pickImages(multi: true);
      if (picked.isEmpty || !mounted) return;
      setState(() {
        for (final f in picked) {
          _items.add(_PickedImageItem(name: f.name, path: f.path, size: f.size));
        }
        _error = null;
        _savedPdf = null;
      });
    } on UserError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not read photos: $e');
    }
  }

  Future<void> _pickCamera() async {
    try {
      final shot = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 95,
      );
      if (shot == null || !mounted) return;
      final file = File(shot.path);
      final sz = file.existsSync() ? file.lengthSync() : null;
      setState(() {
        _items.add(
          _PickedImageItem(
            name: shot.name.isNotEmpty ? shot.name : 'Camera_${_items.length + 1}.jpg',
            path: shot.path,
            size: sz,
          ),
        );
        _error = null;
        _savedPdf = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Camera unavailable: $e');
    }
  }

  void _sortByName() {
    setState(() {
      _items.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      _savedPdf = null;
    });
  }

  Future<void> _clearAll() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Clear Selected Photos?',
      message: 'Remove all ${_items.length} photos from the list.',
      confirmLabel: 'Clear All',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() {
      _items.clear();
      _error = null;
      _savedPdf = null;
    });
  }

  Future<void> _runBuild({required bool previewOnly}) async {
    if (_busy) return;
    if (_items.isEmpty) {
      setState(() => _error = 'Select at least one photo first.');
      return;
    }

    setState(() {
      _busy = true;
      _busyLabel = 'Reading ${_items.length} photos...';
      _error = null;
    });

    try {
      final loaded = <(String, Uint8List, int)>[];
      for (var i = 0; i < _items.length; i++) {
        final it = _items[i];
        final f = File(it.path);
        if (!f.existsSync()) {
          failUser('File missing: ${it.name}');
        }
        final bytes = await f.readAsBytes();
        loaded.add((it.name, bytes, it.quarterTurns));
      }

      if (!mounted) return;
      setState(() => _busyLabel = 'Converting ${_items.length} photos to PDF...');

      final args = _BuildImagesArgs(
        items: loaded,
        pageSize: _pageSize,
        orientation: _orientation,
        margin: _margin,
        quality: _quality,
      );
      final pdfBytes = await _isolateBuildImagesPdf(args);
      if (!mounted) return;

      final rawName = _nameCtrl.text
          .trim()
          .replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
      final cleanBase = rawName.isEmpty ? 'Images_PDF' : rawName;

      if (previewOnly) {
        final previewFile = widget.appState.storage.saveTempPreview(
          '$cleanBase (preview).pdf',
          pdfBytes,
        );
        widget.onOpenViewer(previewFile.path, '$cleanBase.pdf');
      } else {
        final saved = widget.appState.storage.saveBytes(cleanBase, 'pdf', pdfBytes);
        setState(() => _savedPdf = saved);
      }
    } on UserError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Conversion failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyLabel = '';
        });
      }
    }
  }

  Future<void> _saveToDownloads() async {
    final f = _savedPdf;
    if (f == null) return;
    try {
      final loc = await PlatformFiles.saveToDevice(f);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text('Saved to $loc')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Save to Downloads failed: $e');
    }
  }

  String _qualityHint(int q) {
    if (q < 65) return '$q% · Compact';
    if (q <= 85) return '$q% · Balanced';
    return '$q% · High';
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final pinned = widget.appState.pinnedIds.contains('imagesToPdf');

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 40),
          children: [
            BackHeader('Tools', onBack: () => Navigator.of(context).pop()),
            GlowSurface(
              colors: c.hero,
              radius: AppRadii.card,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const ToolArtTile(
                          'imagesToPdf',
                          size: 56,
                          bg: BrandColors.cool,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Images to PDF',
                                style: AppType.title(Colors.white).copyWith(fontSize: 21),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_items.length} ${_items.length == 1 ? "photo" : "photos"} · $_pageSize · $_quality% quality',
                                style: AppType.num(BrandColors.cool),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: MdiIcon(
                            pinned ? Mdi.pin : Mdi.pinOutline,
                            size: 22,
                            color: pinned
                                ? Colors.white
                                : Colors.white.withValues(alpha: 0.72),
                          ),
                          onPressed: () => widget.appState.togglePin('imagesToPdf'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Combine, rotate, reorder & compress JPG, PNG, WebP photos into one PDF offline.',
                      style: AppType.body(BrandColors.cool.withValues(alpha: 0.92)),
                    ),
                  ],
                ),
              ),
            ),

            const GroupLabel('1. Photos & Order'),
            if (_items.isEmpty)
              Row(
                children: [
                  Expanded(
                    child: _SourceCard(
                      title: 'Pick Photos',
                      subtitle: 'JPG, PNG, WebP',
                      icon: Mdi.imageMultipleOutline,
                      badgeBg: BrandColors.cool,
                      badgeFg: BrandColors.crimson,
                      onTap: _pickGallery,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SourceCard(
                      title: 'Take Photo',
                      subtitle: 'Camera capture',
                      icon: Mdi.cameraOutline,
                      badgeBg: c.accentSoft,
                      badgeFg: c.accent,
                      onTap: _pickCamera,
                    ),
                  ),
                ],
              )
            else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChipPill('+ Gallery', false, onTap: _pickGallery),
                  FilterChipPill('Camera', false, onTap: _pickCamera),
                  if (_items.length > 1)
                    FilterChipPill('Sort A→Z', false, onTap: _sortByName),
                  FilterChipPill('Clear All', false, onTap: _clearAll),
                ],
              ),
              const SizedBox(height: 10),
              GroupCard(
                children: [
                  ReorderableListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    itemCount: _items.length,
                    onReorder: (oldIndex, newIndex) {
                      setState(() {
                        var target = newIndex;
                        if (target > oldIndex) target -= 1;
                        final moved = _items.removeAt(oldIndex);
                        _items.insert(target, moved);
                        _savedPdf = null;
                      });
                    },
                    itemBuilder: (_, i) {
                      final it = _items[i];
                      final turns = it.quarterTurns % 4;
                      final rotText = turns == 0 ? '' : ' · ${turns * 90}° rotated';
                      final subText = '${formatSize(it.size)}$rotText';
                      return Column(
                        key: ObjectKey(it),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (i > 0) Container(height: 0.6, color: c.line),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            child: Row(
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(AppRadii.tile),
                                      child: Container(
                                        width: 50,
                                        height: 58,
                                        color: c.sunken,
                                        child: RotatedBox(
                                          quarterTurns: turns,
                                          child: Image.file(
                                            File(it.path),
                                            fit: BoxFit.cover,
                                            cacheWidth: 160,
                                            errorBuilder: (_, __, ___) => Center(
                                              child: MdiIcon(
                                                Mdi.fileImageOutline,
                                                size: 24,
                                                color: c.accent,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      left: -4,
                                      top: -4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: c.accent,
                                          borderRadius: BorderRadius.circular(99),
                                        ),
                                        child: Text(
                                          '${i + 1}',
                                          style: AppType.num(Colors.white).copyWith(fontSize: 10.5),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        it.name,
                                        style: AppType.item(c.ink),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(subText, style: AppType.small(c.sub)),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Rotate 90°',
                                  icon: MdiIcon(Mdi.rotateRight, size: 20, color: c.accent),
                                  onPressed: () {
                                    setState(() {
                                      it.quarterTurns = (it.quarterTurns + 1) % 4;
                                      _savedPdf = null;
                                    });
                                  },
                                ),
                                if (_items.length > 1)
                                  ReorderableDragStartListener(
                                    index: i,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 8,
                                      ),
                                      child: MdiIcon(Mdi.drag, size: 20, color: c.sub),
                                    ),
                                  ),
                                IconButton(
                                  tooltip: 'Remove',
                                  icon: MdiIcon(Mdi.close, size: 19, color: c.sub),
                                  onPressed: () {
                                    setState(() {
                                      _items.removeAt(i);
                                      _savedPdf = null;
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ],

            const GroupLabel('2. Page Setup & Compression'),
            GroupCard(
              children: [
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Page Size', style: AppType.label(c.ink)),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final entry in [
                              ('A4', 'A4'),
                              ('fit', 'Fit image'),
                              ('Letter', 'Letter'),
                              ('A5', 'A5'),
                              ('Legal', 'Legal'),
                            ]) ...[
                              FilterChipPill(
                                entry.$2,
                                _pageSize == entry.$1,
                                onTap: () => setState(() {
                                  _pageSize = entry.$1;
                                  _savedPdf = null;
                                }),
                              ),
                              const SizedBox(width: 8),
                            ],
                          ],
                        ),
                      ),
                      SmoothReveal(
                        visible: _pageSize != 'fit',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 14),
                            Text('Orientation', style: AppType.label(c.ink)),
                            const SizedBox(height: 8),
                            SegmentedPill<ImagePdfOrientation>(
                              items: const [
                                (ImagePdfOrientation.auto, 'Auto'),
                                (ImagePdfOrientation.portrait, 'Portrait'),
                                (ImagePdfOrientation.landscape, 'Landscape'),
                              ],
                              value: _orientation,
                              onChanged: (v) => setState(() {
                                _orientation = v;
                                _savedPdf = null;
                              }),
                            ),
                            const SizedBox(height: 14),
                            Text('White Margin', style: AppType.label(c.ink)),
                            const SizedBox(height: 8),
                            SegmentedPill<ImagePdfMargin>(
                              items: const [
                                (ImagePdfMargin.none, 'None (0mm)'),
                                (ImagePdfMargin.normal, 'Normal (10mm)'),
                                (ImagePdfMargin.wide, 'Wide (20mm)'),
                              ],
                              value: _margin,
                              onChanged: (v) => setState(() {
                                _margin = v;
                                _savedPdf = null;
                              }),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Text('JPEG Quality', style: AppType.label(c.ink)),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.accentSoft,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              _qualityHint(_quality),
                              style: AppType.num(c.accentInk),
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _quality.toDouble(),
                        min: 30,
                        max: 100,
                        divisions: 14,
                        activeColor: c.accent,
                        inactiveColor: c.lineStrong,
                        onChanged: (v) => setState(() {
                          _quality = v.round();
                          _savedPdf = null;
                        }),
                      ),
                      const SizedBox(height: 6),
                      Text('Output PDF File Name', style: AppType.label(c.ink)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _nameCtrl,
                        style: AppType.body(c.ink),
                        decoration: InputDecoration(
                          hintText: 'Images_PDF',
                          hintStyle: AppType.small(c.faint),
                          suffixText: '.pdf',
                          suffixStyle: AppType.bold(c.accent),
                          filled: true,
                          fillColor: c.sunken,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadii.control),
                            borderSide: BorderSide(color: c.lineStrong),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadii.control),
                            borderSide: BorderSide(color: c.lineStrong),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadii.control),
                            borderSide: BorderSide(color: c.accent, width: 1.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            SmoothReveal(
              visible: _busy,
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: GroupCard(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_busyLabel, style: AppType.med(c.ink)),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            color: c.accent,
                            backgroundColor: c.accentSoft,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            SmoothReveal(
              visible: _error != null,
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c.accentSoft,
                    borderRadius: BorderRadius.circular(AppRadii.group),
                    border: Border.all(color: c.accent.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      MdiIcon(Mdi.alertCircleOutline, size: 18, color: c.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(_error ?? '', style: AppType.med(c.accentInk)),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppBtn(
                    'Preview',
                    icon: Mdi.eyeOutline,
                    kind: BtnKind.secondary,
                    enabled: _items.isNotEmpty && !_busy,
                    onTap: () => _runBuild(previewOnly: true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: AppBtn(
                    'Create PDF',
                    icon: Mdi.filePdfBox,
                    kind: BtnKind.accent,
                    busy: _busy,
                    enabled: _items.isNotEmpty,
                    onTap: () => _runBuild(previewOnly: false),
                  ),
                ),
              ],
            ),

            SmoothReveal(
              visible: _savedPdf != null,
              child: _savedPdf == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const GroupLabel('Saved PDF'),
                          GroupCard(
                            children: [
                              ListRow(
                                title: _savedPdf!.name,
                                subtitle: formatSize(_savedPdf!.size),
                                leading: const DocGlyph(DocKind.pdf),
                                chevron: true,
                                onTap: () => widget.onOpenViewer(
                                  _savedPdf!.path,
                                  _savedPdf!.name,
                                ),
                              ),
                              Container(height: 0.6, color: c.line),
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    FilterChipPill(
                                      'Open PDF',
                                      true,
                                      onTap: () => widget.onOpenViewer(
                                        _savedPdf!.path,
                                        _savedPdf!.name,
                                      ),
                                    ),
                                    FilterChipPill(
                                      'Save to Downloads',
                                      false,
                                      onTap: _saveToDownloads,
                                    ),
                                    FilterChipPill(
                                      'Share',
                                      false,
                                      onTap: () => PlatformFiles.shareFile(
                                        _savedPdf!.path,
                                        title: _savedPdf!.name,
                                      ),
                                    ),
                                    FilterChipPill(
                                      'Files Tab',
                                      false,
                                      onTap: () {
                                        Navigator.of(context).pop();
                                        widget.onOpenFiles();
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final int icon;
  final Color badgeBg;
  final Color badgeFg;
  final VoidCallback onTap;

  const _SourceCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.badgeBg,
    required this.badgeFg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return TapBounce(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.group),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadii.group),
          border: Border.all(color: c.lineStrong, width: 0.7),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(11),
              ),
              child: MdiIcon(icon, size: 22, color: badgeFg),
            ),
            const SizedBox(height: 10),
            Text(title, style: AppType.bold(c.ink)),
            const SizedBox(height: 2),
            Text(subtitle, style: AppType.small(c.sub)),
          ],
        ),
      ),
    );
  }
}
