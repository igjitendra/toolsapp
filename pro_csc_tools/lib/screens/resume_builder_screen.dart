import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

// Top-level isolate launcher prevents capturing `State` / `BuildContext` in AOT builds.
Future<Uint8List> _isolateBuildResumePdf(ResumeDocument doc) =>
    Isolate.run(() => buildResumePdfBytes(doc));

class ResumeBuilderScreen extends StatefulWidget {
  final AppState appState;
  final void Function(String path, String name) onOpenViewer;
  final VoidCallback onOpenFiles;

  const ResumeBuilderScreen({
    super.key,
    required this.appState,
    required this.onOpenViewer,
    required this.onOpenFiles,
  });

  @override
  State<ResumeBuilderScreen> createState() => _ResumeBuilderScreenState();
}

class _ResumeBuilderScreenState extends State<ResumeBuilderScreen> {
  int _tab = 0; // 0 = Content, 1 = Style, 2 = A4 Preview
  late ResumeDocument _doc;
  final Set<String> _expandedIds = {'sec1', 'sec3'};
  bool _busy = false;
  String? _savedPdfPath;
  String? _savedPdfName;

  static const _accentSwatches = <(String name, int rgb)>[
    ('Crimson', 0xFFB91C1C),
    ('Forest Green', 0xFF166534),
    ('Navy', 0xFF1E3A8A),
    ('Charcoal', 0xFF0F172A),
    ('Maroon', 0xFF881337),
    ('Indigo', 0xFF312E81),
  ];

  Directory get _resumesDraftDir {
    final d = Directory(p.join(widget.appState.storage.baseDir.path, 'resumes'));
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  Directory get _resumesPdfFolder {
    final d = Directory(p.join(widget.appState.storage.rootFolder.path, 'CSC Resumes'));
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  @override
  void initState() {
    super.initState();
    final drafts = listResumeDrafts(_resumesDraftDir);
    _doc = drafts.isNotEmpty ? drafts.first : defaultResumeDocument();
  }

  void _mutateDoc(ResumeDocument next) {
    setState(() {
      _doc = next.copyWith(updatedAt: DateTime.now().millisecondsSinceEpoch);
      _savedPdfPath = null;
      _savedPdfName = null;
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

  Future<void> _pickPhoto(String source) async {
    try {
      Uint8List? bytes;
      if (source == 'camera') {
        final x = await ImagePicker().pickImage(
          source: ImageSource.camera,
          imageQuality: 92,
        );
        if (x == null) return;
        bytes = await x.readAsBytes();
      } else {
        final picked = source == 'gallery'
            ? await PlatformFiles.pickImages(multi: false)
            : await PlatformFiles.pickImageFiles(multi: false);
        if (picked.isEmpty) return;
        bytes = await File(picked.first.path).readAsBytes();
      }
      if (bytes.isEmpty || !mounted) return;
      _mutateDoc(_doc.copyWith(photoBytes: bytes));
    } catch (e) {
      if (mounted) _toast('Could not load photo: $e', error: true);
    }
  }

  Future<void> _drawSignature() async {
    final png = await showDialog<Uint8List>(
      context: context,
      builder: (_) => const _ResumeSignPadDialog(),
    );
    if (png == null || png.isEmpty || !mounted) return;
    _mutateDoc(_doc.copyWith(signatureBytes: png));
  }

  void _moveSection(int idx, int delta) {
    final nextIdx = idx + delta;
    if (nextIdx < 0 || nextIdx >= _doc.sections.length) return;
    final list = List.of(_doc.sections);
    final item = list.removeAt(idx);
    list.insert(nextIdx, item);
    _mutateDoc(_doc.copyWith(sections: list));
  }

  Future<void> _addCustomSection() async {
    final name = await showPromptDialog(
      context,
      title: 'Add New Resume Section',
      placeholder: 'e.g. Projects / Achievements / Hobbies',
      submitLabel: 'Add Section',
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    final now = DateTime.now().microsecondsSinceEpoch;
    final newSec = ResumeSection(
      id: 'sec_$now',
      name: name.trim(),
      kind: ResumeSectionKind.customFields,
      fields: [
        ResumeField(id: 'f_$now', label: 'Highlight', value: ''),
      ],
    );
    _expandedIds.add(newSec.id);
    _mutateDoc(_doc.copyWith(sections: [..._doc.sections, newSec]));
  }

  void _updateField(String secId, String fieldId, {String? label, String? value}) {
    final secs = _doc.sections.map((s) {
      if (s.id != secId) return s;
      return s.copyWith(
        fields: s.fields.map((f) {
          if (f.id != fieldId) return f;
          return f.copyWith(label: label, value: value);
        }).toList(),
      );
    }).toList();
    _mutateDoc(_doc.copyWith(sections: secs));
  }

  void _addField(String secId) {
    final now = DateTime.now().microsecondsSinceEpoch;
    final secs = _doc.sections.map((s) {
      if (s.id != secId) return s;
      return s.copyWith(
        fields: [
          ...s.fields,
          ResumeField(id: 'f_$now', label: 'Item', value: ''),
        ],
      );
    }).toList();
    _mutateDoc(_doc.copyWith(sections: secs));
  }

  void _removeField(String secId, String fieldId) {
    final secs = _doc.sections.map((s) {
      if (s.id != secId) return s;
      return s.copyWith(
        fields: s.fields.where((f) => f.id != fieldId).toList(),
      );
    }).toList();
    _mutateDoc(_doc.copyWith(sections: secs));
  }

  Future<void> _saveCurrentDraft({bool promptName = false}) async {
    var name = _doc.draftName;
    if (promptName) {
      final res = await showPromptDialog(
        context,
        title: 'Save Customer Draft',
        initial: name,
        placeholder: 'e.g. Rajesh Kumar CV',
        submitLabel: 'Save Draft',
      );
      if (res == null || res.trim().isEmpty) return;
      name = res.trim();
    }
    final updated = _doc.copyWith(
      draftName: name,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    saveResumeDraft(_resumesDraftDir, updated);
    setState(() => _doc = updated);
    if (mounted) _toast('Draft "${updated.draftName}" saved offline');
  }

  Future<void> _openDraftsSheet() async {
    final drafts = listResumeDrafts(_resumesDraftDir);
    if (!mounted) return;
    final c = PaletteScope.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.card)),
      ),
      builder: (sCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Saved Resume Drafts',
                        style: AppType.title(c.ink).copyWith(fontSize: 19)),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(sCtx);
                      final fresh = defaultResumeDocument();
                      _mutateDoc(fresh);
                    },
                    child: Text('+ New Blank', style: AppType.label(c.accent)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (drafts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    'No saved customer drafts yet. Tap "Save Draft" to store a resume.',
                    style: AppType.small(c.sub),
                    textAlign: TextAlign.center,
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: SingleChildScrollView(
                    child: GroupCard(
                      children: [
                        for (final d in drafts)
                          ListRow(
                            title: d.draftName,
                            subtitle: erpShortDateTime(d.updatedAt),
                            trailing: IconButton(
                              icon: MdiIcon(Mdi.trashCanOutline, size: 18, color: c.sub),
                              onPressed: () {
                                deleteResumeDraft(_resumesDraftDir, d.id);
                                Navigator.pop(sCtx);
                                _openDraftsSheet();
                              },
                            ),
                            onTap: () {
                              Navigator.pop(sCtx);
                              setState(() {
                                _doc = d;
                                _savedPdfPath = null;
                                _savedPdfName = null;
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _resetAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) {
        final c = PaletteScope.of(dCtx);
        return AlertDialog(
          backgroundColor: c.surface,
          title: Text('Reset Resume?', style: AppType.title(c.ink).copyWith(fontSize: 18)),
          content: Text(
            'Restores default template sections and clears current photo/signature.',
            style: AppType.small(c.sub),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, false),
              child: Text('Cancel', style: AppType.label(c.sub)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dCtx, true),
              child: Text('Reset', style: AppType.label(c.accent)),
            ),
          ],
        );
      },
    );
    if (ok == true && mounted) {
      _mutateDoc(defaultResumeDocument(id: _doc.id));
    }
  }

  Future<void> _exportPdf({bool shareAfter = false}) async {
    setState(() => _busy = true);
    try {
      saveResumeDraft(_resumesDraftDir, _doc);
      final bytes = await _isolateBuildResumePdf(_doc);
      final baseTitle = _doc.sections
          .expand((s) => s.fields)
          .firstWhere(
            (f) => f.label.toLowerCase().contains('name') && f.value.trim().isNotEmpty,
            orElse: () => const ResumeField(id: '', label: '', value: 'Resume'),
          )
          .value
          .trim();
      final outFile = widget.appState.storage.freeFile(
        '${cleanFileName(baseTitle).isEmpty ? 'Resume' : cleanFileName(baseTitle)}_CV',
        'pdf',
        _resumesPdfFolder,
      );
      await outFile.writeAsBytes(bytes, flush: true);
      widget.appState.storage.notifyChanged();
      final fileName = p.basename(outFile.path);

      if (!mounted) return;
      setState(() {
        _savedPdfPath = outFile.path;
        _savedPdfName = fileName;
      });

      if (shareAfter) {
        await PlatformFiles.shareFile(outFile.path, title: fileName);
      } else {
        widget.onOpenViewer(outFile.path, fileName);
      }
    } catch (e) {
      if (mounted) _toast('PDF generation failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final wide = MediaQuery.of(context).size.width >= 820;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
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
                        Text('Resume & CV Builder',
                            style: AppType.bold(c.ink).copyWith(fontSize: 17)),
                        Text(
                          '${_doc.sections.length} sections • A4 Vector PDF',
                          style: AppType.small(c.sub).copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _openDraftsSheet,
                    child: Text('Drafts', style: AppType.label(c.accent)),
                  ),
                  IconButton(
                    tooltip: 'Reset template',
                    icon: MdiIcon(Mdi.restore, size: 20, color: c.sub),
                    onPressed: _resetAll,
                  ),
                ],
              ),
            ),

            if (!wide)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: SegmentedPill<int>(
                  items: const [
                    (0, '1. Content'),
                    (1, '2. Style'),
                    (2, '3. A4 Preview'),
                  ],
                  value: _tab,
                  onChanged: (i) => setState(() => _tab = i),
                ),
              ),

            Expanded(
              child: wide
                  ? Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                                child: SegmentedPill<int>(
                                  items: const [(0, 'Content'), (1, 'Style & Fonts')],
                                  value: _tab == 2 ? 0 : _tab,
                                  onChanged: (i) => setState(() => _tab = i),
                                ),
                              ),
                              Expanded(
                                child: ListView(
                                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                                  children: [
                                    if (_tab == 1) _buildStyleTab(c) else _buildContentTab(c),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(width: 0.7, color: c.line),
                        Expanded(
                          flex: 6,
                          child: ListView(
                            padding: const EdgeInsets.all(16),
                            children: [_buildPreviewSheet(c)],
                          ),
                        ),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      children: [
                        if (_tab == 0) _buildContentTab(c),
                        if (_tab == 1) _buildStyleTab(c),
                        if (_tab == 2) _buildPreviewSheet(c),
                      ],
                    ),
            ),

            // Sticky Bottom Bar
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
                      'Save Draft',
                      icon: Mdi.contentSaveOutline,
                      kind: BtnKind.secondary,
                      onTap: () => _saveCurrentDraft(promptName: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppBtn(
                      'A4 PDF',
                      icon: Mdi.filePdfBox,
                      kind: BtnKind.accent,
                      busy: _busy,
                      onTap: () => _exportPdf(shareAfter: false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Share PDF',
                    icon: MdiIcon(Mdi.shareVariantOutline, color: c.accent),
                    onPressed: _busy ? null : () => _exportPdf(shareAfter: true),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContentTab(AppPalette c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupLabel('Passport Photo & Drawn Signature', first: true),
        GroupCard(
          children: [
            ListRow(
              leading: _doc.photoBytes == null
                  ? Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: c.accentSoft,
                        borderRadius: BorderRadius.circular(AppRadii.tile),
                      ),
                      child: MdiIcon(Mdi.imageOutline, color: c.accent),
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadii.tile),
                      child: Image.memory(_doc.photoBytes!, width: 44, height: 44, fit: BoxFit.cover),
                    ),
              title: _doc.photoBytes == null ? 'Passport Photo (Optional)' : 'Photo Attached',
              subtitle: 'Appears top-right on your resume',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: () => _pickPhoto('gallery'),
                    child: Text('Pick', style: AppType.label(c.accent)),
                  ),
                  if (_doc.photoBytes != null)
                    IconButton(
                      icon: MdiIcon(Mdi.close, size: 18, color: c.sub),
                      onPressed: () => _mutateDoc(_doc.copyWith(clearPhoto: true)),
                    ),
                ],
              ),
            ),
            ListRow(
              leading: _doc.signatureBytes == null
                  ? Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: c.accentSoft,
                        borderRadius: BorderRadius.circular(AppRadii.tile),
                      ),
                      child: MdiIcon(Mdi.drawPen, color: c.accent),
                    )
                  : Container(
                      width: 44,
                      height: 44,
                      color: Colors.white,
                      child: Image.memory(_doc.signatureBytes!, fit: BoxFit.contain),
                    ),
              title: _doc.signatureBytes == null ? 'Drawn Signature (Optional)' : 'Signature Ready',
              subtitle: 'Stamps cleanly above Signature name',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: _drawSignature,
                    child: Text('Draw', style: AppType.label(c.accent)),
                  ),
                  if (_doc.signatureBytes != null)
                    IconButton(
                      icon: MdiIcon(Mdi.close, size: 18, color: c.sub),
                      onPressed: () => _mutateDoc(_doc.copyWith(clearSignature: true)),
                    ),
                ],
              ),
            ),
          ],
        ),

        GroupLabel(
          'Resume Sections (${_doc.sections.length})',
          actionLabel: '+ Add Section',
          onAction: _addCustomSection,
        ),

        for (var i = 0; i < _doc.sections.length; i++) ...[
          _buildSectionAccordion(c, _doc.sections[i], i),
          const SizedBox(height: 10),
        ],

        AppBtn(
          '+ Add New Custom Section',
          icon: Mdi.plus,
          kind: BtnKind.secondary,
          onTap: _addCustomSection,
        ),
      ],
    );
  }

  Widget _buildSectionAccordion(AppPalette c, ResumeSection sec, int idx) {
    final open = _expandedIds.contains(sec.id);
    return GroupCard(
      children: [
        TapBounce(
          onTap: () => setState(() {
            if (open) {
              _expandedIds.remove(sec.id);
            } else {
              _expandedIds.add(sec.id);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            child: Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text('${idx + 1}', style: AppType.label(c.accentInk).copyWith(fontSize: 11)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    sec.name,
                    style: AppType.bold(c.ink),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  icon: MdiIcon(Mdi.chevronUp, size: 18, color: idx == 0 ? c.faint : c.sub),
                  onPressed: idx == 0 ? null : () => _moveSection(idx, -1),
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  icon: MdiIcon(
                    Mdi.chevronDown,
                    size: 18,
                    color: idx == _doc.sections.length - 1 ? c.faint : c.sub,
                  ),
                  onPressed: idx == _doc.sections.length - 1 ? null : () => _moveSection(idx, 1),
                ),
                if (sec.kind != ResumeSectionKind.personalHeader)
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    icon: MdiIcon(Mdi.trashCanOutline, size: 17, color: c.sub),
                    onPressed: () {
                      _mutateDoc(
                        _doc.copyWith(
                          sections: _doc.sections.where((s) => s.id != sec.id).toList(),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final f in sec.fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                key: ValueKey('lbl-${f.id}'),
                                initialValue: f.label,
                                style: AppType.label(c.sub).copyWith(fontSize: 12),
                                decoration: const InputDecoration(
                                  isDense: true,
                                  hintText: 'Field Title',
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.symmetric(vertical: 4),
                                ),
                                onChanged: (v) => _updateField(sec.id, f.id, label: v),
                              ),
                            ),
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                              icon: MdiIcon(Mdi.close, size: 16, color: c.faint),
                              onPressed: () => _removeField(sec.id, f.id),
                            ),
                          ],
                        ),
                        TextFormField(
                          key: ValueKey('val-${f.id}'),
                          initialValue: f.value,
                          maxLines: f.multiline ? 3 : 1,
                          style: AppType.body(c.ink),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Enter value...',
                            filled: true,
                            fillColor: c.sunken,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(AppRadii.control),
                              borderSide: BorderSide(color: c.lineStrong, width: 0.7),
                            ),
                          ),
                          onChanged: (v) => _updateField(sec.id, f.id, value: v),
                        ),
                      ],
                    ),
                  ),
                Row(
                  children: [
                    TextButton.icon(
                      icon: MdiIcon(Mdi.plus, size: 16, color: c.accent),
                      label: Text('Add Field / Row', style: AppType.label(c.accent)),
                      onPressed: () => _addField(sec.id),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      icon: MdiIcon(Mdi.pencilOutline, size: 15, color: c.sub),
                      label: Text('Rename', style: AppType.label(c.sub)),
                      onPressed: () async {
                        final renamed = await showPromptDialog(
                          context,
                          title: 'Rename Section',
                          initial: sec.name,
                        );
                        if (renamed == null || renamed.trim().isEmpty) return;
                        _mutateDoc(
                          _doc.copyWith(
                            sections: _doc.sections
                                .map((s) => s.id == sec.id ? s.copyWith(name: renamed.trim()) : s)
                                .toList(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildStyleTab(AppPalette c) {
    final s = _doc.style;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupLabel('Template Layout', first: true),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: SegmentedPill<ResumeTemplateStyle>(
                items: const [
                  (ResumeTemplateStyle.classicBiodata, 'Classic'),
                  (ResumeTemplateStyle.modernBanner, 'Modern'),
                  (ResumeTemplateStyle.minimalAts, 'Minimal ATS'),
                ],
                value: s.template,
                onChanged: (tpl) => _mutateDoc(
                  _doc.copyWith(style: s.copyWith(template: tpl)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final t in ['RESUME', 'CURRICULUM VITAE', 'BIODATA'])
                    _choiceChip(
                      c,
                      t,
                      s.titleText == t,
                      () => _mutateDoc(_doc.copyWith(style: s.copyWith(titleText: t))),
                    ),
                ],
              ),
            ),
          ],
        ),

        GroupLabel('Section Header Accent Color'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 12,
                runSpacing: 10,
                children: [
                  for (final sw in _accentSwatches)
                    TapBounce(
                      scaleTo: 0.9,
                      onTap: () => _mutateDoc(
                        _doc.copyWith(style: s.copyWith(accentColorRgb: sw.$2)),
                      ),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Color(sw.$2),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: s.accentColorRgb == sw.$2 ? c.ink : Colors.white,
                            width: s.accentColorRgb == sw.$2 ? 2.5 : 1,
                          ),
                        ),
                        child: s.accentColorRgb == sw.$2
                            ? const Center(child: MdiIcon(Mdi.check, size: 16, color: Colors.white))
                            : null,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),

        GroupLabel('Fonts & Typography Size'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Heading & Name Font', style: AppType.caption(c.sub)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      _choiceChip(c, 'Times (Serif)', s.headingFont == ResumeFontFamily.serif,
                          () => _mutateDoc(_doc.copyWith(style: s.copyWith(headingFont: ResumeFontFamily.serif)))),
                      _choiceChip(c, 'Helvetica (Clean)', s.headingFont == ResumeFontFamily.sansSerif,
                          () => _mutateDoc(_doc.copyWith(style: s.copyWith(headingFont: ResumeFontFamily.sansSerif)))),
                      _choiceChip(c, 'Courier (Mono)', s.headingFont == ResumeFontFamily.monospace,
                          () => _mutateDoc(_doc.copyWith(style: s.copyWith(headingFont: ResumeFontFamily.monospace)))),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Heading Size', style: AppType.item(c.ink)),
                      Text('${s.headingSizePt} pt', style: AppType.label(c.accent)),
                    ],
                  ),
                  Slider(
                    value: s.headingSizePt.toDouble(),
                    min: 18,
                    max: 30,
                    divisions: 6,
                    activeColor: c.accent,
                    onChanged: (v) => _mutateDoc(
                      _doc.copyWith(style: s.copyWith(headingSizePt: v.round().clamp(18, 30).toInt())),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Body Text Size', style: AppType.item(c.ink)),
                      Text('${s.bodySizePt} pt', style: AppType.label(c.accent)),
                    ],
                  ),
                  Slider(
                    value: s.bodySizePt.toDouble(),
                    min: 9,
                    max: 13,
                    divisions: 4,
                    activeColor: c.accent,
                    onChanged: (v) => _mutateDoc(
                      _doc.copyWith(style: s.copyWith(bodySizePt: v.round().clamp(9, 13).toInt())),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPreviewSheet(AppPalette c) {
    final s = _doc.style;
    final accent = Color(s.accentColorRgb);
    final isModern = s.template == ResumeTemplateStyle.modernBanner;
    final isMinimal = s.template == ResumeTemplateStyle.minimalAts;

    String findVal(String needle) {
      for (final sec in _doc.sections) {
        if (sec.kind != ResumeSectionKind.personalHeader) continue;
        for (final f in sec.fields) {
          if (f.label.toLowerCase().contains(needle)) return f.value;
        }
      }
      return '';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_savedPdfPath != null) ...[
          AppBtn(
            'Open $_savedPdfName in Viewer',
            icon: Mdi.openInNew,
            kind: BtnKind.primary,
            onTap: () => widget.onOpenViewer(_savedPdfPath!, _savedPdfName ?? 'Resume.pdf'),
          ),
          const SizedBox(height: 10),
        ],
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadii.group),
            border: Border.all(color: c.lineStrong, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isModern)
                Center(
                  child: Text(
                    s.titleText,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      letterSpacing: 1.5,
                      color: isMinimal ? Colors.black : accent,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Container(
                padding: isModern ? const EdgeInsets.all(10) : const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: isModern ? accent : null,
                  borderRadius: isModern ? BorderRadius.circular(6) : null,
                  border: isModern
                      ? null
                      : Border(
                          bottom: BorderSide(
                            color: isMinimal ? Colors.black87 : accent,
                            width: 1.5,
                          ),
                        ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            findVal('name').isEmpty ? 'Your Name' : findVal('name'),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                              color: isModern ? Colors.white : Colors.black,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [findVal('address'), findVal('contact'), findVal('email')]
                                .where((e) => e.trim().isNotEmpty)
                                .join('\n'),
                            style: TextStyle(
                              fontSize: 10.5,
                              color: isModern ? Colors.white.withValues(alpha: 0.92) : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_doc.photoBytes != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        width: 52,
                        height: 62,
                        decoration: BoxDecoration(
                          border: Border.all(color: isModern ? Colors.white : accent),
                        ),
                        child: Image.memory(_doc.photoBytes!, fit: BoxFit.cover),
                      ),
                    ],
                  ],
                ),
              ),
              for (final sec in _doc.sections)
                if (sec.kind != ResumeSectionKind.personalHeader && sec.fields.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: isMinimal ? null : accent,
                      border: isMinimal
                          ? const Border(bottom: BorderSide(color: Colors.black54))
                          : null,
                    ),
                    child: Text(
                      sec.name.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: isMinimal ? Colors.black : Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final f in sec.fields)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        sec.kind == ResumeSectionKind.paragraph ||
                                sec.kind == ResumeSectionKind.declaration
                            ? f.value
                            : '${f.label}: ${f.value}',
                        style: const TextStyle(fontSize: 10.5, color: Colors.black87),
                      ),
                    ),
                ],
              if (_doc.signatureBytes != null) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    width: 80,
                    height: 28,
                    child: Image.memory(_doc.signatureBytes!, fit: BoxFit.contain),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _choiceChip(AppPalette c, String label, bool selected, VoidCallback onTap) =>
      TapBounce(
        scaleTo: 0.94,
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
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

class _ResumeSignPadDialog extends StatefulWidget {
  const _ResumeSignPadDialog();

  @override
  State<_ResumeSignPadDialog> createState() => _ResumeSignPadDialogState();
}

class _ResumeSignPadDialogState extends State<_ResumeSignPadDialog> {
  final List<List<Offset>> _strokes = [];
  List<Offset> _live = [];
  bool _saving = false;

  Future<void> _export() async {
    if (_strokes.isEmpty) return;
    setState(() => _saving = true);
    try {
      const w = 640.0;
      const h = 240.0;
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, w, h));
      canvas.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = Colors.white);
      final pnt = Paint()
        ..color = const Color(0xFF0F172A)
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      const boxW = 300.0;
      const boxH = 140.0;
      final sx = w / boxW;
      final sy = h / boxH;
      for (final s in _strokes) {
        if (s.length == 1) {
          canvas.drawCircle(Offset(s.first.dx * sx, s.first.dy * sy), 2, pnt);
          continue;
        }
        final path = Path()..moveTo(s.first.dx * sx, s.first.dy * sy);
        for (var i = 1; i < s.length; i++) {
          path.lineTo(s[i].dx * sx, s[i].dy * sy);
        }
        canvas.drawPath(path, pnt);
      }
      final picture = rec.endRecording();
      final imgOut = await picture.toImage(w.toInt(), h.toInt());
      final bd = await imgOut.toByteData(format: ui.ImageByteFormat.png);
      if (mounted && bd != null) Navigator.of(context).pop(bd.buffer.asUint8List());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return AlertDialog(
      backgroundColor: c.surface,
      title: Text('Draw Resume Signature', style: AppType.title(c.ink).copyWith(fontSize: 18)),
      content: SizedBox(
        width: 300,
        height: 140,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadii.control),
            border: Border.all(color: c.lineStrong),
          ),
          child: GestureDetector(
            onPanStart: (d) => setState(() {
              _live = [d.localPosition];
              _strokes.add(_live);
            }),
            onPanUpdate: (d) => setState(() => _live.add(d.localPosition)),
            onPanEnd: (_) => _live = [],
            child: CustomPaint(painter: _SignPadPainter(_strokes)),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _strokes.isEmpty ? null : () => setState(() => _strokes.clear()),
          child: Text('Clear', style: AppType.label(c.sub)),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel', style: AppType.label(c.sub)),
        ),
        TextButton(
          onPressed: (_strokes.isEmpty || _saving) ? null : _export,
          child: Text('Attach', style: AppType.label(c.accent)),
        ),
      ],
    );
  }
}

class _SignPadPainter extends CustomPainter {
  final List<List<Offset>> strokes;
  _SignPadPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final pnt = Paint()
      ..color = const Color(0xFF0F172A)
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.length == 1) {
        canvas.drawCircle(s.first, 1.5, pnt);
        continue;
      }
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (var i = 1; i < s.length; i++) {
        path.lineTo(s[i].dx, s[i].dy);
      }
      canvas.drawPath(path, pnt);
    }
  }

  @override
  bool shouldRepaint(_SignPadPainter old) => true;
}
