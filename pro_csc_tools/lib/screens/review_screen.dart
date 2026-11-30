import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/theme.dart';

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
  String _sheet = ''; // '' | 'filters' | 'adjust' | 'resize'
  double? _brightnessDraft;
  double? _contrastDraft;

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

    void editShots(ScanShot Function(ScanShot) fn) {
      widget.onUpdateDoc((d) {
        return d.copyWith(
          pages: [
            for (final p in d.pages)
              if (p.id != current.id)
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
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) {
                  final p = pages[i];
                  final s = p.shots.first;
                  final file = File(s.out ?? s.src);
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.4),
                              blurRadius: 18,
                            ),
                          ],
                        ),
                        child: file.existsSync()
                            ? Image.file(file, fit: BoxFit.contain)
                            : const SizedBox(width: 240, height: 320),
                      ),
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
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in scanFilters) ...[
                        FilterChipPill(
                          f.$2,
                          shot.filter == f.$1,
                          onTap: () => editShots((s) => s.copyWith(filter: f.$1)),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ),
            if (_sheet == 'adjust')
              Container(
                color: ScanUiColors.panel,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Text('Brightness', style: AppType.small(Colors.white)),
                        Expanded(
                          child: Slider(
                            value: _brightnessDraft ?? shot.brightness,
                            min: -1,
                            max: 1,
                            activeColor: ScanUiColors.accent,
                            onChanged: (v) => setState(() => _brightnessDraft = v),
                            onChangeEnd: (v) {
                              setState(() => _brightnessDraft = null);
                              editShots((s) => s.copyWith(brightness: v));
                            },
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Text('Contrast', style: AppType.small(Colors.white)),
                        Expanded(
                          child: Slider(
                            value: _contrastDraft ?? shot.contrast,
                            min: -1,
                            max: 1,
                            activeColor: ScanUiColors.accent,
                            onChanged: (v) => setState(() => _contrastDraft = v),
                            onChangeEnd: (v) {
                              setState(() => _contrastDraft = null);
                              editShots((s) => s.copyWith(contrast: v));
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
                child: SingleChildScrollView(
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
                                    p.id == current.id ? p.copyWith(size: sz.$1) : p,
                                ],
                              )),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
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
                    _toolBtn(Mdi.cameraRetakeOutline, 'Retake', () => widget.onRetake(current)),
                    _toolBtn(Mdi.rotateRight, 'Rotate', () => editShots((s) => s.copyWith(rotation: (s.rotation + 90) % 360))),
                    _toolBtn(Mdi.imageFilterBlackWhite, 'Filters', () => setState(() => _sheet = _sheet == 'filters' ? '' : 'filters')),
                    _toolBtn(Mdi.tuneVariant, 'Adjust', () => setState(() => _sheet = _sheet == 'adjust' ? '' : 'adjust')),
                    _toolBtn(Mdi.resize, 'Resize', () => setState(() => _sheet = _sheet == 'resize' ? '' : 'resize')),
                    _toolBtn(Mdi.restore, 'Reset', () => editShots((s) => s.withDefaults(current.kind, s.detected))),
                    _toolBtn(Mdi.deleteOutline, 'Delete', () {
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
