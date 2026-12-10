import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

enum UtilityMakerMode { stickers, coverLetter, farmerPortals }

// Top-level isolate launchers prevent capturing `State` / `BuildContext` in AOT builds.
Future<Uint8List> _isolateBuildStickerPng(NotebookStickerData d) =>
    Isolate.run(() => buildNotebookStickerPng(d));

Future<Uint8List> _isolateBuildStickerPdf(NotebookStickerData d) =>
    Isolate.run(() => buildNotebookStickerSheetPdf(d));

Future<Uint8List> _isolateBuildCoverLetterPdf(CoverLetterData d) =>
    Isolate.run(() => buildCoverLetterPdfBytes(d));

class UtilityMakersScreen extends StatefulWidget {
  final AppState appState;
  final UtilityMakerMode initialMode;
  final void Function(String path, String name) onOpenViewer;
  final VoidCallback onOpenFiles;
  final void Function(String toolId) onOpenTool;

  const UtilityMakersScreen({
    super.key,
    required this.appState,
    this.initialMode = UtilityMakerMode.stickers,
    required this.onOpenViewer,
    required this.onOpenFiles,
    required this.onOpenTool,
  });

  @override
  State<UtilityMakersScreen> createState() => _UtilityMakersScreenState();
}

class _UtilityMakersScreenState extends State<UtilityMakersScreen> {
  late UtilityMakerMode _mode;
  bool _busy = false;

  // ── 1. Notebook Sticker State ──
  NotebookStickerData _sticker = const NotebookStickerData();
  late final TextEditingController _stNameCtrl;
  late final TextEditingController _stSchoolCtrl;
  late final TextEditingController _stClassCtrl;
  late final TextEditingController _stSecCtrl;
  late final TextEditingController _stRollCtrl;
  late final TextEditingController _stSubCtrl;
  late final TextEditingController _stYearCtrl;

  // ── 2. Cover Letter State ──
  CoverLetterStyle _clStyle = CoverLetterStyle.modernAccent;
  final _clNameCtrl = TextEditingController(text: 'Ramesh Kumar');
  final _clEmailCtrl = TextEditingController(text: 'ramesh@example.com');
  final _clPhoneCtrl = TextEditingController(text: '+91 98765 43210');
  final _clCityCtrl = TextEditingController(text: 'Lucknow, UP');
  final _clRoleCtrl = TextEditingController(text: 'CSC Operator & Office Coordinator');
  final _clCompanyCtrl = TextEditingController(text: 'Digital Seva Kendra');
  final _clMgrCtrl = TextEditingController(text: 'Hiring Manager');
  final _clExpCtrl = TextEditingController(text: '3');
  final _clCurRoleCtrl = TextEditingController(text: 'Computer Operator');
  final _clSkillsCtrl = TextEditingController(text: 'Online Portals, GST Billing, MS Office, Customer Service');
  final _clAchCtrl = TextEditingController(text: 'processing 1,500+ accurate applications monthly');
  final _clExtraCtrl = TextEditingController();

  // ── 3. Farmer Portals Search State ──
  final _farmerSearchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _stNameCtrl = TextEditingController(text: _sticker.studentName);
    _stSchoolCtrl = TextEditingController(text: _sticker.schoolName);
    _stClassCtrl = TextEditingController(text: _sticker.className);
    _stSecCtrl = TextEditingController(text: _sticker.section);
    _stRollCtrl = TextEditingController(text: _sticker.rollNo);
    _stSubCtrl = TextEditingController(text: _sticker.subject);
    _stYearCtrl = TextEditingController(text: _sticker.sessionYear);
  }

  @override
  void dispose() {
    _stNameCtrl.dispose();
    _stSchoolCtrl.dispose();
    _stClassCtrl.dispose();
    _stSecCtrl.dispose();
    _stRollCtrl.dispose();
    _stSubCtrl.dispose();
    _stYearCtrl.dispose();
    _clNameCtrl.dispose();
    _clEmailCtrl.dispose();
    _clPhoneCtrl.dispose();
    _clCityCtrl.dispose();
    _clRoleCtrl.dispose();
    _clCompanyCtrl.dispose();
    _clMgrCtrl.dispose();
    _clExpCtrl.dispose();
    _clCurRoleCtrl.dispose();
    _clSkillsCtrl.dispose();
    _clAchCtrl.dispose();
    _clExtraCtrl.dispose();
    _farmerSearchCtrl.dispose();
    super.dispose();
  }

  Directory get _outDir {
    final d = Directory(p.join(widget.appState.storage.rootFolder.path, 'Utilities'));
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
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

  NotebookStickerData _currentSticker() => _sticker.copyWith(
        studentName: _stNameCtrl.text.trim(),
        schoolName: _stSchoolCtrl.text.trim(),
        className: _stClassCtrl.text.trim(),
        section: _stSecCtrl.text.trim(),
        rollNo: _stRollCtrl.text.trim(),
        subject: _stSubCtrl.text.trim(),
        sessionYear: _stYearCtrl.text.trim(),
      );

  CoverLetterData _currentCoverLetter() {
    final now = DateTime.now();
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final dateStr = '${now.day} ${months[now.month - 1]} ${now.year}';
    return CoverLetterData(
      fullName: _clNameCtrl.text.trim(),
      email: _clEmailCtrl.text.trim(),
      phone: _clPhoneCtrl.text.trim(),
      location: _clCityCtrl.text.trim(),
      jobTitle: _clRoleCtrl.text.trim(),
      companyName: _clCompanyCtrl.text.trim(),
      hiringManager: _clMgrCtrl.text.trim(),
      experienceYears: _clExpCtrl.text.trim(),
      currentRole: _clCurRoleCtrl.text.trim(),
      skills: _clSkillsCtrl.text.trim(),
      achievement: _clAchCtrl.text.trim(),
      additionalInfo: _clExtraCtrl.text.trim(),
      dateLabel: dateStr,
      style: _clStyle,
    );
  }

  Future<void> _pickStudentPhoto() async {
    try {
      final shot = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 92,
      );
      if (shot == null) return;
      final bytes = await shot.readAsBytes();
      if (bytes.isEmpty || !mounted) return;
      setState(() {
        _sticker = _sticker.copyWith(studentPhotoBytes: bytes);
      });
    } catch (e) {
      _toast('Could not load photo: $e', error: true);
    }
  }

  Future<void> _exportSticker({required bool asPdf, bool share = false}) async {
    setState(() => _busy = true);
    try {
      final data = _currentSticker();
      if (asPdf) {
        final bytes = await _isolateBuildStickerPdf(data);
        final f = widget.appState.storage.freeFile('Notebook_Stickers_A4', 'pdf', _outDir);
        await f.writeAsBytes(bytes, flush: true);
        widget.appState.storage.notifyChanged();
        if (!mounted) return;
        setState(() => _busy = false);
        widget.onOpenViewer(f.path, p.basename(f.path));
      } else {
        final bytes = await _isolateBuildStickerPng(data);
        final f = widget.appState.storage.freeFile('Name_Sticker', 'png', _outDir);
        await f.writeAsBytes(bytes, flush: true);
        widget.appState.storage.notifyChanged();
        if (!mounted) return;
        setState(() => _busy = false);
        if (share) {
          await PlatformFiles.shareFile(f.path, title: p.basename(f.path));
        } else {
          _toast('Saved ${p.basename(f.path)} to Utilities folder');
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast('$e', error: true);
      }
    }
  }

  Future<void> _exportCoverLetterPdf() async {
    setState(() => _busy = true);
    try {
      final data = _currentCoverLetter();
      final bytes = await _isolateBuildCoverLetterPdf(data);
      final f = widget.appState.storage.freeFile('Cover_Letter', 'pdf', _outDir);
      await f.writeAsBytes(bytes, flush: true);
      widget.appState.storage.notifyChanged();
      if (!mounted) return;
      setState(() => _busy = false);
      widget.onOpenViewer(f.path, p.basename(f.path));
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast('$e', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
          children: [
            Row(
              children: [
                BackHeader('Back', onBack: () => Navigator.of(context).pop()),
                const Spacer(),
                FilterChipPill(
                  'Saved Files',
                  false,
                  onTap: widget.onOpenFiles,
                ),
              ],
            ),
            const SizedBox(height: 6),
            SegmentedPill<UtilityMakerMode>(
              items: const [
                (UtilityMakerMode.stickers, 'Stickers'),
                (UtilityMakerMode.coverLetter, 'Cover Letter'),
                (UtilityMakerMode.farmerPortals, 'AgriStack'),
              ],
              value: _mode,
              onChanged: (m) => setState(() => _mode = m),
            ),
            const SizedBox(height: 12),
            if (_mode == UtilityMakerMode.stickers) _buildStickersTab(c),
            if (_mode == UtilityMakerMode.coverLetter) _buildCoverLetterTab(c),
            if (_mode == UtilityMakerMode.farmerPortals) _buildFarmerDirectoryTab(c),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TAB 1: NOTEBOOK NAME STICKER STUDIO
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildStickersTab(AppPalette c) {
    final cur = _currentSticker();
    final pal = stickerPaletteOf(cur.theme);
    final headerColor = Color(0xFF000000 | pal.primaryRgb);
    final bgColor = Color(0xFF000000 | pal.softRgb);
    final borderColor = Color(0xFF000000 | pal.borderRgb);

    final (lblCls, lblSec, lblRoll, lblSub) = cur.hinglishLabels
        ? ('Kaksha:', 'Varg:', 'Roll No:', 'Vishay:')
        : ('Class:', 'Sec:', 'Roll:', 'Subject:');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Live visual preview of sticker
        Container(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 2.2),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: headerColor,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        (cur.schoolName.isEmpty ? 'PRO CSC PUBLIC SCHOOL' : cur.schoolName).toUpperCase(),
                        style: AppType.label(Colors.white),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      cur.sessionYear,
                      style: AppType.caption(Colors.white.withValues(alpha: 0.9)),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    if (cur.studentPhotoBytes != null) ...[
                      Container(
                        width: 66,
                        height: 74,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: headerColor, width: 1.6),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Image.memory(cur.studentPhotoBytes!, fit: BoxFit.cover),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cur.studentName.isEmpty ? 'Student Name' : cur.studentName,
                            style: AppType.title(const Color(0xFF0F172A)).copyWith(fontSize: 19),
                          ),
                          const Divider(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '$lblCls ${cur.className}',
                                  style: AppType.small(const Color(0xFF1E293B)),
                                ),
                              ),
                              Text(
                                '$lblSec ${cur.section}',
                                style: AppType.small(const Color(0xFF1E293B)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '$lblRoll ${cur.rollNo}',
                                  style: AppType.small(const Color(0xFF1E293B)),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  '$lblSub ${cur.subject}',
                                  style: AppType.label(headerColor),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const GroupLabel('Theme & Emblem'),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final th in StickerThemeStyle.values)
              FilterChipPill(
                stickerPaletteOf(th).label,
                _sticker.theme == th,
                onTap: () => setState(() => _sticker = _sticker.copyWith(theme: th)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final emb in StickerEmblem.values)
              FilterChipPill(
                emb.name.toUpperCase(),
                _sticker.emblem == emb,
                onTap: () => setState(() => _sticker = _sticker.copyWith(emblem: emb)),
              ),
          ],
        ),
        const GroupLabel('Student Details & Photo'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(
                    controller: _stNameCtrl,
                    style: AppType.body(c.ink),
                    decoration: const InputDecoration(
                      labelText: 'Student Name *',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _stSchoolCtrl,
                    style: AppType.body(c.ink),
                    decoration: const InputDecoration(
                      labelText: 'School / Institute Name',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _stClassCtrl,
                          style: AppType.body(c.ink),
                          decoration: const InputDecoration(
                            labelText: 'Class',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _stSecCtrl,
                          style: AppType.body(c.ink),
                          decoration: const InputDecoration(
                            labelText: 'Section',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _stRollCtrl,
                          style: AppType.body(c.ink),
                          decoration: const InputDecoration(
                            labelText: 'Roll No.',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _stSubCtrl,
                          style: AppType.body(c.ink),
                          decoration: const InputDecoration(
                            labelText: 'Subject',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _stYearCtrl,
                          style: AppType.body(c.ink),
                          decoration: const InputDecoration(
                            labelText: 'Session',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            ListRow(
              title: _sticker.studentPhotoBytes == null
                  ? 'Add Student Photo (Optional)'
                  : 'Student Photo Attached',
              leading: MdiIcon(Mdi.imageOutline, color: c.accent),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilterChipPill('Pick', false, onTap: _pickStudentPhoto),
                  if (_sticker.studentPhotoBytes != null) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: () => setState(() => _sticker = _sticker.copyWith(clearPhoto: true)),
                      icon: MdiIcon(Mdi.deleteOutline, size: 19, color: c.accent),
                    ),
                  ],
                ],
              ),
            ),
            ListRow(
              title: 'Hinglish Field Labels (Kaksha / Varg / Vishay)',
              trailing: Switch(
                value: _sticker.hinglishLabels,
                onChanged: (v) => setState(() => _sticker = _sticker.copyWith(hinglishLabels: v)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Stickers on A4 Sheet (${_sticker.qty})', style: AppType.label(c.ink)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final q in const [2, 4, 6, 8, 10])
                        FilterChipPill(
                          '$q Labels',
                          _sticker.qty == q,
                          onTap: () => setState(() => _sticker = _sticker.copyWith(qty: q)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        AppBtn(
          'Save A4 Print Sheet PDF (${_sticker.qty} Labels)',
          icon: Mdi.filePdfBox,
          kind: BtnKind.accent,
          busy: _busy,
          onTap: () => _exportSticker(asPdf: true),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: AppBtn(
                'Save Single PNG',
                icon: Mdi.contentSaveOutline,
                kind: BtnKind.secondary,
                busy: _busy,
                onTap: () => _exportSticker(asPdf: false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppBtn(
                'Share PNG',
                icon: Mdi.shareVariantOutline,
                kind: BtnKind.secondary,
                busy: _busy,
                onTap: () => _exportSticker(asPdf: false, share: true),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TAB 2: JOB COVER LETTER GENERATOR
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildCoverLetterTab(AppPalette c) {
    final data = _currentCoverLetter();
    GeneratedCoverLetter? preview;
    try {
      preview = composeCoverLetter(data);
    } catch (_) {
      preview = null;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Letter Template Style'),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final s in const [
              (CoverLetterStyle.modernAccent, 'Crimson Modern'),
              (CoverLetterStyle.professional, 'Professional'),
              (CoverLetterStyle.executiveClassic, 'Executive'),
              (CoverLetterStyle.minimalClean, 'Minimal Clean'),
            ])
              FilterChipPill(
                s.$2,
                _clStyle == s.$1,
                onTap: () => setState(() => _clStyle = s.$1),
              ),
          ],
        ),
        const GroupLabel('Applicant & Job Target'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(
                    controller: _clNameCtrl,
                    style: AppType.body(c.ink),
                    decoration: const InputDecoration(
                      labelText: 'Full Name *',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _clRoleCtrl,
                          style: AppType.body(c.ink),
                          decoration: const InputDecoration(
                            labelText: 'Target Job Title *',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _clCompanyCtrl,
                          style: AppType.body(c.ink),
                          decoration: const InputDecoration(
                            labelText: 'Company Name *',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _clMgrCtrl,
                          style: AppType.body(c.ink),
                          decoration: const InputDecoration(
                            labelText: 'Hiring Manager',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 100,
                        child: TextField(
                          controller: _clExpCtrl,
                          keyboardType: TextInputType.number,
                          style: AppType.body(c.ink),
                          decoration: const InputDecoration(
                            labelText: 'Exp (Yrs)',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _clCurRoleCtrl,
                    style: AppType.body(c.ink),
                    decoration: const InputDecoration(
                      labelText: 'Current / Recent Role',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _clSkillsCtrl,
                    style: AppType.body(c.ink),
                    decoration: const InputDecoration(
                      labelText: 'Key Skills (comma separated)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _clAchCtrl,
                    style: AppType.body(c.ink),
                    decoration: const InputDecoration(
                      labelText: 'Key Achievement (optional)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _clPhoneCtrl,
                          style: AppType.body(c.ink),
                          decoration: const InputDecoration(
                            labelText: 'Phone',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _clEmailCtrl,
                          style: AppType.body(c.ink),
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        if (preview != null) ...[
          GroupLabel('Live Letter Preview (${preview.wordCount} Words)'),
          GroupCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  preview.fullPlainText,
                  style: AppType.small(c.ink).copyWith(height: 1.45),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        AppBtn(
          'Export A4 Cover Letter PDF',
          icon: Mdi.filePdfBox,
          kind: BtnKind.accent,
          busy: _busy,
          onTap: _exportCoverLetterPdf,
        ),
        if (preview != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AppBtn(
                  'Copy Text',
                  icon: Mdi.clipboardListOutline,
                  kind: BtnKind.secondary,
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: preview!.fullPlainText));
                    _toast('Cover letter copied to clipboard');
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppBtn(
                  'Share Text',
                  icon: Mdi.shareVariantOutline,
                  kind: BtnKind.secondary,
                  onTap: () => PlatformFiles.shareText(preview!.fullPlainText),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TAB 3: CSC FARMER REGISTRATION (AGRISTACK & MKISAN) DIRECTORY
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildFarmerDirectoryTab(AppPalette c) {
    final portals = filterFarmerPortals(_farmerSearchCtrl.text);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlowSurface(
          colors: c.hero,
          radius: 18,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AgriStack & Farmer Registry Portals',
                  style: AppType.title(Colors.white).copyWith(fontSize: 18),
                ),
                const SizedBox(height: 4),
                Text(
                  'Verified official National & State CSC Farmer ID registration links.',
                  style: AppType.small(Colors.white.withValues(alpha: 0.88)),
                ),
                const SizedBox(height: 12),
                AppBtn(
                  'Open CSC / Kisan ID Card Maker',
                  icon: Mdi.accountSwitchOutline,
                  kind: BtnKind.primary,
                  height: 44,
                  onTap: () => widget.onOpenTool('cscIdCardMaker'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        SearchBox(
          controller: _farmerSearchCtrl,
          hint: 'Search state (UP, MP, Maharashtra, mKisan)…',
          onChanged: (_) => setState(() {}),
        ),
        GroupLabel('Official Registry Links (${portals.length})'),
        if (portals.isEmpty)
          GroupCard(
            children: [
              ListRow(
                title: 'No matching portal found',
                subtitle: 'Clear search to view all ${farmerRegistryPortals.length} portals.',
              ),
            ],
          )
        else
          GroupCard(
            children: [
              for (final entry in portals)
                ListRow(
                  title: entry.title,
                  subtitle: entry.subtitle,
                  leading: Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.accentSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: MdiIcon(Mdi.web, size: 18, color: c.accent),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Share link',
                        onPressed: () => PlatformFiles.shareText('${entry.title}\n${entry.url}'),
                        icon: MdiIcon(Mdi.shareVariantOutline, size: 19, color: c.sub),
                      ),
                      MdiIcon(Mdi.openInNew, size: 19, color: c.accent),
                    ],
                  ),
                  onTap: () => PlatformFiles.openUrl(entry.url),
                ),
            ],
          ),
      ],
    );
  }
}
