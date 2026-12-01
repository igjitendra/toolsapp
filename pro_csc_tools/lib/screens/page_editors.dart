import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/native_bridge.dart';
import '../engine/platform_services.dart';
import 'tool_screen.dart';

class ToolEditorHost extends StatelessWidget {
  final String toolId;
  final AppState appState;
  final PickedFile? file;
  final OptsMap opts;
  final ValueChanged<OptsMap Function(OptsMap)> onChange;
  final ValueChanged<String> onError;

  const ToolEditorHost({
    super.key,
    required this.toolId,
    required this.appState,
    required this.file,
    required this.opts,
    required this.onChange,
    required this.onError,
  });

  @override
  Widget build(BuildContext context) {
    return switch (toolId) {
      'organize' => _OrganizeEditor(appState: appState, file: file, opts: opts, onChange: onChange, onError: onError),
      'watermark' => _WatermarkEditor(appState: appState, file: file, opts: opts, onChange: onChange),
      'workflow' => _WorkflowEditor(opts: opts, onChange: onChange),
      'metadata' => _DetailsEditor(appState: appState, file: file, opts: opts, onChange: onChange, onError: onError),
      'redact' => _RedactEditor(appState: appState, file: file, opts: opts, onChange: onChange, onError: onError),
      'crop' => _CropResizeEditor(appState: appState, file: file, opts: opts, onChange: onChange, onError: onError),
      'fillSign' => _FillSignEditor(appState: appState, file: file, opts: opts, onChange: onChange, onError: onError),
      _ => const SizedBox.shrink(),
    };
  }
}

// ── Details Editor ───────────────────────────────────────────────────────────

class _DetailsEditor extends StatefulWidget {
  final AppState appState;
  final PickedFile? file;
  final OptsMap opts;
  final ValueChanged<OptsMap Function(OptsMap)> onChange;
  final ValueChanged<String> onError;

  const _DetailsEditor({
    required this.appState,
    required this.file,
    required this.opts,
    required this.onChange,
    required this.onError,
  });

  @override
  State<_DetailsEditor> createState() => _DetailsEditorState();
}

class _DetailsEditorState extends State<_DetailsEditor> {
  static const _fields = [
    TextOpt('title', 'Title', '', placeholder: 'Untitled'),
    TextOpt('author', 'Author', '', placeholder: 'Your name'),
    TextOpt('subject', 'Subject', '', placeholder: "What it's about"),
    TextOpt('keywords', 'Keywords', '', placeholder: 'invoice, 2026, tax'),
  ];

  bool _loading = false;
  int _loadGen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_DetailsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file?.path != widget.file?.path) {
      if (widget.file == null) {
        _loadGen++;
        setState(() => _loading = false);
        widget.onChange((cur) => {
              ...cur,
              'for': '',
              'title': '',
              'author': '',
              'subject': '',
              'keywords': '',
            });
      } else {
        _load();
      }
    }
  }

  Future<void> _load() async {
    final f = widget.file;
    if (f == null || widget.opts.str('for') == f.path) return;
    final gen = ++_loadGen;
    setState(() => _loading = true);
    try {
      final info = await widget.appState.backend.readMetadata(
        await File(f.path).readAsBytes(),
      );
      if (!mounted || gen != _loadGen) return;
      widget.onChange((cur) => {...cur, ...info, 'for': f.path});
    } catch (e) {
      if (mounted && gen == _loadGen) widget.onError(e.toString());
    } finally {
      if (mounted && gen == _loadGen) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    if (widget.file == null) {
      return Text(
        'Choose a PDF to view and edit its details.',
        style: AppType.small(c.sub),
      );
    }
    if (_loading && widget.opts.str('for') != widget.file?.path) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator(color: c.accent)),
      );
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: Column(
        key: ValueKey(widget.opts.str('for')),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OptionsList(
            defs: _fields,
            opts: widget.opts,
            onChange: (next) => widget.onChange((_) => next),
          ),
          Text('Leave a field empty to clear it.', style: AppType.small(c.sub)),
        ],
      ),
    );
  }
}

// ── Watermark Editor ─────────────────────────────────────────────────────────

class _WatermarkEditor extends StatefulWidget {
  final AppState appState;
  final PickedFile? file;
  final OptsMap opts;
  final ValueChanged<OptsMap Function(OptsMap)> onChange;

  const _WatermarkEditor({
    required this.appState,
    required this.file,
    required this.opts,
    required this.onChange,
  });

  @override
  State<_WatermarkEditor> createState() => _WatermarkEditorState();
}

class _WatermarkEditorState extends State<_WatermarkEditor> {
  Uint8List? _thumb;
  (double, double)? _size;
  int _rot = 0;
  int _loadGen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_WatermarkEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file?.path != widget.file?.path) {
      if (widget.file == null) {
        _loadGen++;
        setState(() {
          _thumb = null;
          _size = null;
          _rot = 0;
        });
      } else {
        _load();
      }
    }
  }

  Future<void> _load() async {
    final f = widget.file;
    if (f == null) return;
    final gen = ++_loadGen;
    setState(() {
      _thumb = null;
      _size = null;
      _rot = 0;
    });
    try {
      final bytes = await File(f.path).readAsBytes();
      final sizes = await widget.appState.backend.pageSizes(bytes);
      final rots = await widget.appState.backend.pageRotations(bytes);
      final jpg = await widget.appState.backend.renderPageJpeg(bytes, 0, maxWidth: 480);
      if (!mounted || gen != _loadGen) return;
      setState(() {
        _thumb = jpg;
        _size = sizes.firstOrNull;
        _rot = rots.firstOrNull ?? 0;
      });
    } catch (_) {
      if (mounted && gen == _loadGen) {
        setState(() => _thumb = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final text = winAnsi(widget.opts.str('text')).trim();
    final opacity = widget.opts.numVal('opacity', 0.2).clamp(0.05, 1.0).toDouble();
    final scale = widget.opts.numVal('scale', 1.0);
    final dispW = _size?.$1 ?? 595.0;
    final dispH = _size?.$2 ?? 842.0;
    final aspect = (dispH > 0 ? dispW / dispH : 0.71).clamp(0.25, 4.0).toDouble();
    final storedW = (_rot % 180 != 0) ? dispH : dispW;
    final storedH = (_rot % 180 != 0) ? dispW : dispH;

    return Column(
      children: [
        Container(
          height: 260,
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: c.sunken,
            borderRadius: BorderRadius.circular(AppRadii.group),
          ),
          child: Center(
            child: widget.file == null
                ? Text(
                    'Choose a PDF to preview the watermark on page 1.',
                    style: AppType.small(c.sub),
                    textAlign: TextAlign.center,
                  )
                : _thumb == null
                    ? CircularProgressIndicator(color: c.accent)
                    : AspectRatio(
                        aspectRatio: aspect,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LayoutBuilder(
                            builder: (_, box) {
                              final storedDiag = math.sqrt(storedW * storedW + storedH * storedH);
                              final boxDiag = math.sqrt(
                                box.maxWidth * box.maxWidth + box.maxHeight * box.maxHeight,
                              );
                              final pxPerPt = storedDiag > 0 ? boxDiag / storedDiag : 1.0;
                              final layout = text.isNotEmpty
                                  ? watermarkLayout(text, storedW, storedH, scale)
                                  : null;
                              final targetFontPx = layout != null ? layout.fontSize * pxPerPt : 16.0;
                              final rotRad = (_rot * math.pi / 180.0) - (layout?.angleRad ?? 0.65);

                              return Stack(
                                alignment: Alignment.center,
                                children: [
                                  Positioned.fill(child: Image.memory(_thumb!, fit: BoxFit.fill)),
                                  if (text.isNotEmpty)
                                    OverflowBox(
                                      maxWidth: double.infinity,
                                      maxHeight: double.infinity,
                                      child: AnimatedOpacity(
                                        opacity: opacity,
                                        duration: const Duration(milliseconds: 200),
                                        curve: Curves.easeOut,
                                        child: Transform.rotate(
                                          angle: rotRad,
                                          child: TweenAnimationBuilder<double>(
                                            tween: Tween<double>(end: targetFontPx),
                                            duration: const Duration(milliseconds: 220),
                                            curve: Curves.easeOutCubic,
                                            builder: (_, fs, __) => Text(
                                              text,
                                              maxLines: 1,
                                              softWrap: false,
                                              style: TextStyle(
                                                fontSize: fs,
                                                fontWeight: FontWeight.bold,
                                                color: const Color(0xFFD1452B),
                                              ),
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
        ),
        const SizedBox(height: 6),
        Text('Preview · page 1', style: AppType.small(c.sub)),
        const SizedBox(height: 12),
        OptionsList(
          defs: toolById('watermark')!.opts,
          opts: widget.opts,
          onChange: (next) => widget.onChange((_) => next),
        ),
      ],
    );
  }
}

// ── Workflow Editor ──────────────────────────────────────────────────────────

class _WorkflowEditor extends StatelessWidget {
  final OptsMap opts;
  final ValueChanged<OptsMap Function(OptsMap)> onChange;

  const _WorkflowEditor({required this.opts, required this.onChange});

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final steps = ((opts['steps'] as List?) ?? const [])
        .map((e) => WorkflowStep.fromJson((e as Map).cast<String, Object?>()))
        .toList();

    void setSteps(List<WorkflowStep> next) {
      onChange((cur) => {...cur, 'steps': next.map((s) => s.toJson()).toList()});
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (steps.isNotEmpty)
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: steps.length,
            proxyDecorator: (child, _, __) => Material(
              color: Colors.transparent,
              elevation: 5,
              borderRadius: BorderRadius.circular(AppRadii.group),
              child: child,
            ),
            onReorder: (oldIndex, newIndex) {
              if (newIndex > oldIndex) newIndex--;
              if (oldIndex == newIndex ||
                  oldIndex < 0 ||
                  oldIndex >= steps.length ||
                  newIndex < 0 ||
                  newIndex >= steps.length) {
                return;
              }
              final copy = [...steps];
              final moved = copy.removeAt(oldIndex);
              copy.insert(newIndex, moved);
              setSteps(copy);
            },
            itemBuilder: (_, i) {
              final step = steps[i];
              final t = toolById(step.op);
              return Container(
                key: ValueKey(step.id),
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(AppRadii.group),
                  border: Border.all(color: c.lineStrong),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                          child: Text('${i + 1}', style: AppType.label(Colors.white)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(t?.stepTitle ?? 'Unavailable step', style: AppType.bold(c.ink)),
                        ),
                        IconButton(
                          tooltip: 'Remove step',
                          icon: MdiIcon(Mdi.close, size: 18, color: c.sub),
                          onPressed: () =>
                              setSteps(steps.where((s) => s.id != step.id).toList()),
                        ),
                        ReorderableDragStartListener(
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: MdiIcon(Mdi.drag, size: 20, color: c.faint),
                          ),
                        ),
                      ],
                    ),
                    if (t != null && t.stepOpts.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: OptionsList(
                          key: ValueKey('wf-opts-${step.id}'),
                          defs: t.stepOpts,
                          opts: step.opts,
                          onChange: (o) => setSteps([
                            for (final s in steps) s.id == step.id ? s.copyWith(opts: o) : s,
                          ]),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        Text(
          steps.isNotEmpty
              ? 'Steps run top to bottom. Merge and Mix combine all files; other steps run on each file. Drag handles to reorder. Add another:'
              : 'Pick steps below to chain them in order. Choose several PDFs to merge them first.',
          style: AppType.small(c.sub),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in workflowStepTools())
              TapBounce(
                scaleTo: 0.94,
                onTap: () => setSteps([
                  ...steps,
                  WorkflowStep(
                    id: '${t.id}-${uid()}',
                    op: t.id,
                    opts: defaultOpts(t.stepOpts),
                  ),
                ]),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: c.lineStrong),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MdiIcon(Mdi.plus, size: 14, color: c.ink),
                      const SizedBox(width: 5),
                      Text(t.stepTitle, style: AppType.med(c.ink)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

// ── Organize Pages Editor ────────────────────────────────────────────────────

/// Reads width and height from JPEG SOF markers so rotation fits smoothly.
Size? _jpegSize(Uint8List bytes) {
  if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return null;
  var i = 2;
  while (i + 3 < bytes.length) {
    if (bytes[i] != 0xFF) {
      i++;
      continue;
    }
    while (i < bytes.length && bytes[i] == 0xFF) {
      i++;
    }
    if (i >= bytes.length) break;
    final marker = bytes[i++];
    if (marker == 0xD9 || marker == 0xDA) break;
    if (marker == 0x00 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      continue;
    }
    if (i + 1 >= bytes.length) break;
    final segLen = (bytes[i] << 8) | bytes[i + 1];
    if (segLen < 2 || i + segLen > bytes.length) break;
    if (marker >= 0xC0 && marker <= 0xC3 && i + 7 < bytes.length) {
      final h = (bytes[i + 3] << 8) | bytes[i + 4];
      final w = (bytes[i + 5] << 8) | bytes[i + 6];
      if (w > 0 && h > 0) return Size(w.toDouble(), h.toDouble());
    }
    i += segLen;
  }
  return null;
}

class _OrganizeEditor extends StatefulWidget {
  final AppState appState;
  final PickedFile? file;
  final OptsMap opts;
  final ValueChanged<OptsMap Function(OptsMap)> onChange;
  final ValueChanged<String> onError;

  const _OrganizeEditor({
    required this.appState,
    required this.file,
    required this.opts,
    required this.onChange,
    required this.onError,
  });

  @override
  State<_OrganizeEditor> createState() => _OrganizeEditorState();
}

class _OrganizeEditorState extends State<_OrganizeEditor> {
  final Map<int, Uint8List> _thumbs = {};
  final Map<int, Size> _thumbSizes = {};
  final Map<int, double> _turns = {};
  int _count = 0;
  bool _loading = false;
  int _loadGen = 0;
  int? _dragFrom;
  int? _dragOver;

  @override
  void initState() {
    super.initState();
    _load(resetOrder: false);
  }

  @override
  void didUpdateWidget(_OrganizeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file?.path != widget.file?.path) {
      if (widget.file == null) {
        _loadGen++;
        setState(() {
          _count = 0;
          _thumbs.clear();
          _thumbSizes.clear();
          _turns.clear();
          _loading = false;
          _dragFrom = null;
          _dragOver = null;
        });
      } else {
        _load(resetOrder: true);
      }
    }
  }

  Future<void> _load({required bool resetOrder}) async {
    final f = widget.file;
    if (f == null) return;
    final gen = ++_loadGen;
    setState(() {
      _loading = true;
      _count = 0;
      _thumbs.clear();
      _thumbSizes.clear();
      _turns.clear();
      _dragFrom = null;
      _dragOver = null;
    });
    try {
      final bytes = await File(f.path).readAsBytes();
      final count = await widget.appState.backend.pageCount(bytes);
      if (!mounted || gen != _loadGen) return;
      if (count <= 0) {
        widget.onError('This PDF has no pages.');
        return;
      }
      final existing = ((widget.opts['order'] as List?) ?? const [])
          .map((e) => PageOrder.fromJson((e as Map).cast<String, Object?>()))
          .toList();
      final needsReset = resetOrder ||
          existing.length != count ||
          existing.any((e) => e.index < 0 || e.index >= count);
      if (needsReset) {
        widget.onChange((cur) => {
              ...cur,
              'order': [for (var i = 0; i < count; i++) PageOrder(index: i).toJson()],
            });
      } else {
        for (final o in existing) {
          _turns[o.index] = (((o.rot % 360) + 360) % 360) / 360.0;
        }
      }
      setState(() => _count = count);
      for (var i = 0; i < count; i++) {
        final jpg = await widget.appState.backend.renderPageJpeg(bytes, i, maxWidth: 220);
        if (!mounted || gen != _loadGen) return;
        final sz = _jpegSize(jpg);
        setState(() {
          _thumbs[i] = jpg;
          if (sz != null) _thumbSizes[i] = sz;
        });
      }
    } catch (e) {
      if (mounted && gen == _loadGen) widget.onError(e.toString());
    } finally {
      if (mounted && gen == _loadGen) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    if (widget.file == null) {
      return Text('Your pages appear here once you choose a PDF.', style: AppType.small(c.sub));
    }
    if (_loading && _count == 0) {
      return Center(child: CircularProgressIndicator(color: c.accent));
    }
    final order = ((widget.opts['order'] as List?) ?? const [])
        .map((e) => PageOrder.fromJson((e as Map).cast<String, Object?>()))
        .toList();

    void setOrder(List<PageOrder> next) {
      widget.onChange((cur) => {...cur, 'order': next.map((o) => o.toJson()).toList()});
    }

    void movePage(int from, int to) {
      if (from < 0 || from >= order.length || to < 0 || to >= order.length || from == to) {
        return;
      }
      final next = [...order];
      final item = next.removeAt(from);
      next.insert(to, item);
      setOrder(next);
    }

    void rotatePage(PageOrder target) {
      final nextRot = (target.rot + 90) % 360;
      final curTurns = _turns[target.index] ?? (target.rot / 360.0);
      setState(() => _turns[target.index] = curTurns + 0.25);
      setOrder([
        for (final x in order)
          x.index == target.index ? x.copyWith(rot: nextRot) : x,
      ]);
    }

    void resetAll() {
      setState(() {
        for (final x in order) {
          final cur = _turns[x.index] ?? (x.rot / 360.0);
          final quarterMod = ((cur * 4).round() % 4 + 4) % 4;
          _turns[x.index] = quarterMod == 3 ? cur + 0.25 : cur - quarterMod * 0.25;
        }
      });
      setOrder([for (var i = 0; i < _count; i++) PageOrder(index: i)]);
    }

    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                'Keeping ${order.where((o) => !o.deleted).length} of ${pluralize(_count, 'page')}. Hold a page to drag it.',
                style: AppType.small(c.sub),
              ),
            ),
            const SizedBox(width: 10),
            TapBounce(
              onTap: resetAll,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text('Reset', style: AppType.label(c.accent)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: order.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.72,
          ),
          itemBuilder: (_, idx) {
            final o = order[idx];
            final thumb = _thumbs[o.index];
            final thumbSize = _thumbSizes[o.index];
            final turns = _turns[o.index] ?? ((((o.rot % 360) + 360) % 360) / 360.0);
            final isHovering = _dragOver == idx && _dragFrom != null && _dragFrom != idx;
            final isDragging = _dragFrom == idx;

            Widget buildTile({bool interactive = true, bool ghost = false}) => _OrganizeTile(
                  order: o,
                  position: idx,
                  totalCount: order.length,
                  thumb: thumb,
                  thumbSize: thumbSize,
                  turns: turns,
                  isDragging: ghost,
                  isDropTarget: interactive && isHovering,
                  onMovePrev: interactive && idx > 0 ? () => movePage(idx, idx - 1) : null,
                  onMoveNext:
                      interactive && idx < order.length - 1 ? () => movePage(idx, idx + 1) : null,
                  onRotate: () => rotatePage(o),
                  onToggleDelete: () => setOrder([
                    for (final x in order)
                      x.index == o.index ? x.copyWith(deleted: !x.deleted) : x,
                  ]),
                );

            return LayoutBuilder(
              key: ValueKey(o.index),
              builder: (_, cell) => DragTarget<int>(
                onWillAcceptWithDetails: (details) {
                  final ok = details.data != idx;
                  if (ok && _dragOver != idx) setState(() => _dragOver = idx);
                  return ok;
                },
                onLeave: (_) {
                  if (_dragOver == idx) setState(() => _dragOver = null);
                },
                onAcceptWithDetails: (details) {
                  setState(() {
                    _dragFrom = null;
                    _dragOver = null;
                  });
                  movePage(details.data, idx);
                },
                builder: (_, __, ___) => LongPressDraggable<int>(
                  data: idx,
                  onDragStarted: () => setState(() => _dragFrom = idx),
                  onDragEnd: (_) => setState(() {
                    _dragFrom = null;
                    _dragOver = null;
                  }),
                  onDraggableCanceled: (_, __) => setState(() {
                    _dragFrom = null;
                    _dragOver = null;
                  }),
                  feedback: SizedBox(
                    width: cell.maxWidth,
                    height: cell.maxHeight,
                    child: Material(
                      color: Colors.transparent,
                      elevation: 6,
                      borderRadius: BorderRadius.circular(AppRadii.control),
                      child: Transform.scale(scale: 1.03, child: buildTile(interactive: false)),
                    ),
                  ),
                  childWhenDragging: buildTile(interactive: false, ghost: true),
                  child: AnimatedOpacity(
                    opacity: isDragging ? 0.45 : 1.0,
                    duration: const Duration(milliseconds: 160),
                    child: buildTile(),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _OrganizeTile extends StatelessWidget {
  final PageOrder order;
  final int position;
  final int totalCount;
  final Uint8List? thumb;
  final Size? thumbSize;
  final double turns;
  final bool isDragging;
  final bool isDropTarget;
  final VoidCallback? onMovePrev;
  final VoidCallback? onMoveNext;
  final VoidCallback onRotate;
  final VoidCallback onToggleDelete;

  const _OrganizeTile({
    super.key,
    required this.order,
    required this.position,
    required this.totalCount,
    required this.thumb,
    required this.thumbSize,
    required this.turns,
    required this.isDragging,
    required this.isDropTarget,
    required this.onMovePrev,
    required this.onMoveNext,
    required this.onRotate,
    required this.onToggleDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final rotNorm = ((order.rot % 360) + 360) % 360;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isDragging ? c.sunken : c.surface,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(
          color: isDropTarget ? c.accent : c.lineStrong,
          width: isDropTarget ? 1.8 : 0.8,
        ),
      ),
      child: Column(
        children: [
          Expanded(
            child: AnimatedOpacity(
              opacity: order.deleted ? 0.32 : 1.0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: c.sunken,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (thumb != null)
                        LayoutBuilder(
                          builder: (_, box) {
                            final maxW = (box.maxWidth - 12).clamp(24.0, double.infinity).toDouble();
                            final maxH = (box.maxHeight - 12).clamp(24.0, double.infinity).toDouble();
                            final w = thumbSize?.width ?? 400.0;
                            final h = thumbSize?.height ?? 600.0;
                            final turned = rotNorm % 180 != 0;
                            final sw = turned ? h : w;
                            final sh = turned ? w : h;
                            final fit0 = math.min(maxW / w, maxH / h);
                            final fit = math.min(maxW / sw, maxH / sh);
                            final scale = fit0 > 0 ? (fit / fit0) : 1.0;
                            return Center(
                              child: AnimatedScale(
                                scale: scale,
                                duration: const Duration(milliseconds: 260),
                                curve: Curves.easeOutCubic,
                                child: AnimatedRotation(
                                  turns: turns,
                                  duration: const Duration(milliseconds: 260),
                                  curve: Curves.easeOutCubic,
                                  child: SizedBox(
                                    width: w * fit0,
                                    height: h * fit0,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: c.surface,
                                        border: Border.all(color: c.lineStrong, width: 0.6),
                                      ),
                                      child: Image.memory(thumb!, fit: BoxFit.fill),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        )
                      else
                        Text('${order.index + 1}', style: AppType.title(c.faint)),
                      Positioned(
                        left: 5,
                        bottom: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: c.ink,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text('${order.index + 1}', style: AppType.num(c.onInk)),
                        ),
                      ),
                      Positioned(
                        right: 5,
                        top: 5,
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            opacity: rotNorm > 0 ? 1.0 : 0.0,
                            duration: const Duration(milliseconds: 180),
                            child: AnimatedScale(
                              scale: rotNorm > 0 ? 1.0 : 0.75,
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: c.accent,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  '$rotNorm°',
                                  style: AppType.num(Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              if (order.deleted)
                TapBounce(
                  onTap: onToggleDelete,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MdiIcon(Mdi.restore, size: 17, color: c.ink),
                        const SizedBox(width: 5),
                        Text('Keep', style: AppType.label(c.ink)),
                      ],
                    ),
                  ),
                )
              else ...[
                _TileIconButton(
                  icon: Mdi.chevronLeft,
                  color: onMovePrev == null ? c.faint : c.ink,
                  tooltip: 'Move page ${position + 1} earlier',
                  onTap: onMovePrev,
                ),
                _TileIconButton(
                  icon: Mdi.chevronRight,
                  color: onMoveNext == null ? c.faint : c.ink,
                  tooltip: 'Move page ${position + 1} later',
                  onTap: onMoveNext,
                ),
                _TileIconButton(
                  icon: Mdi.rotateRight,
                  color: c.ink,
                  tooltip: 'Rotate page ${order.index + 1}',
                  onTap: onRotate,
                ),
                _TileIconButton(
                  icon: Mdi.deleteOutline,
                  color: c.accent,
                  tooltip: 'Remove page ${order.index + 1}',
                  onTap: onToggleDelete,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _TileIconButton extends StatelessWidget {
  final int icon;
  final Color color;
  final String tooltip;
  final VoidCallback? onTap;

  const _TileIconButton({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: TapBounce(
        onTap: onTap,
        child: SizedBox(
          width: 30,
          height: 30,
          child: Center(
            child: MdiIcon(icon, size: 17, color: color),
          ),
        ),
      ),
    );
  }
}

// ── Shared Page Stage Helper ─────────────────────────────────────────────────

class _PageStageController {
  final AppState appState;
  final PickedFile file;
  Uint8List? bytes;
  int pageCount = 0;
  int index = 0;
  final Map<int, Uint8List> cache = {};
  final VoidCallback refresh;

  _PageStageController({
    required this.appState,
    required this.file,
    required this.refresh,
  });

  Future<void> init() async {
    bytes = await File(file.path).readAsBytes();
    pageCount = await appState.backend.pageCount(bytes!);
    if (pageCount <= 0) {
      throw UserError('This PDF has no pages.');
    }
    await loadPage(0);
  }

  Future<void> loadPage(int i) async {
    if (bytes == null || pageCount == 0) return;
    index = i.clamp(0, pageCount - 1);
    refresh();
    if (!cache.containsKey(index)) {
      cache[index] = await appState.backend.renderPageJpeg(bytes!, index, maxWidth: 1000);
    }
    refresh();
  }
}

// ── Redact Editor ────────────────────────────────────────────────────────────

class _RedactEditor extends StatefulWidget {
  final AppState appState;
  final PickedFile? file;
  final OptsMap opts;
  final ValueChanged<OptsMap Function(OptsMap)> onChange;
  final ValueChanged<String> onError;

  const _RedactEditor({
    required this.appState,
    required this.file,
    required this.opts,
    required this.onChange,
    required this.onError,
  });

  @override
  State<_RedactEditor> createState() => _RedactEditorState();
}

class _RedactEditorState extends State<_RedactEditor> {
  _PageStageController? _stage;
  Offset? _dragStart;
  Offset? _dragCurrent;
  int _setupGen = 0;

  @override
  void initState() {
    super.initState();
    _setup(clearBoxes: false);
  }

  @override
  void didUpdateWidget(_RedactEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file?.path != widget.file?.path) {
      if (widget.file == null) {
        _setupGen++;
        setState(() {
          _stage = null;
          _dragStart = null;
          _dragCurrent = null;
        });
        if ((widget.opts['boxes'] as Map?)?.isNotEmpty == true) {
          widget.onChange((cur) => {...cur, 'boxes': const <String, Object?>{}});
        }
      } else {
        _setup(clearBoxes: oldWidget.file != null);
      }
    }
  }

  Future<void> _setup({required bool clearBoxes}) async {
    final f = widget.file;
    if (f == null) return;
    final gen = ++_setupGen;
    if (clearBoxes) {
      widget.onChange((cur) => {...cur, 'boxes': const <String, Object?>{}});
    }
    setState(() {
      _stage = null;
      _dragStart = null;
      _dragCurrent = null;
    });
    final st = _PageStageController(
      appState: widget.appState,
      file: f,
      refresh: () {
        if (mounted && gen == _setupGen) setState(() {});
      },
    );
    try {
      await st.init();
      if (!mounted || gen != _setupGen) return;
      final rawBoxes = (widget.opts['boxes'] as Map?) ?? const {};
      if (rawBoxes.keys.any((k) {
        final idx = int.tryParse(k.toString());
        return idx == null || idx < 0 || idx >= st.pageCount;
      })) {
        final cleaned = <String, Object?>{
          for (final e in rawBoxes.entries)
            if ((int.tryParse(e.key.toString()) ?? -1) >= 0 &&
                (int.tryParse(e.key.toString()) ?? -1) < st.pageCount)
              e.key.toString(): e.value,
        };
        widget.onChange((cur) => {...cur, 'boxes': cleaned});
      }
      setState(() => _stage = st);
    } catch (e) {
      if (mounted && gen == _setupGen) widget.onError(e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final st = _stage;
    if (widget.file == null) {
      return Text('Choose a PDF, then drag across anything to black out.', style: AppType.small(c.sub));
    }
    if (st == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(child: CircularProgressIndicator(color: c.accent)),
      );
    }

    final imgBytes = st.cache[st.index];
    final rawBoxes = (widget.opts['boxes'] as Map?) ?? const {};
    final pageKey = '${st.index}';
    final pageBoxes = ((rawBoxes[pageKey] as List?) ?? const [])
        .map((e) => (e as List).map((n) => (n as num).toDouble()).toList())
        .toList();
    var totalAreas = 0;
    var markedPages = 0;
    rawBoxes.forEach((_, v) {
      if (v is List && v.isNotEmpty) {
        markedPages++;
        totalAreas += v.length;
      }
    });
    final imgSize = imgBytes != null ? _jpegSize(imgBytes) : null;
    final pageAspect = (imgSize != null && imgSize.height > 0)
        ? (imgSize.width / imgSize.height).clamp(0.25, 4.0).toDouble()
        : 0.71;

    void setPageBoxes(List<List<double>> next) {
      widget.onChange((cur) {
        final copy = Map<String, Object?>.from((cur['boxes'] as Map?) ?? const {});
        if (next.isEmpty) {
          copy.remove(pageKey);
        } else {
          copy[pageKey] = next;
        }
        return {...cur, 'boxes': copy};
      });
    }

    void goPage(int target) {
      setState(() {
        _dragStart = null;
        _dragCurrent = null;
      });
      st.loadPage(target);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 400,
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: c.sunken,
            borderRadius: BorderRadius.circular(AppRadii.group),
          ),
          child: imgBytes == null
              ? Center(child: CircularProgressIndicator(color: c.accent))
              : Center(
                  child: AspectRatio(
                    aspectRatio: pageAspect,
                    child: LayoutBuilder(
                      builder: (_, box) => GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (d) => setState(() {
                          _dragStart = d.localPosition;
                          _dragCurrent = d.localPosition;
                        }),
                        onPanUpdate: (d) => setState(() => _dragCurrent = d.localPosition),
                        onPanEnd: (_) {
                          if (_dragStart != null &&
                              _dragCurrent != null &&
                              box.maxWidth > 0 &&
                              box.maxHeight > 0) {
                            final x1 = (_dragStart!.dx / box.maxWidth).clamp(0.0, 1.0).toDouble();
                            final y1 = (_dragStart!.dy / box.maxHeight).clamp(0.0, 1.0).toDouble();
                            final x2 = (_dragCurrent!.dx / box.maxWidth).clamp(0.0, 1.0).toDouble();
                            final y2 = (_dragCurrent!.dy / box.maxHeight).clamp(0.0, 1.0).toDouble();
                            final rw = (x2 - x1).abs();
                            final rh = (y2 - y1).abs();
                            if (rw > 0.015 || rh > 0.015) {
                              setPageBoxes([
                                ...pageBoxes,
                                [x1 < x2 ? x1 : x2, y1 < y2 ? y1 : y2, rw, rh],
                              ]);
                            }
                          }
                          setState(() {
                            _dragStart = null;
                            _dragCurrent = null;
                          });
                        },
                        onPanCancel: () => setState(() {
                          _dragStart = null;
                          _dragCurrent = null;
                        }),
                        onTapUp: (d) {
                          if (box.maxWidth <= 0 || box.maxHeight <= 0) return;
                          final nx = d.localPosition.dx / box.maxWidth;
                          final ny = d.localPosition.dy / box.maxHeight;
                          final hit = pageBoxes.lastIndexWhere(
                            (b) =>
                                nx >= b[0] &&
                                nx <= b[0] + b[2] &&
                                ny >= b[1] &&
                                ny <= b[1] + b[3],
                          );
                          if (hit >= 0) {
                            final next = [...pageBoxes]..removeAt(hit);
                            setPageBoxes(next);
                          }
                        },
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 160),
                              child: Image.memory(
                                imgBytes,
                                key: ValueKey('${widget.file?.path}-${st.index}'),
                                fit: BoxFit.fill,
                                width: box.maxWidth,
                                height: box.maxHeight,
                              ),
                            ),
                            for (final b in pageBoxes)
                              Positioned(
                                left: b[0] * box.maxWidth,
                                top: b[1] * box.maxHeight,
                                width: b[2] * box.maxWidth,
                                height: b[3] * box.maxHeight,
                                child: Container(color: Colors.black),
                              ),
                            if (_dragStart != null && _dragCurrent != null)
                              Positioned(
                                left: math
                                    .min(_dragStart!.dx, _dragCurrent!.dx)
                                    .clamp(0.0, box.maxWidth)
                                    .toDouble(),
                                top: math
                                    .min(_dragStart!.dy, _dragCurrent!.dy)
                                    .clamp(0.0, box.maxHeight)
                                    .toDouble(),
                                width: (_dragCurrent!.dx - _dragStart!.dx)
                                    .abs()
                                    .clamp(0.0, box.maxWidth)
                                    .toDouble(),
                                height: (_dragCurrent!.dy - _dragStart!.dy)
                                    .abs()
                                    .clamp(0.0, box.maxHeight)
                                    .toDouble(),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.45),
                                    border: Border.all(color: c.accent, width: 1.5),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        ),
        Row(
          children: [
            IconButton(
              icon: MdiIcon(Mdi.chevronLeft, color: st.index > 0 ? c.ink : c.faint),
              onPressed: st.index > 0 ? () => goPage(st.index - 1) : null,
            ),
            Text('Page ${st.index + 1} of ${st.pageCount}', style: AppType.med(c.ink)),
            IconButton(
              icon: MdiIcon(
                Mdi.chevronRight,
                color: st.index < st.pageCount - 1 ? c.ink : c.faint,
              ),
              onPressed: st.index < st.pageCount - 1 ? () => goPage(st.index + 1) : null,
            ),
            const Spacer(),
            if (pageBoxes.isNotEmpty) ...[
              TextButton(
                onPressed: () => setPageBoxes(pageBoxes.sublist(0, pageBoxes.length - 1)),
                child: Text('Undo', style: AppType.label(c.accent)),
              ),
              TextButton(
                onPressed: () => setPageBoxes(const []),
                child: Text('Clear page', style: AppType.label(c.sub)),
              ),
            ],
          ],
        ),
        if (st.pageCount > 1) ...[
          const SizedBox(height: 6),
          SizedBox(
            height: 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: st.pageCount,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, idx) {
                final active = idx == st.index;
                final list = rawBoxes['$idx'];
                final hasMarks = list is List && list.isNotEmpty;
                return TapBounce(
                  onTap: () => goPage(idx),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: active ? c.accent : c.surface,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      border: Border.all(
                        color: active || hasMarks ? c.accent : c.lineStrong,
                        width: hasMarks && !active ? 1.3 : 0.8,
                      ),
                    ),
                    child: Text(
                      '${idx + 1}',
                      style: AppType.num(active ? Colors.white : (hasMarks ? c.accent : c.sub)),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          totalAreas > 0
              ? '${pluralize(totalAreas, 'area')} on ${pluralize(markedPages, 'page')} will be blacked out. Tap a box to remove it.'
              : 'Drag across private details to black them out. Redacted pages are flattened into images so hidden text cannot be copied.',
          style: AppType.small(c.sub),
        ),
      ],
    );
  }
}

// ── Crop & Resize Editor ─────────────────────────────────────────────────────

class _CropResizeEditor extends StatefulWidget {
  final AppState appState;
  final PickedFile? file;
  final OptsMap opts;
  final ValueChanged<OptsMap Function(OptsMap)> onChange;
  final ValueChanged<String> onError;

  const _CropResizeEditor({
    required this.appState,
    required this.file,
    required this.opts,
    required this.onChange,
    required this.onError,
  });

  @override
  State<_CropResizeEditor> createState() => _CropResizeEditorState();
}

class _CropResizeEditorState extends State<_CropResizeEditor> {
  _PageStageController? _stage;
  String _note = '';
  int _setupGen = 0;
  bool? _autoAll;
  String _autoLabel = '';
  List<double>? _liveRect;
  List<double>? _dragStartRect;
  Offset _dragTotal = Offset.zero;

  @override
  void initState() {
    super.initState();
    _setup(clearBoxes: false);
  }

  @override
  void didUpdateWidget(_CropResizeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file?.path != widget.file?.path) {
      if (widget.file == null) {
        _setupGen++;
        setState(() {
          _stage = null;
          _note = '';
          _autoAll = null;
          _autoLabel = '';
          _liveRect = null;
          _dragStartRect = null;
        });
        if ((widget.opts['boxes'] as Map?)?.isNotEmpty == true) {
          widget.onChange((cur) => {...cur, 'boxes': const <String, Object?>{}});
        }
      } else {
        _setup(clearBoxes: oldWidget.file != null);
      }
    }
  }

  Future<void> _setup({required bool clearBoxes}) async {
    final f = widget.file;
    if (f == null) return;
    final gen = ++_setupGen;
    if (clearBoxes) {
      widget.onChange((cur) => {...cur, 'boxes': const <String, Object?>{}});
    }
    setState(() {
      _stage = null;
      _note = '';
      _autoAll = null;
      _autoLabel = '';
      _liveRect = null;
      _dragStartRect = null;
    });
    final st = _PageStageController(
      appState: widget.appState,
      file: f,
      refresh: () {
        if (mounted && gen == _setupGen) setState(() {});
      },
    );
    try {
      await st.init();
      if (!mounted || gen != _setupGen) return;
      final existing = (widget.opts['boxes'] as Map?) ?? const {};
      if (existing.keys.any((k) {
        final idx = int.tryParse(k.toString());
        return idx == null || idx < 0 || idx >= st.pageCount;
      })) {
        final cleaned = <String, Object?>{
          for (final e in existing.entries)
            if ((int.tryParse(e.key.toString()) ?? -1) >= 0 &&
                (int.tryParse(e.key.toString()) ?? -1) < st.pageCount)
              e.key.toString(): e.value,
        };
        widget.onChange((cur) => {...cur, 'boxes': cleaned});
      }
      setState(() => _stage = st);
    } catch (e) {
      if (mounted && gen == _setupGen) widget.onError(e.toString());
    }
  }

  Future<void> _runAutoCrop(bool all, _PageStageController st) async {
    if (_autoAll != null || st.bytes == null || st.pageCount <= 0) return;
    final gen = _setupGen;
    final indices = all ? [for (var i = 0; i < st.pageCount; i++) i] : [st.index];
    final found = <String, List<double>>{};
    try {
      for (var n = 0; n < indices.length; n++) {
        if (!mounted || gen != _setupGen) return;
        setState(() {
          _autoAll = all;
          _autoLabel = all ? '${n + 1} of ${indices.length}…' : 'Cropping…';
          _note = '';
        });
        final i = indices[n];
        final jpg = st.cache[i] ??
            await st.appState.backend.renderPageJpeg(st.bytes!, i, maxWidth: 1000);
        if (!mounted || gen != _setupGen) return;
        st.cache[i] ??= jpg;
        final crop =
            await NativeAndroid.detectAutoCropBitmapBytes(jpg) ?? autoCropImageMargin(jpg);
        if (!mounted || gen != _setupGen) return;
        if (crop != null) found['$i'] = crop;
      }
      if (found.isNotEmpty) {
        widget.onChange((cur) {
          final m = Map<String, Object?>.from((cur['boxes'] as Map?) ?? const {});
          m.addAll(found);
          return {...cur, 'boxes': m};
        });
      }
      setState(() {
        if (found.isNotEmpty && all) {
          _note =
              'Auto crop trimmed ${pluralize(found.length, 'page')} of ${st.pageCount}. Drag any corner to adjust.';
        } else if (found.isNotEmpty) {
          _note = 'Trimmed margins on page ${st.index + 1}. Drag any corner to adjust.';
        } else if (all) {
          _note = 'Nothing to trim: every page already runs to its edges.';
        } else {
          _note = 'Nothing to trim on this page.';
        }
      });
    } catch (e) {
      if (mounted && gen == _setupGen) widget.onError(e.toString());
    } finally {
      if (mounted && gen == _setupGen) {
        setState(() {
          _autoAll = null;
          _autoLabel = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final isResize = widget.opts.str('mode', 'crop') == 'resize';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OptionsList(
          defs: cropToolOpts,
          opts: widget.opts,
          onChange: (next) => widget.onChange((_) => next),
        ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: widget.file == null
              ? Padding(
                  key: const ValueKey('empty'),
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Choose a PDF, then pull the corners in to keep just part of the page.',
                    style: AppType.small(c.sub),
                  ),
                )
              : isResize
                  ? Padding(
                      key: const ValueKey('resize'),
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Every page is scaled cleanly to fit the chosen size, keeping its shape.',
                        style: AppType.small(c.sub),
                      ),
                    )
                  : _stage == null
                      ? const Padding(
                          key: ValueKey('loading'),
                          padding: EdgeInsets.symmetric(vertical: 28),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : KeyedSubtree(
                          key: const ValueKey('crop-stage'),
                          child: _buildCropStage(c, _stage!),
                        ),
        ),
      ],
    );
  }

  Widget _buildCropStage(AppPalette c, _PageStageController st) {
    final imgBytes = st.cache[st.index];
    final boxes = Map<String, Object?>.from((widget.opts['boxes'] as Map?) ?? const {});
    final rawStored = boxes['${st.index}'] as List?;
    final stored = rawStored != null && rawStored.length >= 4
        ? rawStored.map((e) => (e as num).toDouble()).toList()
        : null;
    final rect = _liveRect ?? stored ?? const [0.0, 0.0, 1.0, 1.0];
    final imgSize = imgBytes != null ? _jpegSize(imgBytes) : null;
    final pageAspect = (imgSize != null && imgSize.height > 0)
        ? (imgSize.width / imgSize.height).clamp(0.25, 4.0).toDouble()
        : 0.71;

    void setBox(List<double>? next) {
      widget.onChange((cur) {
        final m = Map<String, Object?>.from((cur['boxes'] as Map?) ?? const {});
        if (next == null) {
          m.remove('${st.index}');
        } else {
          m['${st.index}'] = next;
        }
        return {...cur, 'boxes': m};
      });
    }

    void goPage(int target) {
      setState(() {
        _liveRect = null;
        _dragStartRect = null;
        _note = '';
      });
      st.loadPage(target);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 360,
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.sunken,
            borderRadius: BorderRadius.circular(AppRadii.group),
          ),
          child: imgBytes == null
              ? Center(child: CircularProgressIndicator(color: c.accent))
              : Center(
                  child: AspectRatio(
                    aspectRatio: pageAspect,
                    child: LayoutBuilder(
                      builder: (_, box) {
                        final x = rect[0] * box.maxWidth;
                        final y = rect[1] * box.maxHeight;
                        final w = rect[2] * box.maxWidth;
                        final h = rect[3] * box.maxHeight;
                        return Stack(
                          fit: StackFit.expand,
                          clipBehavior: Clip.none,
                          children: [
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 160),
                              child: Image.memory(
                                imgBytes,
                                key: ValueKey('${widget.file?.path}-${st.index}'),
                                fit: BoxFit.fill,
                                width: box.maxWidth,
                                height: box.maxHeight,
                              ),
                            ),
                            IgnorePointer(
                              child: CustomPaint(
                                painter: _CropScrimPainter(Rect.fromLTWH(x, y, w, h)),
                              ),
                            ),
                            for (final corner in const [
                              (0, 0),
                              (1, 0),
                              (0, 1),
                              (1, 1),
                            ])
                              _cornerHandle(
                                c: c,
                                cx: (corner.$1 == 1 ? rect[0] + rect[2] : rect[0]) * box.maxWidth,
                                cy: (corner.$2 == 1 ? rect[1] + rect[3] : rect[1]) * box.maxHeight,
                                onStart: () {
                                  _dragStartRect = List<double>.of(
                                    _liveRect ?? stored ?? const [0.0, 0.0, 1.0, 1.0],
                                  );
                                  _dragTotal = Offset.zero;
                                },
                                onDelta: (dxPx, dyPx) {
                                  _dragTotal += Offset(dxPx, dyPx);
                                  final s = _dragStartRect;
                                  if (s == null || box.maxWidth <= 0 || box.maxHeight <= 0) return;
                                  const minCrop = 0.08;
                                  var x0 = s[0];
                                  var y0 = s[1];
                                  var x1 = s[0] + s[2];
                                  var y1 = s[1] + s[3];
                                  final dx = _dragTotal.dx / box.maxWidth;
                                  final dy = _dragTotal.dy / box.maxHeight;
                                  if (corner.$1 == 0) {
                                    x0 = (s[0] + dx).clamp(0.0, x1 - minCrop).toDouble();
                                  } else {
                                    x1 = (s[0] + s[2] + dx).clamp(x0 + minCrop, 1.0).toDouble();
                                  }
                                  if (corner.$2 == 0) {
                                    y0 = (s[1] + dy).clamp(0.0, y1 - minCrop).toDouble();
                                  } else {
                                    y1 = (s[1] + s[3] + dy).clamp(y0 + minCrop, 1.0).toDouble();
                                  }
                                  setState(() => _liveRect = [x0, y0, x1 - x0, y1 - y0]);
                                },
                                onEnd: () {
                                  final committed = _liveRect;
                                  setState(() {
                                    _liveRect = null;
                                    _dragStartRect = null;
                                  });
                                  if (committed != null) setBox(committed);
                                },
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            IconButton(
              icon: MdiIcon(Mdi.chevronLeft, color: st.index > 0 ? c.ink : c.faint),
              onPressed: st.index > 0 ? () => goPage(st.index - 1) : null,
            ),
            Text('Page ${st.index + 1} of ${st.pageCount}', style: AppType.med(c.ink)),
            IconButton(
              icon: MdiIcon(
                Mdi.chevronRight,
                color: st.index < st.pageCount - 1 ? c.ink : c.faint,
              ),
              onPressed: st.index < st.pageCount - 1 ? () => goPage(st.index + 1) : null,
            ),
            const Spacer(),
            if (stored != null && st.pageCount > 1)
              TextButton(
                onPressed: () {
                  widget.onChange((cur) => {
                        ...cur,
                        'boxes': {
                          for (var i = 0; i < st.pageCount; i++) '$i': stored,
                        },
                      });
                  setState(() => _note = 'Applied frame to all ${st.pageCount} pages.');
                },
                child: Text('Apply to all', style: AppType.label(c.accent)),
              ),
            if (stored != null)
              TextButton(
                onPressed: () {
                  setBox(null);
                  setState(() => _note = 'Reset page ${st.index + 1}.');
                },
                child: Text('Reset page', style: AppType.label(c.sub)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: AppBtn(
                _autoAll == false && _autoLabel.isNotEmpty ? _autoLabel : 'Auto crop',
                icon: Mdi.autoFix,
                kind: BtnKind.secondary,
                busy: _autoAll == false,
                enabled: imgBytes != null && _autoAll == null,
                height: 44,
                onTap: () => _runAutoCrop(false, st),
              ),
            ),
            if (st.pageCount > 1) ...[
              const SizedBox(width: 10),
              Expanded(
                child: AppBtn(
                  _autoAll == true && _autoLabel.isNotEmpty ? _autoLabel : 'Auto crop all',
                  icon: Mdi.autoFix,
                  kind: BtnKind.secondary,
                  busy: _autoAll == true,
                  enabled: _autoAll == null && st.bytes != null,
                  height: 44,
                  onTap: () => _runAutoCrop(true, st),
                ),
              ),
            ],
          ],
        ),
        if (st.pageCount > 1) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: st.pageCount,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final active = i == st.index;
                final hasCrop = boxes.containsKey('$i');
                return TapBounce(
                  onTap: () => goPage(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: active ? c.accent : c.surface,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      border: Border.all(
                        color: active || hasCrop ? c.accent : c.lineStrong,
                        width: hasCrop && !active ? 1.3 : 0.8,
                      ),
                    ),
                    child: Text(
                      '${i + 1}',
                      style: AppType.num(active ? Colors.white : (hasCrop ? c.accent : c.sub)),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 8),
        SmoothReveal(
          show: true,
          child: Text(
            _note.isNotEmpty
                ? _note
                : boxes.isNotEmpty
                    ? '${pluralize(boxes.length, 'page')} cropped. Leave others untouched to keep them whole.'
                    : 'Pull any corner in, or tap Auto crop to trim white margins.',
            style: AppType.small(c.sub),
          ),
        ),
      ],
    );
  }

  Widget _cornerHandle({
    required AppPalette c,
    required double cx,
    required double cy,
    required VoidCallback onStart,
    required void Function(double dx, double dy) onDelta,
    required VoidCallback onEnd,
  }) {
    return Positioned(
      left: cx - 22,
      top: cy - 22,
      width: 44,
      height: 44,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => onStart(),
        onPanUpdate: (d) => onDelta(d.delta.dx, d.delta.dy),
        onPanEnd: (_) => onEnd(),
        onPanCancel: onEnd,
        child: Center(
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: c.accent, width: 2.5),
              boxShadow: const [
                BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 1)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CropScrimPainter extends CustomPainter {
  final Rect rect;
  const _CropScrimPainter(this.rect);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(rect);
    canvas.drawPath(
      path,
      Paint()..color = Colors.black.withValues(alpha: 0.48),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(_CropScrimPainter oldDelegate) => oldDelegate.rect != rect;
}

// ── Fill & Sign Editor ───────────────────────────────────────────────────────

Future<Size?> _decodeImageSize(Uint8List bytes) async {
  try {
    final c = Completer<ui.Image>();
    ui.decodeImageFromList(bytes, c.complete);
    final img = await c.future;
    final sz = Size(img.width.toDouble(), img.height.toDouble());
    img.dispose();
    return sz;
  } catch (_) {
    return null;
  }
}

Future<File?> _saveSignaturePng(
  List<List<Offset>> strokes,
  double penWidth,
  Directory outDir,
) async {
  final pts = [for (final s in strokes) ...s];
  if (pts.isEmpty) return null;
  final pad = penWidth * 2;
  var minX = pts.first.dx;
  var maxX = pts.first.dx;
  var minY = pts.first.dy;
  var maxY = pts.first.dy;
  for (final pt in pts) {
    if (pt.dx < minX) minX = pt.dx;
    if (pt.dx > maxX) maxX = pt.dx;
    if (pt.dy < minY) minY = pt.dy;
    if (pt.dy > maxY) maxY = pt.dy;
  }
  minX -= pad;
  minY -= pad;
  maxX += pad;
  maxY += pad;
  const k = 2.0;
  final w = math.max(1, ((maxX - minX) * k).round());
  final h = math.max(1, ((maxY - minY) * k).round());

  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
  final strokePaint = Paint()
    ..color = const Color(0xFF0F172A)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = penWidth * k;
  final dotPaint = Paint()..color = const Color(0xFF0F172A);

  for (final s in strokes) {
    if (s.isEmpty) continue;
    if (s.length == 1) {
      canvas.drawCircle(
        Offset((s.first.dx - minX) * k, (s.first.dy - minY) * k),
        penWidth * k * 0.5,
        dotPaint,
      );
      continue;
    }
    final path = Path()..moveTo((s[0].dx - minX) * k, (s[0].dy - minY) * k);
    for (var i = 1; i < s.length; i++) {
      path.lineTo((s[i].dx - minX) * k, (s[i].dy - minY) * k);
    }
    canvas.drawPath(path, strokePaint);
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(w, h);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  if (byteData == null) return null;
  outDir.createSync(recursive: true);
  final file = File(p.join(outDir.path, 'sig-${uid()}.png'));
  await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
  return file;
}

const List<(String, String)> _signPenColors = [
  ('#0F172A', 'Black'),
  ('#1D4ED8', 'Blue'),
  ('#DC2626', 'Red'),
  ('#15803D', 'Green'),
  ('#6B7280', 'Grey'),
];

const List<double> _signOpacitySteps = [1.0, 0.75, 0.5, 0.25];

class _FillSignEditor extends StatefulWidget {
  final AppState appState;
  final PickedFile? file;
  final OptsMap opts;
  final ValueChanged<OptsMap Function(OptsMap)> onChange;
  final ValueChanged<String> onError;

  const _FillSignEditor({
    required this.appState,
    required this.file,
    required this.opts,
    required this.onChange,
    required this.onError,
  });

  @override
  State<_FillSignEditor> createState() => _FillSignEditorState();
}

class _FillSignEditorState extends State<_FillSignEditor> {
  _PageStageController? _stage;
  int _selected = -1;
  int _setupGen = 0;
  (int index, double x, double y)? _drag;
  int? _dragIdx;
  double _dragStartX = 0;
  double _dragStartY = 0;
  Offset _dragTotal = Offset.zero;
  double _lastPageAspect = 0.71;

  @override
  void initState() {
    super.initState();
    _setup(clearItems: false);
  }

  @override
  void didUpdateWidget(_FillSignEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file?.path != widget.file?.path) {
      if (widget.file == null) {
        _setupGen++;
        setState(() {
          _stage = null;
          _selected = -1;
          _drag = null;
        });
        if ((widget.opts['items'] as List?)?.isNotEmpty == true) {
          widget.onChange((cur) => {...cur, 'items': const <Object?>[]});
        }
      } else {
        _setup(clearItems: oldWidget.file != null);
      }
    }
  }

  Future<void> _setup({required bool clearItems}) async {
    final f = widget.file;
    if (f == null) return;
    final gen = ++_setupGen;
    if (clearItems) {
      widget.onChange((cur) => {...cur, 'items': const <Object?>[]});
    }
    setState(() {
      _stage = null;
      _selected = -1;
      _drag = null;
    });
    final st = _PageStageController(
      appState: widget.appState,
      file: f,
      refresh: () {
        if (mounted && gen == _setupGen) setState(() {});
      },
    );
    try {
      await st.init();
      if (!mounted || gen != _setupGen) return;
      final existing = ((widget.opts['items'] as List?) ?? const [])
          .map((e) => SignItem.fromJson((e as Map).cast<String, Object?>()))
          .toList();
      if (existing.any((it) => it.page < 0 || it.page >= st.pageCount)) {
        widget.onChange((cur) => {
              ...cur,
              'items': [
                for (final it in existing)
                  if (it.page >= 0 && it.page < st.pageCount) it.toJson(),
              ],
            });
      }
      setState(() => _stage = st);
    } catch (e) {
      if (mounted && gen == _setupGen) widget.onError(e.toString());
    }
  }

  Future<void> _openTextDialog(
    List<SignItem> items,
    void Function(List<SignItem>) setItems,
    int pageIndex, {
    int? editIndex,
  }) async {
    final initial = editIndex != null ? items[editIndex].text : '';
    final typed = await showPromptDialog(
      context,
      title: editIndex == null ? 'Add text' : 'Edit text',
      initial: initial,
      placeholder: 'Type text for page ${pageIndex + 1}',
      submitLabel: editIndex == null ? 'Add' : 'Save',
    );
    if (!mounted || typed == null) return;
    final text = winAnsi(typed).trim();
    if (text.isEmpty) {
      widget.onError('Text on the page can only use Latin letters, numbers and common symbols.');
      return;
    }
    if (RegExp(r'[^\x20-\x7E\xA0-\xFF‘’“”–—₹]').hasMatch(typed)) {
      widget.onError('Some non-Latin characters were skipped because standard PDF forms use Latin fonts.');
    }
    if (editIndex == null) {
      setItems([
        ...items,
        SignItem(
          page: pageIndex,
          kind: 'text',
          x: 0.12,
          y: 0.15,
          size: 0.032,
          text: text,
        ),
      ]);
      setState(() => _selected = items.length);
    } else {
      final next = [...items];
      next[editIndex] = next[editIndex].copyWith(text: text);
      setItems(next);
    }
  }

  Future<void> _addImageFile(
    String srcPath,
    List<SignItem> items,
    void Function(List<SignItem>) setItems,
    int pageIndex,
  ) async {
    final srcFile = File(srcPath);
    if (!srcFile.existsSync()) {
      widget.onError('Could not read the selected image.');
      return;
    }
    final raw = await srcFile.readAsBytes();
    final sz = await _decodeImageSize(raw);
    if (sz == null || sz.width <= 0 || sz.height <= 0) {
      widget.onError('Pick a PNG or JPEG image that can be added to a PDF.');
      return;
    }
    final dir = Directory(p.join(widget.appState.storage.baseDir.path, 'sign-images'))
      ..createSync(recursive: true);
    final ext = p.extension(srcPath).toLowerCase() == '.png' ? '.png' : '.jpg';
    final copy = File(p.join(dir.path, '${uid()}$ext'));
    await srcFile.copy(copy.path);
    final imgAspect = sz.height / sz.width;
    const targetW = 0.34;
    final targetH = (targetW * _lastPageAspect * imgAspect).clamp(0.06, 0.65).toDouble();
    if (!mounted) return;
    setItems([
      ...items,
      SignItem(
        page: pageIndex,
        kind: 'image',
        x: 0.14,
        y: 0.18,
        w: targetW,
        h: targetH,
        path: copy.path,
      ),
    ]);
    setState(() => _selected = items.length);
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final st = _stage;
    if (widget.file == null) {
      return Text('Choose a PDF to type text or place a signature.', style: AppType.small(c.sub));
    }
    if (st == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final imgBytes = st.cache[st.index];
    final items = ((widget.opts['items'] as List?) ?? const [])
        .map((e) => SignItem.fromJson((e as Map).cast<String, Object?>()))
        .toList();
    final selIndex = (_selected >= 0 && _selected < items.length) ? _selected : -1;
    final selectedItem = selIndex >= 0 && items[selIndex].page == st.index ? items[selIndex] : null;
    final imgSize = imgBytes != null ? _jpegSize(imgBytes) : null;
    final pageAspect = (imgSize != null && imgSize.height > 0)
        ? (imgSize.width / imgSize.height).clamp(0.25, 4.0).toDouble()
        : 0.71;
    _lastPageAspect = pageAspect;

    void setItems(List<SignItem> next) {
      widget.onChange((cur) => {...cur, 'items': next.map((x) => x.toJson()).toList()});
    }

    void updateSelected(SignItem Function(SignItem) fn) {
      if (selIndex < 0 || selIndex >= items.length) return;
      final next = [...items];
      next[selIndex] = fn(next[selIndex]);
      setItems(next);
    }

    void scaleSelected(double factor) {
      updateSelected((it) {
        if (it.kind == 'text') {
          return it.copyWith(size: (it.size * factor).clamp(0.010, 0.25).toDouble());
        }
        return it.copyWith(
          w: (it.w * factor).clamp(0.05, 0.95).toDouble(),
          h: (it.h * factor).clamp(0.03, 0.95).toDouble(),
        );
      });
    }

    void rotateSelected(double deltaDeg) {
      updateSelected((it) {
        var nextDeg = (((it.angle + deltaDeg) % 360) + 540) % 360 - 180;
        if (nextDeg == -180) nextDeg = 180;
        return it.copyWith(angle: nextDeg.toDouble());
      });
    }

    void goPage(int target) {
      setState(() {
        _selected = -1;
        _drag = null;
      });
      st.loadPage(target);
    }

    final closestOpacity = selectedItem == null
        ? 1.0
        : _signOpacitySteps.reduce(
            (a, b) => (a - selectedItem.opacity).abs() <= (b - selectedItem.opacity).abs() ? a : b,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 380,
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: c.sunken,
            borderRadius: BorderRadius.circular(AppRadii.group),
          ),
          child: imgBytes == null
              ? Center(child: CircularProgressIndicator(color: c.accent))
              : Center(
                  child: AspectRatio(
                    aspectRatio: pageAspect,
                    child: LayoutBuilder(
                      builder: (_, box) => Stack(
                        fit: StackFit.expand,
                        children: [
                          GestureDetector(
                            onTap: () => setState(() => _selected = -1),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 160),
                              child: Image.memory(
                                imgBytes,
                                key: ValueKey('${widget.file?.path}-${st.index}'),
                                fit: BoxFit.fill,
                                width: box.maxWidth,
                                height: box.maxHeight,
                              ),
                            ),
                          ),
                          for (var i = 0; i < items.length; i++)
                            if (items[i].page == st.index) ...[
                              Positioned(
                                left: (_drag?.$1 == i ? _drag!.$2 : items[i].x) * box.maxWidth,
                                top: (_drag?.$1 == i ? _drag!.$3 : items[i].y) * box.maxHeight,
                                child: GestureDetector(
                                  onTap: () => setState(() => _selected = i),
                                  onPanStart: (_) {
                                    setState(() {
                                      _selected = i;
                                      _dragIdx = i;
                                      _dragStartX = items[i].x;
                                      _dragStartY = items[i].y;
                                      _dragTotal = Offset.zero;
                                      _drag = (i, items[i].x, items[i].y);
                                    });
                                  },
                                  onPanUpdate: (d) {
                                    if (_dragIdx != i || box.maxWidth <= 0 || box.maxHeight <= 0) {
                                      return;
                                    }
                                    _dragTotal += d.delta;
                                    final item = items[i];
                                    final iw = item.kind == 'image' ? item.w : 0.05;
                                    final ih = item.kind == 'image' ? item.h : item.size;
                                    final maxX = math.max(0.0, 1.0 - iw);
                                    final maxY = math.max(0.0, 1.0 - ih);
                                    final nx = (_dragStartX + _dragTotal.dx / box.maxWidth)
                                        .clamp(0.0, maxX)
                                        .toDouble();
                                    final ny = (_dragStartY + _dragTotal.dy / box.maxHeight)
                                        .clamp(0.0, maxY)
                                        .toDouble();
                                    setState(() => _drag = (i, nx, ny));
                                  },
                                  onPanEnd: (_) {
                                    final committed = _drag;
                                    setState(() {
                                      _drag = null;
                                      _dragIdx = null;
                                    });
                                    if (committed != null && committed.$1 < items.length) {
                                      final next = [...items];
                                      next[committed.$1] = next[committed.$1].copyWith(
                                        x: committed.$2,
                                        y: committed.$3,
                                      );
                                      setItems(next);
                                    }
                                  },
                                  onPanCancel: () => setState(() {
                                    _drag = null;
                                    _dragIdx = null;
                                  }),
                                  child: Transform.rotate(
                                    angle: items[i].angle * math.pi / 180.0,
                                    child: Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: selIndex == i ? c.accent : Colors.transparent,
                                          width: 1.2,
                                        ),
                                        color: selIndex == i
                                            ? c.accentSoft.withValues(alpha: 0.45)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                      child: Opacity(
                                        opacity: items[i].opacity.clamp(0.05, 1.0).toDouble(),
                                        child: items[i].kind == 'image'
                                            ? SizedBox(
                                                width: items[i].w * box.maxWidth,
                                                height: items[i].h * box.maxHeight,
                                                child: File(items[i].path).existsSync()
                                                    ? Image.file(
                                                        File(items[i].path),
                                                        fit: BoxFit.contain,
                                                      )
                                                    : const SizedBox(),
                                              )
                                            : Text(
                                                items[i].text,
                                                style: TextStyle(
                                                  fontSize: items[i].size * box.maxHeight,
                                                  height: 1.15,
                                                  color: Color(
                                                    int.tryParse(
                                                          'FF${(items[i].color ?? defaultPenHex).replaceFirst('#', '')}',
                                                          radix: 16,
                                                        ) ??
                                                        0xFF0F172A,
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                        ],
                      ),
                    ),
                  ),
                ),
        ),
        Row(
          children: [
            IconButton(
              icon: MdiIcon(Mdi.chevronLeft, color: st.index > 0 ? c.ink : c.faint),
              onPressed: st.index > 0 ? () => goPage(st.index - 1) : null,
            ),
            Text('Page ${st.index + 1} of ${st.pageCount}', style: AppType.med(c.ink)),
            IconButton(
              icon: MdiIcon(
                Mdi.chevronRight,
                color: st.index < st.pageCount - 1 ? c.ink : c.faint,
              ),
              onPressed: st.index < st.pageCount - 1 ? () => goPage(st.index + 1) : null,
            ),
            const Spacer(),
            if (selectedItem != null) ...[
              if (selectedItem.kind == 'text')
                IconButton(
                  tooltip: 'Edit text',
                  icon: MdiIcon(Mdi.pencilOutline, size: 19, color: c.ink),
                  onPressed: () =>
                      _openTextDialog(items, setItems, st.index, editIndex: selIndex),
                ),
              IconButton(
                tooltip: 'Smaller',
                icon: MdiIcon(Mdi.formatFontSizeDecrease, size: 19, color: c.ink),
                onPressed: () => scaleSelected(1 / 1.18),
              ),
              IconButton(
                tooltip: 'Bigger',
                icon: MdiIcon(Mdi.formatFontSizeIncrease, size: 19, color: c.ink),
                onPressed: () => scaleSelected(1.18),
              ),
              IconButton(
                tooltip: 'Remove',
                icon: MdiIcon(Mdi.deleteOutline, size: 19, color: c.accent),
                onPressed: () {
                  final next = [...items]..removeAt(selIndex);
                  setState(() => _selected = -1);
                  setItems(next);
                },
              ),
            ],
          ],
        ),
        SmoothReveal(
          show: selectedItem != null,
          child: selectedItem == null
              ? const SizedBox.shrink()
              : Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(AppRadii.group),
                    border: Border.all(color: c.lineStrong, width: 0.8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (selectedItem.kind == 'text') ...[
                        Row(
                          children: [
                            Text('Colour', style: AppType.small(c.sub)),
                            const SizedBox(width: 12),
                            for (final swatch in _signPenColors)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: TapBounce(
                                  onTap: () => updateSelected(
                                    (it) => it.copyWith(color: swatch.$1),
                                  ),
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    padding: const EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: (selectedItem.color ?? defaultPenHex) == swatch.$1
                                            ? c.accent
                                            : Colors.transparent,
                                        width: 2,
                                      ),
                                    ),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: Color(
                                          int.parse('FF${swatch.$1.substring(1)}', radix: 16),
                                        ),
                                        shape: BoxShape.circle,
                                        border: Border.all(color: c.lineStrong, width: 0.6),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],
                      Text('Opacity', style: AppType.small(c.sub)),
                      const SizedBox(height: 6),
                      SegmentedPill<double>(
                        items: const [
                          (1.0, '100%'),
                          (0.75, '75%'),
                          (0.5, '50%'),
                          (0.25, '25%'),
                        ],
                        value: closestOpacity,
                        onChanged: (v) => updateSelected((it) => it.copyWith(opacity: v)),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text('Rotate', style: AppType.small(c.sub)),
                          const SizedBox(width: 10),
                          IconButton(
                            tooltip: 'Rotate left',
                            icon: MdiIcon(Mdi.rotateLeft, size: 19, color: c.ink),
                            onPressed: () => rotateSelected(-15),
                          ),
                          TapBounce(
                            onTap: () => updateSelected((it) => it.copyWith(angle: 0)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                              child: SizedBox(
                                width: 44,
                                child: Text(
                                  '${selectedItem.angle.round()}°',
                                  textAlign: TextAlign.center,
                                  style: AppType.num(c.ink),
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Rotate right',
                            icon: MdiIcon(Mdi.rotateRight, size: 19, color: c.ink),
                            onPressed: () => rotateSelected(15),
                          ),
                          const Spacer(),
                          TapBounce(
                            onTap: () => rotateSelected(90),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(AppRadii.pill),
                                border: Border.all(color: c.lineStrong),
                              ),
                              child: Text('+90°', style: AppType.label(c.ink)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
        ),
        Row(
          children: [
            Expanded(
              child: AppBtn(
                'Text',
                icon: Mdi.formatText,
                kind: BtnKind.secondary,
                height: 44,
                onTap: () => _openTextDialog(items, setItems, st.index),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppBtn(
                'Signature',
                icon: Mdi.drawPen,
                kind: BtnKind.secondary,
                height: 44,
                onTap: () async {
                  final sigDir = Directory(
                    p.join(widget.appState.storage.baseDir.path, 'signature'),
                  );
                  final sigFile = await showDialog<File>(
                    context: context,
                    builder: (_) => _SignaturePadDialog(signatureDir: sigDir),
                  );
                  if (!mounted || sigFile == null) return;
                  await _addImageFile(sigFile.path, items, setItems, st.index);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppBtn(
                'Picture',
                icon: Mdi.imageOutline,
                kind: BtnKind.secondary,
                height: 44,
                onTap: () async {
                  try {
                    final pics = await PlatformFiles.pickImages(multi: false);
                    if (!mounted || pics.isEmpty) return;
                    await _addImageFile(pics.first.path, items, setItems, st.index);
                  } catch (e) {
                    if (mounted) widget.onError('Could not pick image: $e');
                  }
                },
              ),
            ),
          ],
        ),
        if (st.pageCount > 1) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: st.pageCount,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, idx) {
                final active = idx == st.index;
                final hasItems = items.any((it) => it.page == idx);
                return TapBounce(
                  onTap: () => goPage(idx),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: active ? c.accent : c.surface,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      border: Border.all(
                        color: active || hasItems ? c.accent : c.lineStrong,
                        width: hasItems && !active ? 1.3 : 0.8,
                      ),
                    ),
                    child: Text(
                      '${idx + 1}',
                      style: AppType.num(active ? Colors.white : (hasItems ? c.accent : c.sub)),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          items.isNotEmpty
              ? '${pluralize(items.length, 'item')} added. Drag to move; tap an item to resize, tint, fade or rotate.'
              : 'Add text, draw a signature, or pick an image, then drag it onto the page.',
          style: AppType.small(c.sub),
        ),
      ],
    );
  }
}

class _SignaturePadDialog extends StatefulWidget {
  final Directory signatureDir;
  const _SignaturePadDialog({required this.signatureDir});

  @override
  State<_SignaturePadDialog> createState() => _SignaturePadDialogState();
}

class _SignaturePadDialogState extends State<_SignaturePadDialog> {
  final List<List<Offset>> _strokes = [];
  List<Offset> _live = [];
  File? _savedFile;
  bool _drawing = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  void _loadSaved() {
    if (!widget.signatureDir.existsSync()) return;
    final files = widget.signatureDir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.png'))
        .toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    if (files.isNotEmpty) {
      _savedFile = files.first;
      _drawing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return AlertDialog(
      backgroundColor: c.surface,
      title: Text('Your signature', style: AppType.title(c.ink)),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _drawing
                  ? 'Sign with your finger. It is saved on this device for next time.'
                  : 'Saved on this device.',
              style: AppType.small(c.sub),
            ),
            const SizedBox(height: 12),
            Container(
              height: 170,
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadii.group),
                border: Border.all(color: c.lineStrong),
              ),
              child: _drawing
                  ? Stack(
                      children: [
                        if (_strokes.isEmpty && _live.isEmpty)
                          Center(
                            child: Text(
                              'Sign here',
                              style: AppType.title(const Color(0xFFB8B4B0)),
                            ),
                          ),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanStart: (d) => setState(() => _live = [d.localPosition]),
                          onPanUpdate: (d) =>
                              setState(() => _live = [..._live, d.localPosition]),
                          onPanEnd: (_) => setState(() {
                            if (_live.isNotEmpty) _strokes.add(_live);
                            _live = [];
                          }),
                          onPanCancel: () => setState(() => _live = []),
                          child: CustomPaint(
                            size: Size.infinite,
                            painter: _SignaturePadPainter(_strokes, _live),
                          ),
                        ),
                      ],
                    )
                  : (_savedFile != null
                      ? Padding(
                          padding: const EdgeInsets.all(14),
                          child: Image.file(_savedFile!, fit: BoxFit.contain),
                        )
                      : const SizedBox()),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (_drawing) ...[
                  Expanded(
                    child: AppBtn(
                      'Clear',
                      kind: BtnKind.secondary,
                      enabled: _strokes.isNotEmpty && !_saving,
                      height: 44,
                      onTap: () => setState(() {
                        _strokes.clear();
                        _live = [];
                      }),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppBtn(
                      'Save & use',
                      kind: BtnKind.primary,
                      busy: _saving,
                      enabled: _strokes.isNotEmpty && !_saving,
                      height: 44,
                      onTap: () async {
                        setState(() => _saving = true);
                        final file = await _saveSignaturePng(
                          _strokes,
                          3.0,
                          widget.signatureDir,
                        );
                        if (!context.mounted) return;
                        Navigator.of(context).pop(file);
                      },
                    ),
                  ),
                ] else ...[
                  Expanded(
                    child: AppBtn(
                      'Draw new',
                      kind: BtnKind.secondary,
                      height: 44,
                      onTap: () => setState(() {
                        _drawing = true;
                        _strokes.clear();
                        _live = [];
                      }),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppBtn(
                      'Use it',
                      kind: BtnKind.primary,
                      height: 44,
                      onTap: () => Navigator.of(context).pop(_savedFile),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SignaturePadPainter extends CustomPainter {
  final List<List<Offset>> strokes;
  final List<Offset> live;

  _SignaturePadPainter(this.strokes, this.live);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 3.0;
    final dotPaint = Paint()..color = const Color(0xFF0F172A);

    for (final s in [...strokes, if (live.isNotEmpty) live]) {
      if (s.isEmpty) continue;
      if (s.length == 1) {
        canvas.drawCircle(s.first, 1.5, dotPaint);
        continue;
      }
      final path = Path()..moveTo(s[0].dx, s[0].dy);
      for (var i = 1; i < s.length; i++) {
        path.lineTo(s[i].dx, s[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_SignaturePadPainter oldDelegate) => true;
}
