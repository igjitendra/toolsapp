import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

class _JoinWorkerArgs {
  final Uint8List photoBytes;
  final Uint8List signBytes;
  final PhotoSignOptions opts;

  const _JoinWorkerArgs(this.photoBytes, this.signBytes, this.opts);
}

JoinedPhotoSignResult _runJoinIsolate(_JoinWorkerArgs args) =>
    joinPhotoAndSignatureBytes(
      photoBytes: args.photoBytes,
      signatureBytes: args.signBytes,
      opts: args.opts,
    );

class PhotoSignJoinerScreen extends StatefulWidget {
  final AppState appState;
  final void Function(String path, String name) onOpenViewer;
  final VoidCallback onOpenFiles;

  const PhotoSignJoinerScreen({
    super.key,
    required this.appState,
    required this.onOpenViewer,
    required this.onOpenFiles,
  });

  @override
  State<PhotoSignJoinerScreen> createState() => _PhotoSignJoinerScreenState();
}

class _PhotoSignJoinerScreenState extends State<PhotoSignJoinerScreen> {
  int _tab = 0; // 0 = Inputs, 1 = Style & Split, 2 = Size & Export
  Uint8List? _photoBytes;
  String _photoName = '';
  Uint8List? _signBytes;
  String _signName = '';

  String _selectedPresetId = examJoinPresets.first.id;
  PhotoSignOptions _opts = const PhotoSignOptions();

  final _sizeSearchCtrl = TextEditingController();
  final _customWCtrl = TextEditingController(text: '295');
  final _customHCtrl = TextEditingController(text: '360');
  final _nameCtrl = TextEditingController();
  final _dopCtrl = TextEditingController();

  bool _busy = false;
  String? _errorMsg;
  JoinedPhotoSignResult? _rendered;
  String? _savedPath;
  String? _savedName;

  static const _swatchColors = <(String label, int rgb)>[
    ('Crimson', 0xFFB91C1C),
    ('Black', 0xFF0F172A),
    ('Navy', 0xFF1E3A8A),
    ('Slate', 0xFF475569),
    ('Emerald', 0xFF15803D),
  ];

  @override
  void dispose() {
    _sizeSearchCtrl.dispose();
    _customWCtrl.dispose();
    _customHCtrl.dispose();
    _nameCtrl.dispose();
    _dopCtrl.dispose();
    super.dispose();
  }

  void _invalidateOutput() {
    _rendered = null;
    _savedPath = null;
    _savedName = null;
    _errorMsg = null;
  }

  void _updateOpts(PhotoSignOptions next) {
    setState(() {
      _opts = next;
      _invalidateOutput();
    });
  }

  Future<void> _pickImage({
    required bool isPhoto,
    required String source, // gallery | files | camera
  }) async {
    try {
      Uint8List? bytes;
      String name = isPhoto ? 'photo.jpg' : 'signature.png';

      if (source == 'camera') {
        final x = await ImagePicker().pickImage(
          source: ImageSource.camera,
          imageQuality: 95,
        );
        if (x == null) return;
        bytes = await x.readAsBytes();
        name = x.name.isEmpty ? name : x.name;
      } else {
        final picked = source == 'gallery'
            ? await PlatformFiles.pickImages(multi: false)
            : await PlatformFiles.pickImageFiles(multi: false);
        if (picked.isEmpty) return;
        final f = picked.first;
        bytes = await File(f.path).readAsBytes();
        name = f.name;
      }

      if (bytes.isEmpty) return;
      if (!mounted) return;
      setState(() {
        if (isPhoto) {
          _photoBytes = bytes;
          _photoName = name;
          _opts = _opts.copyWith(photoCrop: const JoinCropBox());
        } else {
          _signBytes = bytes;
          _signName = name;
          _opts = _opts.copyWith(signCrop: const JoinCropBox());
        }
        _invalidateOutput();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMsg = 'Could not load image: $e');
    }
  }

  Future<void> _openDrawSignatureDialog() async {
    final png = await showDialog<Uint8List>(
      context: context,
      builder: (_) => const _DrawSignPadDialog(),
    );
    if (png == null || png.isEmpty || !mounted) return;
    setState(() {
      _signBytes = png;
      _signName = 'drawn-signature.png';
      _opts = _opts.copyWith(
        signCrop: const JoinCropBox(),
        whitenSignature: false,
      );
      _invalidateOutput();
    });
  }

  Future<void> _openCropDialog({required bool isPhoto}) async {
    final bytes = isPhoto ? _photoBytes : _signBytes;
    if (bytes == null) return;
    final initial = isPhoto ? _opts.photoCrop : _opts.signCrop;
    final res = await showDialog<JoinCropBox>(
      context: context,
      builder: (_) => _QuickCropDialog(
        imageBytes: bytes,
        initial: initial,
        title: isPhoto ? 'Crop & Rotate Photo' : 'Crop & Rotate Signature',
      ),
    );
    if (res == null || !mounted) return;
    _updateOpts(
      isPhoto ? _opts.copyWith(photoCrop: res) : _opts.copyWith(signCrop: res),
    );
  }

  Future<void> _generateJoined({bool saveToFiles = false, bool shareAfter = false}) async {
    if (_photoBytes == null || _signBytes == null) {
      setState(() => _errorMsg = 'Upload both Photo and Signature first.');
      return;
    }
    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    try {
      final result = await Isolate.run(
        () => _runJoinIsolate(
          _JoinWorkerArgs(_photoBytes!, _signBytes!, _opts),
        ),
      );

      String? savedPath;
      String? savedName;
      if (saveToFiles || shareAfter) {
        final stem = 'photo-sign-${result.width}x${result.height}';
        final outFile = widget.appState.storage.freeFile(stem, result.ext);
        await outFile.writeAsBytes(result.bytes, flush: true);
        widget.appState.storage.notifyChanged();
        savedPath = outFile.path;
        savedName = outFile.path.split(Platform.pathSeparator).last;
      }

      if (!mounted) return;
      setState(() {
        _rendered = result;
        _savedPath = savedPath ?? _savedPath;
        _savedName = savedName ?? _savedName;
      });

      if (shareAfter && savedPath != null) {
        await PlatformFiles.shareFile(savedPath, title: savedName);
      } else if (saveToFiles && savedName != null) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: Text('Saved $savedName (${formatSize(result.bytes.length)})'),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMsg = e.toString());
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
            // Top App Header
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 16, 4),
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
                        Text('Photo & Sign Joiner',
                            style: AppType.bold(c.ink).copyWith(fontSize: 17)),
                        Text(
                          '${_opts.width} × ${_opts.height} px • ${_opts.outputFormatLabel}',
                          style: AppType.small(c.sub).copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  if (_savedPath != null)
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
                            child: _buildPreviewCard(c),
                          ),
                        ),
                        Container(width: 0.7, color: c.line),
                        Expanded(
                          flex: 6,
                          child: _buildControlsPane(c),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                          child: SizedBox(
                            height: 215,
                            child: _buildPreviewCard(c),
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

  Widget _buildPreviewCard(AppPalette c) {
    final targetRatio = _opts.width / math.max(1, _opts.height);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadii.group),
        border: Border.all(color: c.lineStrong, width: 0.7),
      ),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: _rendered != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.memory(
                        _rendered!.bytes,
                        fit: BoxFit.contain,
                      ),
                    )
                  : AspectRatio(
                      aspectRatio: targetRatio.clamp(0.45, 2.2).toDouble(),
                      child: _LiveCompositePreview(
                        photoBytes: _photoBytes,
                        signBytes: _signBytes,
                        opts: _opts,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  _rendered != null
                      ? 'Ready: ${_rendered!.width}×${_rendered!.height} px • ${formatSize(_rendered!.bytes.length)} ${_rendered!.ext.toUpperCase()}'
                      : 'Live Preview • ${_opts.sideBySide ? 'Side-by-Side' : 'Vertical'} (${_opts.signSharePct}% sign)',
                  style: AppType.small(_rendered != null ? c.accentInk : c.sub)
                      .copyWith(fontSize: 11.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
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
              (0, '1. Photo & Sign'),
              (1, '2. Style & Split'),
              (2, '3. Size & Save'),
            ],
            value: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
        ),
        if (_errorMsg != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: c.accentSoft,
                borderRadius: BorderRadius.circular(AppRadii.control),
              ),
              child: Text(_errorMsg!, style: AppType.small(c.accentInk)),
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            children: [
              if (_tab == 0) _buildInputsTab(c),
              if (_tab == 1) _buildStyleTab(c),
              if (_tab == 2) _buildExportTab(c),
            ],
          ),
        ),
        // Bottom Persistent Action Bar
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
                  _rendered == null ? 'Generate & Save' : 'Save Another',
                  icon: Mdi.contentSaveOutline,
                  kind: BtnKind.accent,
                  busy: _busy,
                  enabled: _photoBytes != null && _signBytes != null,
                  onTap: () => _generateJoined(saveToFiles: true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppBtn(
                  'Share',
                  icon: Mdi.shareVariantOutline,
                  kind: BtnKind.primary,
                  busy: _busy,
                  enabled: _photoBytes != null && _signBytes != null,
                  onTap: () => _generateJoined(saveToFiles: true, shareAfter: true),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInputsTab(AppPalette c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupLabel('Passport Photo (Required)', first: true),
        GroupCard(
          children: [
            ListRow(
              leading: _thumbOrIcon(c, _photoBytes, Mdi.imageOutline),
              title: _photoBytes == null ? 'No photo selected' : _photoName,
              subtitle: _photoBytes == null
                  ? 'Pick from gallery, camera or device files'
                  : '${formatSize(_photoBytes!.length)}${_opts.photoCrop.isIdentity ? '' : ' • Cropped'}',
              trailing: _photoBytes == null
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Crop / Rotate',
                          icon: MdiIcon(Mdi.crop, size: 19, color: c.accent),
                          onPressed: () => _openCropDialog(isPhoto: true),
                        ),
                        IconButton(
                          tooltip: 'Remove',
                          icon: MdiIcon(Mdi.trashCanOutline, size: 19, color: c.sub),
                          onPressed: () => setState(() {
                            _photoBytes = null;
                            _photoName = '';
                            _invalidateOutput();
                          }),
                        ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: _miniActionBtn(c, Mdi.imageMultipleOutline, 'Gallery',
                        () => _pickImage(isPhoto: true, source: 'gallery')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _miniActionBtn(c, Mdi.cameraPlusOutline, 'Camera',
                        () => _pickImage(isPhoto: true, source: 'camera')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _miniActionBtn(c, Mdi.folderOutline, 'Files',
                        () => _pickImage(isPhoto: true, source: 'files')),
                  ),
                ],
              ),
            ),
          ],
        ),

        GroupLabel('Signature (Required)'),
        GroupCard(
          children: [
            ListRow(
              leading: _thumbOrIcon(c, _signBytes, Mdi.drawPen),
              title: _signBytes == null ? 'No signature selected' : _signName,
              subtitle: _signBytes == null
                  ? 'Upload signature photo or draw cleanly with finger'
                  : '${formatSize(_signBytes!.length)}${_opts.signCrop.isIdentity ? '' : ' • Cropped'}',
              trailing: _signBytes == null
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Crop / Rotate',
                          icon: MdiIcon(Mdi.crop, size: 19, color: c.accent),
                          onPressed: () => _openCropDialog(isPhoto: false),
                        ),
                        IconButton(
                          tooltip: 'Remove',
                          icon: MdiIcon(Mdi.trashCanOutline, size: 19, color: c.sub),
                          onPressed: () => setState(() {
                            _signBytes = null;
                            _signName = '';
                            _invalidateOutput();
                          }),
                        ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: _miniActionBtn(c, Mdi.drawPen, 'Draw',
                        _openDrawSignatureDialog),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _miniActionBtn(c, Mdi.imageMultipleOutline, 'Gallery',
                        () => _pickImage(isPhoto: false, source: 'gallery')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _miniActionBtn(c, Mdi.cameraPlusOutline, 'Camera',
                        () => _pickImage(isPhoto: false, source: 'camera')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStyleTab(AppPalette c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupLabel('Layout & Signature Split', first: true),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _chipBtn(
                          c,
                          'Vertical (Photo / Sign)',
                          !_opts.sideBySide,
                          () => _updateOpts(_opts.copyWith(sideBySide: false)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _chipBtn(
                          c,
                          'Side-by-Side',
                          _opts.sideBySide,
                          () => _updateOpts(_opts.copyWith(sideBySide: true)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Signature Size Share', style: AppType.item(c.ink)),
                      Text('${_opts.signSharePct}%', style: AppType.label(c.accent)),
                    ],
                  ),
                  Slider(
                    value: _opts.signSharePct.toDouble(),
                    min: 20,
                    max: 50,
                    divisions: 30,
                    activeColor: c.accent,
                    onChanged: (v) => _updateOpts(
                      _opts.copyWith(signSharePct: v.round().clamp(20, 50).toInt()),
                    ),
                  ),
                ],
              ),
            ),
            ListRow(
              title: 'Clean Signature Paper (Auto Whiten)',
              subtitle: 'Removes dark paper shadow from camera signatures',
              trailing: Switch(
                value: _opts.whitenSignature,
                activeThumbColor: Colors.white,
                activeTrackColor: c.accent,
                onChanged: (v) => _updateOpts(_opts.copyWith(whitenSignature: v)),
              ),
            ),
            ListRow(
              title: 'Fill Photo Frame (Cover)',
              subtitle: 'Edge-to-edge photo without side bars',
              trailing: Switch(
                value: _opts.coverPhoto,
                activeThumbColor: Colors.white,
                activeTrackColor: c.accent,
                onChanged: (v) => _updateOpts(_opts.copyWith(coverPhoto: v)),
              ),
            ),
            ListRow(
              title: 'Separator Line',
              subtitle: 'Subtle divider between photo & signature',
              trailing: Switch(
                value: _opts.showDivider,
                activeThumbColor: Colors.white,
                activeTrackColor: c.accent,
                onChanged: (v) => _updateOpts(_opts.copyWith(showDivider: v)),
              ),
            ),
          ],
        ),

        GroupLabel('Border Style, Color & Radius'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      for (final st in JoinBorderStyle.values) ...[
                        if (st != JoinBorderStyle.none) const SizedBox(width: 6),
                        Expanded(
                          child: _chipBtn(
                            c,
                            st.name[0].toUpperCase() + st.name.substring(1),
                            _opts.borderStyle == st,
                            () => _updateOpts(_opts.copyWith(borderStyle: st)),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (_opts.borderStyle != JoinBorderStyle.none) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        for (final sw in _swatchColors) ...[
                          TapBounce(
                            scaleTo: 0.9,
                            onTap: () => _updateOpts(
                              _opts.copyWith(borderColorRgb: sw.$2),
                            ),
                            child: Container(
                              width: 30,
                              height: 30,
                              margin: const EdgeInsets.only(right: 10),
                              decoration: BoxDecoration(
                                color: Color(sw.$2),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: _opts.borderColorRgb == sw.$2
                                      ? c.ink
                                      : Colors.white,
                                  width: _opts.borderColorRgb == sw.$2 ? 2.4 : 1,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Border Width', style: AppType.item(c.ink)),
                        Text('${_opts.borderWidth} px', style: AppType.label(c.accent)),
                      ],
                    ),
                    Slider(
                      value: _opts.borderWidth.toDouble(),
                      min: 1,
                      max: 10,
                      divisions: 9,
                      activeColor: c.accent,
                      onChanged: (v) => _updateOpts(
                        _opts.copyWith(borderWidth: v.round().clamp(1, 10).toInt()),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Corner Radius', style: AppType.item(c.ink)),
                        Text('${_opts.borderRadiusPx} px', style: AppType.label(c.accent)),
                      ],
                    ),
                    Slider(
                      value: _opts.borderRadiusPx.toDouble(),
                      min: 0,
                      max: 30,
                      divisions: 30,
                      activeColor: c.accent,
                      onChanged: (v) => _updateOpts(
                        _opts.copyWith(borderRadiusPx: v.round().clamp(0, 30).toInt()),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),

        GroupLabel('Optional Name & DOP on Photo'),
        GroupCard(
          children: [
            ListRow(
              title: 'Print Name & Date of Photo (DOP)',
              subtitle: 'Optional white strip on photo bottom',
              trailing: Switch(
                value: _opts.showNameDop,
                activeThumbColor: Colors.white,
                activeTrackColor: c.accent,
                onChanged: (v) => _updateOpts(_opts.copyWith(showNameDop: v)),
              ),
            ),
            if (_opts.showNameDop)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _nameCtrl,
                        decoration: InputDecoration(
                          labelText: 'Applicant Name',
                          isDense: true,
                          filled: true,
                          fillColor: c.sunken,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadii.control),
                          ),
                        ),
                        onChanged: (v) => _updateOpts(_opts.copyWith(personName: v)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _dopCtrl,
                        decoration: InputDecoration(
                          labelText: 'DOP (DD/MM/YYYY)',
                          isDense: true,
                          filled: true,
                          fillColor: c.sunken,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadii.control),
                          ),
                        ),
                        onChanged: (v) => _updateOpts(_opts.copyWith(dopText: v)),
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

  Widget _buildExportTab(AppPalette c) {
    final q = _sizeSearchCtrl.text.trim().toLowerCase();
    final matched = examJoinPresets.where((p) {
      if (q.isEmpty) return true;
      return '${p.name} ${p.category} ${p.width}x${p.height}'
          .toLowerCase()
          .contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupLabel('Select Exam / Portal Size', first: true),
        TextField(
          controller: _sizeSearchCtrl,
          onChanged: (_) => setState(() {}),
          style: AppType.body(c.ink),
          decoration: InputDecoration(
            hintText: 'Search exam size (295x360, Bank, UPSC, DSSSB, OTR...)',
            hintStyle: AppType.small(c.faint),
            prefixIcon: Padding(
              padding: const EdgeInsets.all(12),
              child: MdiIcon(Mdi.magnify, size: 19, color: c.sub),
            ),
            filled: true,
            fillColor: c.surface,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadii.group),
              borderSide: BorderSide(color: c.lineStrong, width: 0.7),
            ),
          ),
        ),
        const SizedBox(height: 10),

        GroupCard(
          children: [
            for (final p in matched)
              ListRow(
                title: p.name,
                subtitle: p.category,
                value: p.sizeLabel,
                trailing: _selectedPresetId == p.id
                    ? MdiIcon(Mdi.check, size: 19, color: c.accent)
                    : null,
                onTap: () {
                  _customWCtrl.text = '${p.width}';
                  _customHCtrl.text = '${p.height}';
                  setState(() {
                    _selectedPresetId = p.id;
                    _opts = _opts.copyWith(width: p.width, height: p.height);
                    _invalidateOutput();
                  });
                },
              ),
          ],
        ),

        GroupLabel('Custom Dimensions (px)'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customWCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Width (px)',
                        isDense: true,
                        filled: true,
                        fillColor: c.sunken,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadii.control),
                        ),
                      ),
                      onChanged: (v) {
                        final n = int.tryParse(v);
                        if (n != null && n >= 40 && n <= 3200) {
                          _selectedPresetId = 'custom';
                          _updateOpts(_opts.copyWith(width: n));
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _customHCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Height (px)',
                        isDense: true,
                        filled: true,
                        fillColor: c.sunken,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadii.control),
                        ),
                      ),
                      onChanged: (v) {
                        final n = int.tryParse(v);
                        if (n != null && n >= 40 && n <= 3200) {
                          _selectedPresetId = 'custom';
                          _updateOpts(_opts.copyWith(height: n));
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        GroupLabel('Format & Target File Size (KB)'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _chipBtn(
                          c,
                          'PNG (Sharp / Lossless)',
                          _opts.format == JoinOutputFormat.png,
                          () => _updateOpts(_opts.copyWith(format: JoinOutputFormat.png)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _chipBtn(
                          c,
                          'JPG (Exam Portal KB)',
                          _opts.format == JoinOutputFormat.jpg,
                          () => _updateOpts(_opts.copyWith(format: JoinOutputFormat.jpg)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Max File Size Limit (KB)', style: AppType.caption(c.sub)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _chipBtn(
                        c,
                        'Auto',
                        _opts.maxKb == null,
                        () => _updateOpts(_opts.copyWith(clearMaxKb: true)),
                      ),
                      for (final kb in [20, 50, 100, 200])
                        _chipBtn(
                          c,
                          '$kb KB',
                          _opts.maxKb == kb,
                          () => _updateOpts(
                            _opts.copyWith(
                              maxKb: kb,
                              format: JoinOutputFormat.jpg,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _thumbOrIcon(AppPalette c, Uint8List? bytes, int fallbackIcon) {
    if (bytes == null) {
      return Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: c.accentSoft,
          borderRadius: BorderRadius.circular(AppRadii.tile),
        ),
        child: MdiIcon(fallbackIcon, color: c.accent),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.tile),
      child: Image.memory(bytes, width: 44, height: 44, fit: BoxFit.cover),
    );
  }

  Widget _miniActionBtn(
    AppPalette c,
    int icon,
    String label,
    VoidCallback onTap,
  ) =>
      TapBounce(
        scaleTo: 0.94,
        borderRadius: BorderRadius.circular(AppRadii.control),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: c.sunken,
            borderRadius: BorderRadius.circular(AppRadii.control),
            border: Border.all(color: c.lineStrong, width: 0.7),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              MdiIcon(icon, size: 16, color: c.accent),
              const SizedBox(width: 5),
              Text(label, style: AppType.label(c.ink).copyWith(fontSize: 12)),
            ],
          ),
        ),
      );

  Widget _chipBtn(
    AppPalette c,
    String label,
    bool selected,
    VoidCallback onTap,
  ) =>
      TapBounce(
        scaleTo: 0.94,
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? c.accent : c.sunken,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? c.accent : c.lineStrong,
              width: 0.8,
            ),
          ),
          child: Text(
            label,
            style: AppType.label(selected ? Colors.white : c.ink)
                .copyWith(fontSize: 12),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
}

extension on PhotoSignOptions {
  String get outputFormatLabel => format == JoinOutputFormat.jpg
      ? (maxKb != null ? 'JPG ≤ ${maxKb}KB' : 'JPG')
      : 'PNG';
}

// ── Live Composite Canvas Preview (Instant WYSIWYG before full-res Isolate) ───

class _LiveCompositePreview extends StatelessWidget {
  final Uint8List? photoBytes;
  final Uint8List? signBytes;
  final PhotoSignOptions opts;

  const _LiveCompositePreview({
    required this.photoBytes,
    required this.signBytes,
    required this.opts,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final radius = opts.borderRadiusPx.toDouble().clamp(0, 30).toDouble();
    final photoFlex = 100 - opts.signSharePct;
    final signFlex = opts.signSharePct;

    Widget photoSlot() => Container(
          color: Colors.white,
          width: double.infinity,
          height: double.infinity,
          child: photoBytes == null
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    MdiIcon(Mdi.imageOutline, size: 22, color: c.accent),
                    const SizedBox(height: 3),
                    Text('PHOTO', style: AppType.caption(c.sub)),
                  ],
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    RotatedBox(
                      quarterTurns: opts.photoCrop.rotateTurns % 4,
                      child: Image.memory(
                        photoBytes!,
                        fit: opts.coverPhoto ? BoxFit.cover : BoxFit.contain,
                      ),
                    ),
                    if (opts.showNameDop &&
                        (opts.personName.trim().isNotEmpty ||
                            opts.dopText.trim().isNotEmpty))
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          width: double.infinity,
                          color: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                          child: Text(
                            [
                              if (opts.personName.trim().isNotEmpty)
                                opts.personName.trim().toUpperCase(),
                              if (opts.dopText.trim().isNotEmpty) opts.dopText.trim(),
                            ].join('\n'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 8.5,
                              height: 1.1,
                              color: Color(0xFF0F172A),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        );

    Widget signSlot() => Container(
          color: Colors.white,
          width: double.infinity,
          height: double.infinity,
          padding: const EdgeInsets.all(4),
          child: signBytes == null
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    MdiIcon(Mdi.drawPen, size: 18, color: c.accent),
                    const SizedBox(height: 2),
                    Text('SIGNATURE', style: AppType.caption(c.sub).copyWith(fontSize: 9.5)),
                  ],
                )
              : RotatedBox(
                  quarterTurns: opts.signCrop.rotateTurns % 4,
                  child: Image.memory(signBytes!, fit: BoxFit.contain),
                ),
        );

    return CustomPaint(
      foregroundPainter: _BorderPreviewPainter(
        style: opts.borderStyle,
        strokeWidth: opts.borderWidth.toDouble(),
        color: Color(opts.borderColorRgb),
        radius: radius,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          color: Colors.white,
          child: opts.sideBySide
              ? Row(
                  children: [
                    Expanded(flex: photoFlex, child: photoSlot()),
                    if (opts.showDivider)
                      Container(width: 1, color: const Color(0xFFCBD5E1)),
                    Expanded(flex: signFlex, child: signSlot()),
                  ],
                )
              : Column(
                  children: [
                    Expanded(flex: photoFlex, child: photoSlot()),
                    if (opts.showDivider)
                      Container(height: 1, color: const Color(0xFFCBD5E1)),
                    Expanded(flex: signFlex, child: signSlot()),
                  ],
                ),
        ),
      ),
    );
  }
}

class _BorderPreviewPainter extends CustomPainter {
  final JoinBorderStyle style;
  final double strokeWidth;
  final Color color;
  final double radius;

  const _BorderPreviewPainter({
    required this.style,
    required this.strokeWidth,
    required this.color,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (style == JoinBorderStyle.none) return;
    final sw = strokeWidth.clamp(1.0, 10.0).toDouble();
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw;

    final rect = Rect.fromLTWH(sw / 2, sw / 2, size.width - sw, size.height - sw);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    if (style == JoinBorderStyle.solid) {
      canvas.drawRRect(rrect, paint);
      return;
    }

    final path = Path()..addRRect(rrect);
    final dashLen = style == JoinBorderStyle.dashed ? math.max(8.0, sw * 3) : sw * 1.1;
    final gapLen = style == JoinBorderStyle.dashed ? math.max(5.0, sw * 2) : sw * 1.6;
    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final next = math.min(metric.length, dist + dashLen);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist += dashLen + gapLen;
      }
    }
  }

  @override
  bool shouldRepaint(_BorderPreviewPainter old) =>
      old.style != style ||
      old.strokeWidth != strokeWidth ||
      old.color != color ||
      old.radius != radius;
}

// ── In-App Finger Draw Signature Pad Dialog ──────────────────────────────────

class _DrawSignPadDialog extends StatefulWidget {
  const _DrawSignPadDialog();

  @override
  State<_DrawSignPadDialog> createState() => _DrawSignPadDialogState();
}

class _DrawSignPadDialogState extends State<_DrawSignPadDialog> {
  final List<List<Offset>> _strokes = [];
  List<Offset> _live = [];
  Color _penColor = const Color(0xFF0F172A);
  bool _saving = false;

  Future<void> _export() async {
    if (_strokes.isEmpty) return;
    setState(() => _saving = true);
    try {
      const w = 720.0;
      const h = 300.0;
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, w, h));
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, w, h),
        Paint()..color = Colors.white,
      );
      final paint = Paint()
        ..color = _penColor
        ..strokeWidth = 5.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      const boxW = 320.0;
      const boxH = 150.0;
      final sx = w / boxW;
      final sy = h / boxH;

      for (final stroke in _strokes) {
        if (stroke.length == 1) {
          canvas.drawCircle(
            Offset(stroke.first.dx * sx, stroke.first.dy * sy),
            2.5,
            paint..style = PaintingStyle.fill,
          );
          paint.style = PaintingStyle.stroke;
          continue;
        }
        final path = Path()
          ..moveTo(stroke.first.dx * sx, stroke.first.dy * sy);
        for (var i = 1; i < stroke.length; i++) {
          path.lineTo(stroke[i].dx * sx, stroke[i].dy * sy);
        }
        canvas.drawPath(path, paint);
      }

      final picture = rec.endRecording();
      final uiImg = await picture.toImage(w.toInt(), h.toInt());
      final byteData = await uiImg.toByteData(format: ui.ImageByteFormat.png);
      if (!mounted || byteData == null) return;
      Navigator.of(context).pop(byteData.buffer.asUint8List());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      title: Text('Draw Signature', style: AppType.title(c.ink).copyWith(fontSize: 19)),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text('Ink:', style: AppType.small(c.sub)),
                const SizedBox(width: 8),
                for (final col in [const Color(0xFF0F172A), const Color(0xFF1D4ED8)])
                  GestureDetector(
                    onTap: () => setState(() => _penColor = col),
                    child: Container(
                      width: 24,
                      height: 24,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: col,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _penColor == col ? c.accent : c.lineStrong,
                          width: _penColor == col ? 2.4 : 1,
                        ),
                      ),
                    ),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: _strokes.isEmpty
                      ? null
                      : () => setState(() => _strokes.clear()),
                  child: Text('Clear', style: AppType.label(c.accent)),
                ),
              ],
            ),
            Container(
              height: 150,
              width: 320,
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
                onPanUpdate: (d) => setState(() {
                  _live.add(d.localPosition);
                }),
                onPanEnd: (_) => _live = [],
                child: CustomPaint(
                  painter: _PadPainter(_strokes, _penColor),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel', style: AppType.label(c.sub)),
        ),
        TextButton(
          onPressed: (_strokes.isEmpty || _saving) ? null : _export,
          child: Text('Use Signature', style: AppType.label(c.accent)),
        ),
      ],
    );
  }
}

class _PadPainter extends CustomPainter {
  final List<List<Offset>> strokes;
  final Color color;
  _PadPainter(this.strokes, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final s in strokes) {
      if (s.length == 1) {
        canvas.drawCircle(s.first, 1.5, p..style = PaintingStyle.fill);
        p.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (var i = 1; i < s.length; i++) {
        path.lineTo(s[i].dx, s[i].dy);
      }
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_PadPainter old) => true;
}

// ── Quick Interactive Crop & Rotate Dialog ─────────────────────────────────────

class _QuickCropDialog extends StatefulWidget {
  final Uint8List imageBytes;
  final JoinCropBox initial;
  final String title;

  const _QuickCropDialog({
    required this.imageBytes,
    required this.initial,
    required this.title,
  });

  @override
  State<_QuickCropDialog> createState() => _QuickCropDialogState();
}

class _QuickCropDialogState extends State<_QuickCropDialog> {
  late JoinCropBox _box;

  @override
  void initState() {
    super.initState();
    _box = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      title: Text(widget.title, style: AppType.title(c.ink).copyWith(fontSize: 18)),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 220,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(AppRadii.control),
              ),
              child: LayoutBuilder(
                builder: (_, constraints) => Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(
                      child: RotatedBox(
                        quarterTurns: _box.rotateTurns % 4,
                        child: Image.memory(widget.imageBytes, fit: BoxFit.contain),
                      ),
                    ),
                    GestureDetector(
                      onPanUpdate: (d) {
                        final dx = d.delta.dx / math.max(1, constraints.maxWidth);
                        final dy = d.delta.dy / math.max(1, constraints.maxHeight);
                        final w = _box.right - _box.left;
                        final h = _box.bottom - _box.top;
                        final nl = (_box.left + dx).clamp(0.0, 1.0 - w).toDouble();
                        final nt = (_box.top + dy).clamp(0.0, 1.0 - h).toDouble();
                        setState(() {
                          _box = _box.copyWith(left: nl, top: nt, right: nl + w, bottom: nt + h);
                        });
                      },
                      child: CustomPaint(
                        painter: _CropBoxOverlayPainter(_box, c.accent),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text('Zoom Trim', style: AppType.small(c.sub)),
                Expanded(
                  child: Slider(
                    value: (1.0 - (_box.right - _box.left)).clamp(0.0, 0.7).toDouble(),
                    min: 0.0,
                    max: 0.7,
                    activeColor: c.accent,
                    onChanged: (trim) {
                      final cx = (_box.left + _box.right) / 2;
                      final cy = (_box.top + _box.bottom) / 2;
                      final half = (1.0 - trim) / 2;
                      final l = (cx - half).clamp(0.0, 1.0 - 2 * half).toDouble();
                      final t = (cy - half).clamp(0.0, 1.0 - 2 * half).toDouble();
                      setState(() {
                        _box = _box.copyWith(
                          left: l,
                          top: t,
                          right: (l + 2 * half).clamp(0.1, 1.0).toDouble(),
                          bottom: (t + 2 * half).clamp(0.1, 1.0).toDouble(),
                        );
                      });
                    },
                  ),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  icon: MdiIcon(Mdi.rotateRight, size: 18, color: c.accent),
                  label: Text('Rotate 90°', style: AppType.label(c.ink)),
                  onPressed: () => setState(
                    () => _box = _box.copyWith(rotateTurns: (_box.rotateTurns + 1) % 4),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _box = const JoinCropBox()),
                  child: Text('Reset', style: AppType.label(c.sub)),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel', style: AppType.label(c.sub)),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_box),
          child: Text('Apply Crop', style: AppType.label(c.accent)),
        ),
      ],
    );
  }
}

class _CropBoxOverlayPainter extends CustomPainter {
  final JoinCropBox box;
  final Color accent;
  _CropBoxOverlayPainter(this.box, this.accent);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTRB(
      box.left * size.width,
      box.top * size.height,
      box.right * size.width,
      box.bottom * size.height,
    );
    final scrim = Path()
      ..addRect(Offset.zero & size)
      ..addRect(rect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(scrim, Paint()..color = Colors.black.withValues(alpha: 0.48));
    canvas.drawRect(
      rect,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_CropBoxOverlayPainter old) => old.box != box;
}
