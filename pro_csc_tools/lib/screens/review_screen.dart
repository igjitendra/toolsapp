import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/theme.dart';
import '../engine/native_bridge.dart';
import 'scan_editors.dart';

class ReviewScreen extends StatefulWidget {
  final ScanDoc doc;
  final void Function(ScanDoc Function(ScanDoc)) onUpdateDoc;
  final VoidCallback onClose;
  final Future<void> Function() onSave;
  final bool saving;
  final VoidCallback onAddMore;
  final void Function(ScanPage page) onRetake;

  const ReviewScreen({
    super.key,
    required this.doc,
    required this.onUpdateDoc,
    required this.onClose,
    required this.onSave,
    required this.saving,
    required this.onAddMore,
    required this.onRetake,
  });

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final _pager = PageController();
  int _index = 0;
  String _sheet = '';
  double? _brightnessDraft;
  double? _contrastDraft;
  bool _applyAll = false;
  final Map<String, Uint8List> _filterThumbs = {};
  final Set<String> _thumbPending = {};

  void _ensureFilterThumbs(ScanShot shot) {
    final baseKey = '${shot.src}|${shot.rotation}|${shot.corners}';
    for (final f in scanFilters) {
      final k = '$baseKey|${f.$1}';
      if (_filterThumbs.containsKey(k) || !_thumbPending.add(k)) continue;
      _buildFilterThumb(k, shot, f.$1);
    }
  }

  Future<void> _buildFilterThumb(String key, ScanShot shot, String filter) async {
    try {
      Uint8List? bytes;
      if (NativeAndroid.available) {
        final d = Directory(p.join(Directory.systemTemp.path, 'procsc_thumbs'))
          ..createSync(recursive: true);
        final outF = File(p.join(d.path, 't-${uid()}.jpg'));
        try {
          final res = await NativeAndroid.processScanImage(
            srcPath: shot.src,
            destPath: outF.path,
            corners: shot.corners,
            rotation: shot.rotation,
            filter: filter,
            maxSize: 180,
          );
          if (res != null && outF.existsSync()) {
            bytes = await outF.readAsBytes();
          }
        } finally {
          if (outF.existsSync()) outF.deleteSync();
        }
      }
      if (bytes == null) {
        final raw = await File(shot.src).readAsBytes();
        bytes = processScanImageBytes(
          raw,
          corners: shot.corners,
          rotation: shot.rotation,
          filter: filter,
          maxSize: 180,
        ).jpegBytes;
      }
      if (mounted) setState(() => _filterThumbs[key] = bytes!);
    } catch (_) {
    } finally {
      _thumbPending.remove(key);
    }
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = widget.doc.pages;
    if (pages.isEmpty) return const SizedBox.shrink();
    final idx = _index.clamp(0, pages.length - 1);
    final current = pages[idx];
    final shot = current.shots.first;

    void editShots(ScanShot Function(ScanShot) fn, {bool allPages = false}) {
      widget.onUpdateDoc((d) {
        return d.copyWith(
          pages: [
            for (final p in d.pages)
              if (!allPages && p.id != current.id)
                p
              else
                p.copyWith(
                  shots: [
                    for (final s in p.shots)
                      fn(s).copyWith(rev: s.rev + 1),
                  ],
                ),
          ],
        );
      });
    }

    Future<void> openCrop() async {
      final res = await Navigator.of(context).push<List<List<double>?>>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => ScanCropEditor(page: current),
        ),
      );
      if (res == null) return;
      widget.onUpdateDoc((d) => d.copyWith(
            pages: [
              for (final p in d.pages)
                if (p.id != current.id)
                  p
                else
                  p.copyWith(
                    shots: [
                      for (var i = 0; i < p.shots.length; i++)
                        p.shots[i].copyWith(
                          corners: i < res.length ? res[i] : p.shots[i].corners,
                          clearCorners: i < res.length && res[i] == null,
                          rev: p.shots[i].rev + 1,
                        ),
                    ],
                  ),
            ],
          ));
    }

    Future<void> openDraw({required bool cleanup}) async {
      final res = await Navigator.of(context).push<List<ScanStroke>>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => ScanDrawEditor(shot: shot, cleanup: cleanup),
        ),
      );
      if (res == null) return;
      editShots((s) => s.copyWith(strokes: res));
    }

    Future<void> openReorder() async {
      final res = await Navigator.of(context).push<List<ScanPage>>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => ScanReorderSheet(pages: pages),
        ),
      );
      if (res == null) return;
      widget.onUpdateDoc((d) => d.copyWith(pages: res));
      if (_index >= res.length) setState(() => _index = res.length - 1);
    }

    return Scaffold(
      backgroundColor: ScanUiColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  IconButton(
                    icon: const MdiIcon(Mdi.arrowLeft, color: Colors.white),
                    onPressed: widget.onClose,
                  ),
                  Expanded(
                    child: TapBounce(
                      onTap: () async {
                        final name = await showPromptDialog(
                          context,
                          title: 'Rename scan',
                          initial: widget.doc.name,
                        );
                        if (name != null && name.trim().isNotEmpty) {
                          widget.onUpdateDoc((d) => d.copyWith(name: name.trim()));
                        }
                      },
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              widget.doc.name,
                              style: AppType.bold(Colors.white).copyWith(fontSize: 16),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const MdiIcon(Mdi.pencilOutline, size: 15, color: ScanUiColors.dim),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: TapBounce(
                      onTap: (widget.doc.isRendered && !widget.saving) ? widget.onSave : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                        decoration: BoxDecoration(
                          color: ScanUiColors.accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          children: [
                            if (widget.saving || !widget.doc.isRendered)
                              const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: ScanUiColors.onAccent,
                                ),
                              )
                            else
                              const MdiIcon(
                                Mdi.filePdfBox,
                                size: 17,
                                color: ScanUiColors.onAccent,
                              ),
                            const SizedBox(width: 6),
                            Text(
                              widget.doc.pdf != null ? 'Update PDF' : 'Save PDF',
                              style: AppType.bold(ScanUiColors.onAccent),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pager,
                itemCount: pages.length,
                onPageChanged: (i) {
                  setState(() => _index = i);
                  if (_sheet == 'filters' && i < pages.length) {
                    _ensureFilterThumbs(pages[i].shots.first);
                  }
                },
                itemBuilder: (_, i) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: ScanPagePreview(page: pages[i]),
                    ),
                  );
                },
              ),
            ),
            SizedBox(
              height: 82,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                itemCount: pages.length + 1,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  if (i == pages.length) {
                    return TapBounce(
                      onTap: widget.onAddMore,
                      child: Container(
                        width: 54,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: ScanUiColors.accent, width: 1.5),
                        ),
                        child: const Center(
                          child: MdiIcon(Mdi.plus, color: ScanUiColors.accent),
                        ),
                      ),
                    );
                  }
                  final p = pages[i];
                  final f = File(p.shots.first.out ?? p.shots.first.src);
                  final active = i == idx;
                  return TapBounce(
                    onTap: () => _pager.animateToPage(
                      i,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                    ),
                    child: Container(
                      width: 54,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: active ? ScanUiColors.accent : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: f.existsSync()
                          ? Image.file(f, fit: BoxFit.cover)
                          : Container(color: ScanUiColors.panel),
                    ),
                  );
                },
              ),
            ),
            if (_sheet == 'filters')
              Container(
                color: ScanUiColors.panel,
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (pages.length > 1)
                      _ApplyAllBar(
                        applyAll: _applyAll,
                        onToggle: () => setState(() => _applyAll = !_applyAll),
                        onApplyNow: () => editShots(
                          (s) => s.copyWith(filter: shot.filter),
                          allPages: true,
                        ),
                      ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final f in scanFilters) ...[
                            _FilterThumbCard(
                              label: f.$2,
                              selected: shot.filter == f.$1,
                              bytes: _filterThumbs[
                                  '${shot.src}|${shot.rotation}|${shot.corners}|${f.$1}'],
                              onTap: () => editShots(
                                (s) => s.copyWith(filter: f.$1),
                                allPages: _applyAll,
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (_sheet == 'adjust')
              Container(
                color: ScanUiColors.panel,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                child: Column(
                  children: [
                    if (pages.length > 1)
                      _ApplyAllBar(
                        applyAll: _applyAll,
                        onToggle: () => setState(() => _applyAll = !_applyAll),
                        onApplyNow: () => editShots(
                          (s) => s.copyWith(
                            brightness: shot.brightness,
                            contrast: shot.contrast,
                          ),
                          allPages: true,
                        ),
                      ),
                    Row(
                      children: [
                        SizedBox(
                          width: 78,
                          child: Text('Brightness', style: AppType.small(Colors.white)),
                        ),
                        Expanded(
                          child: Slider(
                            value: _brightnessDraft ?? shot.brightness,
                            min: -1,
                            max: 1,
                            activeColor: ScanUiColors.accent,
                            onChanged: (v) => setState(() => _brightnessDraft = v),
                            onChangeEnd: (v) {
                              setState(() => _brightnessDraft = null);
                              editShots(
                                (s) => s.copyWith(brightness: v),
                                allPages: _applyAll,
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        SizedBox(
                          width: 78,
                          child: Text('Contrast', style: AppType.small(Colors.white)),
                        ),
                        Expanded(
                          child: Slider(
                            value: _contrastDraft ?? shot.contrast,
                            min: -1,
                            max: 1,
                            activeColor: ScanUiColors.accent,
                            onChanged: (v) => setState(() => _contrastDraft = v),
                            onChangeEnd: (v) {
                              setState(() => _contrastDraft = null);
                              editShots(
                                (s) => s.copyWith(contrast: v),
                                allPages: _applyAll,
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            if (_sheet == 'resize')
              Container(
                color: ScanUiColors.panel,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (pages.length > 1)
                      _ApplyAllBar(
                        applyAll: _applyAll,
                        onToggle: () => setState(() => _applyAll = !_applyAll),
                        onApplyNow: () => widget.onUpdateDoc((d) => d.copyWith(
                              pages: [
                                for (final p in d.pages) p.copyWith(size: current.size),
                              ],
                            )),
                      ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final sz in scanPageSizes) ...[
                            FilterChipPill(
                              sz.$2,
                              current.size == sz.$1,
                              onTap: () => widget.onUpdateDoc((d) => d.copyWith(
                                    pages: [
                                      for (final p in d.pages)
                                        (_applyAll || p.id == current.id)
                                            ? p.copyWith(size: sz.$1)
                                            : p,
                                    ],
                                  )),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            Container(
              color: ScanUiColors.panel,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _toolBtn(Mdi.plusBoxMultipleOutline, 'Add', widget.onAddMore),
                    _toolBtn(Mdi.crop, 'Crop', openCrop),
                    _toolBtn(Mdi.cameraRetakeOutline, 'Retake', () => widget.onRetake(current)),
                    _toolBtn(
                      Mdi.rotateRight,
                      'Rotate',
                      () => editShots((s) => s.copyWith(rotation: (s.rotation + 90) % 360)),
                    ),
                    _toolBtn(Mdi.imageFilterBlackWhite, 'Filters', () {
                      final next = _sheet == 'filters' ? '' : 'filters';
                      setState(() => _sheet = next);
                      if (next == 'filters') _ensureFilterThumbs(shot);
                    }),
                    _toolBtn(
                      Mdi.tuneVariant,
                      'Adjust',
                      () => setState(() => _sheet = _sheet == 'adjust' ? '' : 'adjust'),
                    ),
                    _toolBtn(Mdi.eraser, 'Cleanup', () => openDraw(cleanup: true)),
                    _toolBtn(Mdi.draw, 'Markup', () => openDraw(cleanup: false)),
                    if (pages.length > 1)
                      _toolBtn(Mdi.viewGridOutline, 'Reorder', openReorder),
                    _toolBtn(
                      Mdi.resize,
                      'Resize',
                      () => setState(() => _sheet = _sheet == 'resize' ? '' : 'resize'),
                    ),
                    _toolBtn(
                      Mdi.restore,
                      'Reset',
                      () => editShots((s) => s.withDefaults(current.kind, s.detected)),
                    ),
                    _toolBtn(Mdi.trashCanOutline, 'Delete', () {
                      final remaining = pages.where((p) => p.id != current.id).toList();
                      widget.onUpdateDoc((d) => d.copyWith(pages: remaining));
                      if (remaining.isEmpty) widget.onAddMore();
                    }),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolBtn(int glyph, String label, VoidCallback onTap) {
    return TapBounce(
      scaleTo: 0.9,
      onTap: onTap,
      child: SizedBox(
        width: 70,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MdiIcon(glyph, size: 22, color: Colors.white),
            const SizedBox(height: 3),
            Text(label, style: AppType.small(Colors.white).copyWith(fontSize: 11.5)),
          ],
        ),
      ),
    );
  }
}

class _ApplyAllBar extends StatelessWidget {
  final bool applyAll;
  final VoidCallback onToggle;
  final VoidCallback onApplyNow;

  const _ApplyAllBar({
    required this.applyAll,
    required this.onToggle,
    required this.onApplyNow,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          TapBounce(
            onTap: onToggle,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: applyAll ? ScanUiColors.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: applyAll ? ScanUiColors.accent : ScanUiColors.dim,
                      width: 1.5,
                    ),
                  ),
                  child: applyAll
                      ? const MdiIcon(Mdi.check, size: 14, color: Colors.white)
                      : null,
                ),
                const SizedBox(width: 6),
                Text(
                  'Apply edits to all pages',
                  style: AppType.small(applyAll ? Colors.white : ScanUiColors.dim),
                ),
              ],
            ),
          ),
          const Spacer(),
          TextButton(
            onPressed: onApplyNow,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text('Apply to all now', style: AppType.label(ScanUiColors.accent)),
          ),
        ],
      ),
    );
  }
}

class _FilterThumbCard extends StatelessWidget {
  final String label;
  final bool selected;
  final Uint8List? bytes;
  final VoidCallback onTap;

  const _FilterThumbCard({
    required this.label,
    required this.selected,
    required this.bytes,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TapBounce(
      onTap: onTap,
      child: SizedBox(
        width: 72,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 74,
              decoration: BoxDecoration(
                color: ScanUiColors.raised,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selected ? ScanUiColors.accent : ScanUiColors.line,
                  width: selected ? 2.5 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: bytes != null
                  ? Image.memory(bytes!, fit: BoxFit.cover, gaplessPlayback: true)
                  : const Center(
                      child: SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          color: ScanUiColors.dim,
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.small(selected ? ScanUiColors.accent : Colors.white)
                  .copyWith(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
