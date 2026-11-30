import 'dart:io';
import 'dart:typed_data';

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

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_DetailsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file?.path != widget.file?.path) _load();
  }

  Future<void> _load() async {
    final f = widget.file;
    if (f == null || widget.opts.str('for') == f.path) return;
    try {
      final info = await widget.appState.backend.readMetadata(
        await File(f.path).readAsBytes(),
      );
      widget.onChange((cur) => {...cur, ...info, 'for': f.path});
    } catch (e) {
      widget.onError(e.toString());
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OptionsList(
          key: ValueKey(widget.opts.str('for')),
          defs: _fields,
          opts: widget.opts,
          onChange: (next) => widget.onChange((_) => next),
        ),
        Text('Leave a field empty to clear it.', style: AppType.small(c.sub)),
      ],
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_WatermarkEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file?.path != widget.file?.path) _load();
  }

  Future<void> _load() async {
    final f = widget.file;
    if (f == null) return;
    try {
      final bytes = await File(f.path).readAsBytes();
      final sizes = await widget.appState.backend.pageSizes(bytes);
      final jpg = await widget.appState.backend.renderPageJpeg(bytes, 0, maxWidth: 480);
      if (mounted) {
        setState(() {
          _thumb = jpg;
          _size = sizes.firstOrNull;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final text = winAnsi(widget.opts.str('text')).trim();
    final opacity = widget.opts.numVal('opacity', 0.2).clamp(0.05, 1.0);
    final scale = widget.opts.numVal('scale', 1.0);

    return Column(
      children: [
        Container(
          height: 250,
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: c.sunken,
            borderRadius: BorderRadius.circular(AppRadii.group),
          ),
          child: Center(
            child: _thumb == null
                ? Text(
                    widget.file == null
                        ? 'Choose a PDF to preview the watermark on page 1.'
                        : 'Loading preview…',
                    style: AppType.small(c.sub),
                    textAlign: TextAlign.center,
                  )
                : AspectRatio(
                    aspectRatio: (_size?.$1 ?? 595) / (_size?.$2 ?? 842),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(child: Image.memory(_thumb!, fit: BoxFit.fill)),
                        if (text.isNotEmpty)
                          Opacity(
                            opacity: opacity,
                            child: Transform.rotate(
                              angle: -0.65,
                              child: FittedBox(
                                child: Text(
                                  text,
                                  style: TextStyle(
                                    fontSize: 28 * scale,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF991B1B),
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
        for (var i = 0; i < steps.length; i++) ...[
          Builder(builder: (_) {
            final step = steps[i];
            final t = toolById(step.op);
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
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
                        icon: MdiIcon(Mdi.chevronUp, size: 18, color: i == 0 ? c.faint : c.ink),
                        onPressed: i == 0
                            ? null
                            : () {
                                final copy = [...steps];
                                final item = copy.removeAt(i);
                                copy.insert(i - 1, item);
                                setSteps(copy);
                              },
                      ),
                      IconButton(
                        icon: MdiIcon(
                          Mdi.chevronDown,
                          size: 18,
                          color: i == steps.length - 1 ? c.faint : c.ink,
                        ),
                        onPressed: i == steps.length - 1
                            ? null
                            : () {
                                final copy = [...steps];
                                final item = copy.removeAt(i);
                                copy.insert(i + 1, item);
                                setSteps(copy);
                              },
                      ),
                      IconButton(
                        icon: MdiIcon(Mdi.close, size: 18, color: c.sub),
                        onPressed: () => setSteps(steps.where((s) => s.id != step.id).toList()),
                      ),
                    ],
                  ),
                  if (t != null && t.stepOpts.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    OptionsList(
                      defs: t.stepOpts,
                      opts: step.opts,
                      onChange: (o) => setSteps([
                        for (final s in steps) s.id == step.id ? s.copyWith(opts: o) : s,
                      ]),
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
        Text(
          steps.isEmpty
              ? 'Tap tools below to chain them in order:'
              : 'Add another step:',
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
  int _count = 0;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_OrganizeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file?.path != widget.file?.path) _load();
  }

  Future<void> _load() async {
    final f = widget.file;
    if (f == null) return;
    setState(() {
      _loading = true;
      _thumbs.clear();
    });
    try {
      final bytes = await File(f.path).readAsBytes();
      final count = await widget.appState.backend.pageCount(bytes);
      final existing = (widget.opts['order'] as List?) ?? const [];
      if (existing.isEmpty) {
        widget.onChange((cur) => {
              ...cur,
              'order': [for (var i = 0; i < count; i++) PageOrder(index: i).toJson()],
            });
      }
      if (mounted) setState(() => _count = count);
      for (var i = 0; i < count; i++) {
        final jpg = await widget.appState.backend.renderPageJpeg(bytes, i, maxWidth: 220);
        if (!mounted) return;
        setState(() => _thumbs[i] = jpg);
      }
    } catch (e) {
      widget.onError(e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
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

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Keeping ${order.where((o) => !o.deleted).length} of ${pluralize(_count, 'page')}.',
                style: AppType.small(c.sub),
              ),
            ),
            TapBounce(
              onTap: () => setOrder([for (var i = 0; i < _count; i++) PageOrder(index: i)]),
              child: Text('Reset', style: AppType.label(c.accent)),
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
            return Opacity(
              opacity: o.deleted ? 0.35 : 1.0,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(AppRadii.control),
                  border: Border.all(color: c.lineStrong),
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        color: c.sunken,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            if (thumb != null)
                              RotatedBox(
                                quarterTurns: (o.rot ~/ 90) % 4,
                                child: Image.memory(thumb, fit: BoxFit.contain),
                              )
                            else
                              Text('${o.index + 1}', style: AppType.title(c.faint)),
                            Positioned(
                              left: 4,
                              bottom: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: c.ink,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text('${o.index + 1}', style: AppType.num(c.onInk)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        if (o.deleted)
                          IconButton(
                            icon: MdiIcon(Mdi.restore, size: 18, color: c.ink),
                            onPressed: () => setOrder([
                              for (final x in order)
                                x.index == o.index ? x.copyWith(deleted: false) : x,
                            ]),
                          )
                        else ...[
                          IconButton(
                            icon: MdiIcon(Mdi.chevronLeft, size: 18, color: idx == 0 ? c.faint : c.ink),
                            onPressed: idx == 0
                                ? null
                                : () {
                                    final next = [...order];
                                    final item = next.removeAt(idx);
                                    next.insert(idx - 1, item);
                                    setOrder(next);
                                  },
                          ),
                          IconButton(
                            icon: MdiIcon(Mdi.rotateRight, size: 18, color: c.ink),
                            onPressed: () => setOrder([
                              for (final x in order)
                                x.index == o.index
                                    ? x.copyWith(rot: (x.rot + 90) % 360)
                                    : x,
                            ]),
                          ),
                          IconButton(
                            icon: MdiIcon(Mdi.deleteOutline, size: 18, color: c.accent),
                            onPressed: () => setOrder([
                              for (final x in order)
                                x.index == o.index ? x.copyWith(deleted: true) : x,
                            ]),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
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

  @override
  void initState() {
    super.initState();
    _setup();
  }

  @override
  void didUpdateWidget(_RedactEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file?.path != widget.file?.path) _setup();
  }

  Future<void> _setup() async {
    final f = widget.file;
    if (f == null) return;
    final st = _PageStageController(
      appState: widget.appState,
      file: f,
      refresh: () {
        if (mounted) setState(() {});
      },
    );
    _stage = st;
    try {
      await st.init();
    } catch (e) {
      widget.onError(e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final st = _stage;
    if (widget.file == null || st == null) {
      return Text('Choose a PDF, then drag across anything to black out.', style: AppType.small(c.sub));
    }
    final imgBytes = st.cache[st.index];
    final rawBoxes = (widget.opts['boxes'] as Map?) ?? const {};
    final pageKey = '${st.index}';
    final pageBoxes = ((rawBoxes[pageKey] as List?) ?? const [])
        .map((e) => (e as List).map((n) => (n as num).toDouble()).toList())
        .toList();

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

    return Column(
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
                    aspectRatio: 0.71,
                    child: LayoutBuilder(
                      builder: (_, box) => GestureDetector(
                        onPanStart: (d) => setState(() {
                          _dragStart = d.localPosition;
                          _dragCurrent = d.localPosition;
                        }),
                        onPanUpdate: (d) => setState(() => _dragCurrent = d.localPosition),
                        onPanEnd: (_) {
                          if (_dragStart != null && _dragCurrent != null) {
                            final x1 = (_dragStart!.dx / box.maxWidth).clamp(0.0, 1.0);
                            final y1 = (_dragStart!.dy / box.maxHeight).clamp(0.0, 1.0);
                            final x2 = (_dragCurrent!.dx / box.maxWidth).clamp(0.0, 1.0);
                            final y2 = (_dragCurrent!.dy / box.maxHeight).clamp(0.0, 1.0);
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
                        onTapUp: (d) {
                          final nx = d.localPosition.dx / box.maxWidth;
                          final ny = d.localPosition.dy / box.maxHeight;
                          final hit = pageBoxes.lastIndexWhere(
                            (b) => nx >= b[0] && nx <= b[0] + b[2] && ny >= b[1] && ny <= b[1] + b[3],
                          );
                          if (hit >= 0) {
                            final next = [...pageBoxes]..removeAt(hit);
                            setPageBoxes(next);
                          }
                        },
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.memory(imgBytes, fit: BoxFit.fill),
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
                                left: _dragStart!.dx < _dragCurrent!.dx
                                    ? _dragStart!.dx
                                    : _dragCurrent!.dx,
                                top: _dragStart!.dy < _dragCurrent!.dy
                                    ? _dragStart!.dy
                                    : _dragCurrent!.dy,
                                width: (_dragCurrent!.dx - _dragStart!.dx).abs(),
                                height: (_dragCurrent!.dy - _dragStart!.dy).abs(),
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
              onPressed: st.index > 0 ? () => st.loadPage(st.index - 1) : null,
            ),
            Text('Page ${st.index + 1} of ${st.pageCount}', style: AppType.med(c.ink)),
            IconButton(
              icon: MdiIcon(
                Mdi.chevronRight,
                color: st.index < st.pageCount - 1 ? c.ink : c.faint,
              ),
              onPressed:
                  st.index < st.pageCount - 1 ? () => st.loadPage(st.index + 1) : null,
            ),
            const Spacer(),
            if (pageBoxes.isNotEmpty)
              TextButton(
                onPressed: () => setPageBoxes(pageBoxes.sublist(0, pageBoxes.length - 1)),
                child: Text('Undo', style: AppType.label(c.accent)),
              ),
          ],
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

  @override
  void initState() {
    super.initState();
    _setup();
  }

  @override
  void didUpdateWidget(_CropResizeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file?.path != widget.file?.path) _setup();
  }

  Future<void> _setup() async {
    final f = widget.file;
    if (f == null) return;
    final st = _PageStageController(
      appState: widget.appState,
      file: f,
      refresh: () {
        if (mounted) setState(() {});
      },
    );
    _stage = st;
    try {
      await st.init();
    } catch (e) {
      widget.onError(e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OptionsList(
          defs: cropToolOpts,
          opts: widget.opts,
          onChange: (next) => widget.onChange((_) => next),
        ),
        if (widget.file == null || _stage == null)
          Text('Choose a PDF to crop or resize.', style: AppType.small(c.sub))
        else if (widget.opts.str('mode', 'crop') == 'resize')
          Text(
            'Every page is scaled cleanly to fit the chosen paper size.',
            style: AppType.small(c.sub),
          )
        else ...[
          _buildCropStage(c, _stage!),
        ],
      ],
    );
  }

  Widget _buildCropStage(AppPalette c, _PageStageController st) {
    final imgBytes = st.cache[st.index];
    final boxes = Map<String, Object?>.from((widget.opts['boxes'] as Map?) ?? const {});
    final rect = ((boxes['${st.index}'] as List?) ?? const [0.0, 0.0, 1.0, 1.0])
        .map((e) => (e as num).toDouble())
        .toList();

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

    return Column(
      children: [
        Container(
          height: 360,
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
                    aspectRatio: 0.71,
                    child: LayoutBuilder(
                      builder: (_, box) {
                        final x = rect[0] * box.maxWidth;
                        final y = rect[1] * box.maxHeight;
                        final w = rect[2] * box.maxWidth;
                        final h = rect[3] * box.maxHeight;
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.memory(imgBytes, fit: BoxFit.fill),
                            Positioned(
                              left: x,
                              top: y,
                              width: w,
                              height: h,
                              child: Container(
                                decoration: BoxDecoration(
                                  border: Border.all(color: c.accent, width: 2),
                                  color: c.accent.withValues(alpha: 0.08),
                                ),
                              ),
                            ),
                            _cornerHandle(c, x, y, (dx, dy) {
                              final nx = (rect[0] + dx / box.maxWidth).clamp(0.0, rect[0] + rect[2] - 0.1);
                              final ny = (rect[1] + dy / box.maxHeight).clamp(0.0, rect[1] + rect[3] - 0.1);
                              setBox([nx, ny, rect[0] + rect[2] - nx, rect[1] + rect[3] - ny]);
                            }),
                            _cornerHandle(c, x + w, y + h, (dx, dy) {
                              final nw = (rect[2] + dx / box.maxWidth).clamp(0.1, 1.0 - rect[0]);
                              final nh = (rect[3] + dy / box.maxHeight).clamp(0.1, 1.0 - rect[1]);
                              setBox([rect[0], rect[1], nw, nh]);
                            }),
                          ],
                        );
                      },
                    ),
                  ),
                ),
        ),
        Row(
          children: [
            IconButton(
              icon: MdiIcon(Mdi.chevronLeft, color: st.index > 0 ? c.ink : c.faint),
              onPressed: st.index > 0 ? () => st.loadPage(st.index - 1) : null,
            ),
            Text('Page ${st.index + 1} of ${st.pageCount}', style: AppType.med(c.ink)),
            IconButton(
              icon: MdiIcon(
                Mdi.chevronRight,
                color: st.index < st.pageCount - 1 ? c.ink : c.faint,
              ),
              onPressed:
                  st.index < st.pageCount - 1 ? () => st.loadPage(st.index + 1) : null,
            ),
            const Spacer(),
            TextButton(
              onPressed: () async {
                if (imgBytes == null) return;
                final found = await NativeAndroid.detectAutoCropBitmapBytes(imgBytes) ??
                    autoCropImageMargin(imgBytes);
                if (!mounted) return;
                if (found != null) {
                  setBox(found);
                  setState(() => _note = 'Trimmed margins on page ${st.index + 1}.');
                } else {
                  setState(() => _note = 'Nothing to trim on this page.');
                }
              },
              child: Text('Auto crop', style: AppType.label(c.accent)),
            ),
            if (boxes.containsKey('${st.index}'))
              TextButton(
                onPressed: () => setBox(null),
                child: Text('Reset', style: AppType.label(c.sub)),
              ),
          ],
        ),
        if (_note.isNotEmpty) Text(_note, style: AppType.small(c.sub)),
      ],
    );
  }

  Widget _cornerHandle(
    AppPalette c,
    double left,
    double top,
    void Function(double dx, double dy) onDelta,
  ) {
    return Positioned(
      left: left - 14,
      top: top - 14,
      child: GestureDetector(
        onPanUpdate: (d) => onDelta(d.delta.dx, d.delta.dy),
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          child: Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: c.accent, width: 2.5),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Fill & Sign Editor ───────────────────────────────────────────────────────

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

  @override
  void initState() {
    super.initState();
    _setup();
  }

  @override
  void didUpdateWidget(_FillSignEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file?.path != widget.file?.path) _setup();
  }

  Future<void> _setup() async {
    final f = widget.file;
    if (f == null) return;
    final st = _PageStageController(
      appState: widget.appState,
      file: f,
      refresh: () {
        if (mounted) setState(() {});
      },
    );
    _stage = st;
    try {
      await st.init();
    } catch (e) {
      widget.onError(e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final st = _stage;
    if (widget.file == null || st == null) {
      return Text('Choose a PDF to type text or place a signature.', style: AppType.small(c.sub));
    }
    final imgBytes = st.cache[st.index];
    final items = ((widget.opts['items'] as List?) ?? const [])
        .map((e) => SignItem.fromJson((e as Map).cast<String, Object?>()))
        .toList();

    void setItems(List<SignItem> next) {
      widget.onChange((cur) => {...cur, 'items': next.map((x) => x.toJson()).toList()});
    }

    return Column(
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
                    aspectRatio: 0.71,
                    child: LayoutBuilder(
                      builder: (_, box) => Stack(
                        fit: StackFit.expand,
                        children: [
                          GestureDetector(
                            onTap: () => setState(() => _selected = -1),
                            child: Image.memory(imgBytes, fit: BoxFit.fill),
                          ),
                          for (var i = 0; i < items.length; i++)
                            if (items[i].page == st.index)
                              Positioned(
                                left: items[i].x * box.maxWidth,
                                top: items[i].y * box.maxHeight,
                                child: GestureDetector(
                                  onTap: () => setState(() => _selected = i),
                                  onPanUpdate: (d) {
                                    final next = [...items];
                                    next[i] = items[i].copyWith(
                                      x: (items[i].x + d.delta.dx / box.maxWidth).clamp(0.0, 0.9),
                                      y: (items[i].y + d.delta.dy / box.maxHeight).clamp(0.0, 0.9),
                                    );
                                    setItems(next);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: _selected == i ? c.accent : Colors.transparent,
                                      ),
                                    ),
                                    child: items[i].kind == 'image'
                                        ? SizedBox(
                                            width: items[i].w * box.maxWidth,
                                            height: items[i].h * box.maxHeight,
                                            child: File(items[i].path).existsSync()
                                                ? Image.file(File(items[i].path), fit: BoxFit.contain)
                                                : const SizedBox(),
                                          )
                                        : Text(
                                            items[i].text,
                                            style: TextStyle(
                                              fontSize: items[i].size * box.maxHeight,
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
              onPressed: st.index > 0 ? () => st.loadPage(st.index - 1) : null,
            ),
            Text('Page ${st.index + 1} of ${st.pageCount}', style: AppType.med(c.ink)),
            IconButton(
              icon: MdiIcon(
                Mdi.chevronRight,
                color: st.index < st.pageCount - 1 ? c.ink : c.faint,
              ),
              onPressed:
                  st.index < st.pageCount - 1 ? () => st.loadPage(st.index + 1) : null,
            ),
            const Spacer(),
            if (_selected >= 0 && _selected < items.length)
              IconButton(
                icon: MdiIcon(Mdi.deleteOutline, color: c.accent),
                onPressed: () {
                  final next = [...items]..removeAt(_selected);
                  setState(() => _selected = -1);
                  setItems(next);
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: AppBtn(
                'Add text',
                icon: Mdi.formatText,
                kind: BtnKind.secondary,
                height: 44,
                onTap: () async {
                  final typed = await showPromptDialog(
                    context,
                    title: 'Add text',
                    placeholder: 'Type text for page ${st.index + 1}',
                    submitLabel: 'Add',
                  );
                  if (typed == null || winAnsi(typed).trim().isEmpty) return;
                  setItems([
                    ...items,
                    SignItem(
                      page: st.index,
                      kind: 'text',
                      x: 0.12,
                      y: 0.15,
                      size: 0.032,
                      text: winAnsi(typed).trim(),
                    ),
                  ]);
                  setState(() => _selected = items.length);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppBtn(
                'Signature / Image',
                icon: Mdi.imageOutline,
                kind: BtnKind.secondary,
                height: 44,
                onTap: () async {
                  final pics = await PlatformFiles.pickImages(multi: false);
                  if (pics.isEmpty) return;
                  final dir = Directory(
                    p.join(widget.appState.storage.baseDir.path, 'sign-images'),
                  )..createSync(recursive: true);
                  final copy = File(p.join(dir.path, '${uid()}${p.extension(pics.first.path)}'));
                  await File(pics.first.path).copy(copy.path);
                  setItems([
                    ...items,
                    SignItem(
                      page: st.index,
                      kind: 'image',
                      x: 0.15,
                      y: 0.2,
                      w: 0.34,
                      h: 0.14,
                      path: copy.path,
                    ),
                  ]);
                  setState(() => _selected = items.length);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}
