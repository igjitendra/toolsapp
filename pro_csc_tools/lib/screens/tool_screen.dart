import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';
import 'files_screen.dart';
import 'page_editors.dart';

class ToolScreen extends StatefulWidget {
  final AppState appState;
  final String toolId;
  final bool resume;
  final void Function(String path, String name) onOpenViewer;
  final VoidCallback onOpenFiles;

  const ToolScreen({
    super.key,
    required this.appState,
    required this.toolId,
    this.resume = false,
    required this.onOpenViewer,
    required this.onOpenFiles,
  });

  @override
  State<ToolScreen> createState() => _ToolScreenState();
}

class _ToolScreenState extends State<ToolScreen> {
  late final ToolDef? _tool;
  List<PickedFile> _files = [];
  OptsMap _opts = {};
  String _busy = ''; // '' | 'run' | 'preview'
  String _error = '';
  List<SavedFile> _results = [];

  static const _editorIds = {
    'organize',
    'workflow',
    'watermark',
    'redact',
    'crop',
    'fillSign',
    'metadata',
  };

  @override
  void initState() {
    super.initState();
    _tool = toolById(widget.toolId);
    final draft = widget.appState.currentDraft;
    if (widget.resume && draft != null && draft.tool == widget.toolId) {
      _files = [...draft.files];
      _opts = Map<String, Object?>.from(draft.opts);
    } else if (_tool != null) {
      _opts = defaultOpts(_tool.opts);
    }
  }

  void _autosaveDraft() {
    final t = _tool;
    if (t == null) return;
    if (_files.isNotEmpty && _results.isEmpty) {
      final kept = Map<String, Object?>.from(_opts);
      if (kept.containsKey('password')) kept['password'] = '';
      widget.appState.setDraft(
        ToolDraft(tool: t.id, files: _files, opts: kept),
      );
    } else {
      widget.appState.setDraft(null);
    }
  }

  Future<void> _pickFromDevice() async {
    final t = _tool;
    if (t == null) return;
    if (t.input == ToolInputKind.images) {
      final imgs = await PlatformFiles.pickImages(multi: true);
      if (imgs.isNotEmpty) {
        setState(() {
          _files = [..._files, ...imgs];
          _results = [];
          _error = '';
        });
        _autosaveDraft();
      }
      return;
    }

    final multi = t.input == ToolInputKind.pdfs;
    final picked = await PlatformFiles.pickPdfs(multi: multi);
    await _addPickedPdfs(picked, multi: multi);
  }

  Future<void> _pickFromAppFiles() async {
    final t = _tool;
    if (t == null) return;
    final multi = t.input == ToolInputKind.pdfs;
    final picked = await showAppFilesPicker(context, widget.appState, multi: multi);
    await _addPickedPdfs(picked, multi: multi);
  }

  Future<void> _addPickedPdfs(List<PickedFile> picked, {required bool multi}) async {
    if (picked.isEmpty) return;
    final ok = <PickedFile>[];
    for (final f in (multi ? picked : [picked.first])) {
      final bytes = await File(f.path).readAsBytes();
      if (await widget.appState.backend.isEncrypted(bytes)) {
        if (!mounted) return;
        final pw = await showPromptDialog(
          context,
          title: 'Password-protected PDF',
          subtitle: 'Enter the password for "${stemName(f.name)}" to use it here.',
          placeholder: 'Password',
          submitLabel: 'Unlock',
          obscure: true,
        );
        if (pw == null || pw.isEmpty) continue;
        final unlocked = await widget.appState.backend.unlockPdf(bytes, pw);
        if (unlocked == null) {
          setState(() => _error = 'That password did not open "${f.name}".');
          continue;
        }
        final temp = File(
          p.join(
            widget.appState.storage.cacheDir.path,
            'unlocked-${DateTime.now().millisecondsSinceEpoch}-${cleanFileName(f.name)}',
          ),
        )..writeAsBytesSync(unlocked);
        ok.add(PickedFile(name: f.name, path: temp.path, size: unlocked.length));
      } else {
        ok.add(f);
      }
    }
    if (ok.isEmpty) return;
    setState(() {
      _files = multi ? [..._files, ...ok] : ok;
      _results = [];
      _error = '';
    });
    _autosaveDraft();
  }

  Future<void> _execute(String mode) async {
    final t = _tool;
    if (t == null || _busy.isNotEmpty) return;
    setState(() {
      _busy = mode;
      _error = '';
      _results = [];
    });

    try {
      final inputs = [
        for (final f in _files) NamedBytes(f.name, await File(f.path).readAsBytes()),
      ];
      final runOpts = Map<String, Object?>.from(_opts);
      if (t.id == 'fillSign') {
        final rawItems = (runOpts['items'] as List?) ?? const [];
        final resolved = <String, Uint8List>{};
        for (final e in rawItems) {
          final m = (e as Map).cast<String, Object?>();
          if (m['kind'] == 'image') {
            final imgPath = (m['uri'] as String?) ?? '';
            if (imgPath.isNotEmpty && File(imgPath).existsSync()) {
              resolved[imgPath] = await File(imgPath).readAsBytes();
            }
          }
        }
        runOpts['_resolvedImages'] = resolved;
      }

      final outs = await t.run(widget.appState.backend, inputs, runOpts);
      final base = stripPdfExt(_files.first.name);
      String nameOf(ToolOutput o) => o.fullName
          ? o.name
          : (o.name.isNotEmpty ? '$base-${o.name}' : base);

      if (mode == 'preview') {
        final first = outs.first;
        final previewFile = widget.appState.storage.saveTempPreview(
          '${nameOf(first)} (preview).${first.ext}',
          first.bytes,
        );
        if (mounted) {
          widget.onOpenViewer(previewFile.path, '${nameOf(first)}.${first.ext}');
        }
      } else {
        final suggested = outs.length == 1 ? nameOf(outs.first) : base;
        if (!mounted) return;
        final typed = await showPromptDialog(
          context,
          title: 'Save as',
          initial: suggested,
          subtitle: outs.length > 1
              ? 'Each of the ${outs.length} files starts with this name.'
              : 'Saved in Files.',
          placeholder: 'File name',
          submitLabel: 'Save',
          cancelLabel: 'Discard',
        );
        if (typed != null) {
          final cleanBase = typed
              .trim()
              .replaceAll(RegExp(r'\.(pdf|zip|docx|txt|md|jpg|png)$', caseSensitive: false), '');
          final finalBase = cleanBase.isEmpty ? suggested : cleanBase;
          final saved = <SavedFile>[];
          for (final o in outs) {
            final outName = outs.length == 1
                ? finalBase
                : (o.fullName
                    ? o.name
                    : (o.name.isNotEmpty ? '$finalBase-${o.name}' : finalBase));
            saved.add(
              widget.appState.storage.saveBytes(outName, o.ext, o.bytes),
            );
          }
          setState(() => _results = saved);
          _autosaveDraft();
        }
      }
    } on UserError catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _tool;
    final c = PaletteScope.of(context);
    if (t == null) {
      return Scaffold(
        backgroundColor: c.bg,
        body: Center(child: Text('Tool not found', style: AppType.body(c.sub))),
      );
    }

    final multi = t.input == ToolInputKind.pdfs || t.input == ToolInputKind.images;
    final minReq = t.minInputs ?? (t.input == ToolInputKind.pdfs ? 2 : 1);
    final ready = _files.length >= minReq;
    final pinned = widget.appState.pinnedIds.contains(t.id);
    final hasEditor = _editorIds.contains(t.id);

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 48),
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
                        ToolArtTile(t.id, size: 60, bg: BrandColors.cool),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            t.title,
                            style: AppType.title(Colors.white).copyWith(fontSize: 22),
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
                          onPressed: () => widget.appState.togglePin(t.id),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      t.desc,
                      style: AppType.body(BrandColors.cool.withValues(alpha: 0.92)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            _stepHeader(c, 1, t.input == ToolInputKind.images ? 'Choose images' : (multi ? 'Choose PDFs' : 'Choose a PDF')),
            const SizedBox(height: 10),
            if (_files.isEmpty)
              Row(
                children: [
                  Expanded(
                    child: _pickerCard(
                      c,
                      t.input == ToolInputKind.images ? 'Pick Photos' : 'Device Storage',
                      t.input == ToolInputKind.images ? 'JPG, PNG, WebP' : 'Downloads, Drive, Files',
                      t.input == ToolInputKind.images ? Mdi.imageMultipleOutline : Mdi.fileDocumentOutline,
                      BrandColors.cool,
                      BrandColors.crimson,
                      _pickFromDevice,
                    ),
                  ),
                  if (t.input != ToolInputKind.images) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: _pickerCard(
                        c,
                        'App Files',
                        'Saved in ProCscTools',
                        Mdi.folderOutline,
                        c.accentSoft,
                        c.accent,
                        _pickFromAppFiles,
                      ),
                    ),
                  ],
                ],
              )
            else ...[
              GroupCard(
                children: [
                  for (var i = 0; i < _files.length; i++)
                    ListRow(
                      title: _files[i].name,
                      subtitle: formatSize(_files[i].size),
                      leading: t.input == ToolInputKind.images
                          ? const DocGlyph(DocKind.jpg)
                          : const DocGlyph(DocKind.pdf),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (multi && _files.length > 1) ...[
                            IconButton(
                              icon: MdiIcon(
                                Mdi.chevronUp,
                                size: 20,
                                color: i == 0 ? c.faint : c.ink,
                              ),
                              onPressed: i == 0
                                  ? null
                                  : () => setState(() {
                                        final item = _files.removeAt(i);
                                        _files.insert(i - 1, item);
                                      }),
                            ),
                            IconButton(
                              icon: MdiIcon(
                                Mdi.chevronDown,
                                size: 20,
                                color: i == _files.length - 1 ? c.faint : c.ink,
                              ),
                              onPressed: i == _files.length - 1
                                  ? null
                                  : () => setState(() {
                                        final item = _files.removeAt(i);
                                        _files.insert(i + 1, item);
                                      }),
                            ),
                          ],
                          IconButton(
                            icon: MdiIcon(Mdi.close, size: 18, color: c.sub),
                            onPressed: () {
                              setState(() {
                                _files.removeAt(i);
                                _results = [];
                              });
                              _autosaveDraft();
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (multi) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AppBtn(
                        'Add from device',
                        icon: Mdi.plus,
                        kind: BtnKind.secondary,
                        height: 44,
                        onTap: _pickFromDevice,
                      ),
                    ),
                    if (t.input != ToolInputKind.images) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppBtn(
                          'App Files',
                          icon: Mdi.folderOutline,
                          kind: BtnKind.secondary,
                          height: 44,
                          onTap: _pickFromAppFiles,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
            if (hasEditor || t.opts.isNotEmpty) ...[
              const SizedBox(height: 22),
              _stepHeader(c, 2, 'Options'),
              const SizedBox(height: 10),
              if (hasEditor)
                ToolEditorHost(
                  toolId: t.id,
                  appState: widget.appState,
                  file: _files.firstOrNull,
                  opts: _opts,
                  onChange: (fn) {
                    setState(() => _opts = fn(_opts));
                    _autosaveDraft();
                  },
                  onError: (msg) => setState(() => _error = msg),
                )
              else
                OptionsList(
                  defs: t.opts,
                  opts: _opts,
                  onChange: (next) {
                    setState(() => _opts = next);
                    _autosaveDraft();
                  },
                ),
            ],
            const SizedBox(height: 24),
            AppBtn(
              _busy == 'run' ? '${t.doing}…' : t.cta,
              kind: BtnKind.accent,
              busy: _busy == 'run',
              enabled: ready && _busy != 'preview',
              onTap: () => _execute('run'),
            ),
            if (!t.noPreview) ...[
              const SizedBox(height: 10),
              AppBtn(
                _busy == 'preview' ? 'Preparing preview…' : 'Preview result',
                icon: Mdi.eyeOutline,
                kind: BtnKind.secondary,
                busy: _busy == 'preview',
                enabled: ready && _busy != 'run',
                onTap: () => _execute('preview'),
              ),
            ],
            if (_error.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(AppRadii.control),
                ),
                child: Row(
                  children: [
                    MdiIcon(Mdi.alertCircleOutline, size: 18, color: c.accent),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_error, style: AppType.small(c.accentInk))),
                  ],
                ),
              ),
            ],
            if (_results.isNotEmpty) ...[
              GroupLabel(
                _results.length > 1 ? '${_results.length} files saved' : 'Saved',
                actionLabel: 'Open Files',
                onAction: () {
                  Navigator.of(context).pop();
                  widget.onOpenFiles();
                },
              ),
              GroupCard(
                children: [
                  for (final r in _results)
                    ListRow(
                      title: stemName(r.name),
                      subtitle: formatSize(r.size),
                      leading: DocGlyph(docKindOf(r.name)),
                      onTap: () {
                        if (r.name.toLowerCase().endsWith('.pdf')) {
                          widget.onOpenViewer(r.path, r.name);
                        } else {
                          PlatformFiles.openExternally(r.path);
                        }
                      },
                      trailing: IconButton(
                        icon: MdiIcon(Mdi.shareVariantOutline, size: 18, color: c.ink),
                        onPressed: () => PlatformFiles.shareFile(r.path, title: r.name),
                      ),
                    ),
                ],
              ),
              if (_results.length > 1) ...[
                const SizedBox(height: 10),
                AppBtn(
                  'Share all as one ZIP',
                  icon: Mdi.folderZipOutline,
                  kind: BtnKind.secondary,
                  onTap: () async {
                    final bytes = zipNamedFiles([
                      for (final r in _results)
                        NamedBytes(r.name, await File(r.path).readAsBytes()),
                    ]);
                    final z = widget.appState.storage.saveBytes(
                      '${stripPdfExt(_files.first.name)}-all',
                      'zip',
                      bytes,
                    );
                    await PlatformFiles.shareFile(z.path, title: z.name);
                  },
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _stepHeader(AppPalette c, int step, String title) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.ink, shape: BoxShape.circle),
          child: Text('$step', style: AppType.label(c.onInk).copyWith(fontSize: 12)),
        ),
        const SizedBox(width: 8),
        Text(title, style: AppType.bold(c.ink).copyWith(fontSize: 16)),
      ],
    );
  }

  Widget _pickerCard(
    AppPalette c,
    String title,
    String sub,
    int glyph,
    Color tileBg,
    Color tileFg,
    VoidCallback onTap,
  ) {
    return TapBounce(
      scaleTo: 0.96,
      borderRadius: BorderRadius.circular(AppRadii.group),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadii.group),
          border: Border.all(color: c.lineStrong, width: 1.2),
        ),
        child: Column(
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tileBg,
                borderRadius: BorderRadius.circular(AppRadii.control),
              ),
              child: MdiIcon(glyph, size: 26, color: tileFg),
            ),
            const SizedBox(height: 8),
            Text(title, style: AppType.bold(c.ink), textAlign: TextAlign.center),
            const SizedBox(height: 2),
            Text(sub, style: AppType.small(c.sub), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class OptionsList extends StatelessWidget {
  final List<OptDef> defs;
  final OptsMap opts;
  final ValueChanged<OptsMap> onChange;

  const OptionsList({
    super.key,
    required this.defs,
    required this.opts,
    required this.onChange,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final def in defs)
          if (def.visible == null || def.visible!(opts)) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(def.label, style: AppType.med(c.sub)),
            ),
            switch (def) {
              SegOpt(:final key, :final choices, :final defaultValue) => Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final ch in choices) ...[
                          FilterChipPill(
                            ch.$2,
                            opts.str(key, defaultValue) == ch.$1,
                            onTap: () => onChange({...opts, key: ch.$1}),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                ),
              ToggleOpt(:final key, :final defaultValue) => Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: GroupCard(
                    children: [
                      ListRow(
                        title: def.label,
                        onTap: () =>
                            onChange({...opts, key: !opts.flag(key, defaultValue)}),
                        trailing: Switch(
                          value: opts.flag(key, defaultValue),
                          activeThumbColor: c.accent,
                          onChanged: (v) => onChange({...opts, key: v}),
                        ),
                      ),
                    ],
                  ),
                ),
              TextOpt(:final key, :final placeholder, :final fieldKind, :final stripPattern) =>
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: TextFormField(
                    initialValue: opts.str(key),
                    obscureText: fieldKind == FieldKind.password,
                    keyboardType: switch (fieldKind) {
                      FieldKind.decimal =>
                        const TextInputType.numberWithOptions(decimal: true),
                      FieldKind.integer => TextInputType.number,
                      _ => TextInputType.text,
                    },
                    style: AppType.body(c.ink),
                    decoration: InputDecoration(
                      hintText: placeholder,
                      filled: true,
                      fillColor: c.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadii.control),
                        borderSide: BorderSide(color: c.lineStrong),
                      ),
                    ),
                    onChanged: (v) {
                      final cleaned = stripPattern != null ? v.replaceAll(stripPattern, '') : v;
                      onChange({...opts, key: cleaned});
                    },
                  ),
                ),
            },
          ],
      ],
    );
  }
}
