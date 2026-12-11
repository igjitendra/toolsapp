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

enum FarmerColorMode { farmerCard, colorPicker }

// Top-level isolate launchers prevent capturing `State` / `BuildContext` in AOT builds.
Future<Uint8List> _isolateFarmerPng(FarmerIdData d) =>
    Isolate.run(() => renderFarmerIdFrontPng(d));

Future<Uint8List> _isolateFarmerPdf(FarmerIdData d) =>
    Isolate.run(() => buildFarmerIdPdfBytes(d));

Future<List<RgbColor>> _isolateExtractPalette(Uint8List bytes) =>
    Isolate.run(() => extractDominantImagePalette(bytes, maxColors: 6));

Future<RgbColor> _isolateSamplePixel(Uint8List bytes, double nx, double ny) =>
    Isolate.run(() => sampleImagePixelAt(bytes, nx, ny));

class FarmerColorStudioScreen extends StatefulWidget {
  final AppState appState;
  final FarmerColorMode initialMode;
  final void Function(String path, String name) onOpenViewer;
  final VoidCallback onOpenFiles;

  const FarmerColorStudioScreen({
    super.key,
    required this.appState,
    this.initialMode = FarmerColorMode.farmerCard,
    required this.onOpenViewer,
    required this.onOpenFiles,
  });

  @override
  State<FarmerColorStudioScreen> createState() => _FarmerColorStudioScreenState();
}

class _FarmerColorStudioScreenState extends State<FarmerColorStudioScreen> {
  late FarmerColorMode _mode;
  bool _busy = false;

  // ── 1. Farmer ID Card State ──
  FarmerCardStyle _fStyle = FarmerCardStyle.emeraldAgri;
  String _fGender = 'Male';
  Uint8List? _fPhotoBytes;
  final _fNameCtrl = TextEditingController(text: 'Ramcharan Patel');
  final _fIdCtrl = TextEditingController(text: 'UP-AGR-2026-8410');
  final _fStateCtrl = TextEditingController(text: 'Uttar Pradesh');
  final _fDobCtrl = TextEditingController(text: '12-06-1978');
  final _fMobileCtrl = TextEditingController(text: '9876543210');
  final _fAadhaarCtrl = TextEditingController(text: '4321 8765 9988');
  final _fAddrCtrl = TextEditingController(text: 'Village Rampur, Tehsil Mohanlalganj, Lucknow');
  final List<FarmerLandParcel> _parcels = [
    const FarmerLandParcel(
      district: 'Lucknow',
      tehsil: 'Mohanlalganj',
      village: 'Rampur',
      surveyAndArea: '112 - 1.45 ha',
    ),
  ];

  // ── 2. Color Picker State ──
  RgbColor _selectedColor = const RgbColor(185, 28, 28); // Brand crimson default
  final _hexInputCtrl = TextEditingController(text: '#B91C1C');
  Uint8List? _pickedImgBytes;
  List<RgbColor> _imgPalette = const [];

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
  }

  @override
  void dispose() {
    _fNameCtrl.dispose();
    _fIdCtrl.dispose();
    _fStateCtrl.dispose();
    _fDobCtrl.dispose();
    _fMobileCtrl.dispose();
    _fAadhaarCtrl.dispose();
    _fAddrCtrl.dispose();
    _hexInputCtrl.dispose();
    super.dispose();
  }

  Directory get _outDir {
    final d = Directory(p.join(widget.appState.storage.rootFolder.path, 'Farmer & Utilities'));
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

  FarmerIdData _farmerData() => FarmerIdData(
        farmerName: _fNameCtrl.text.trim(),
        farmerId: _fIdCtrl.text.trim(),
        stateName: _fStateCtrl.text.trim(),
        dob: _fDobCtrl.text.trim(),
        gender: _fGender,
        mobile: _fMobileCtrl.text.trim(),
        aadhaarNo: _fAadhaarCtrl.text.trim(),
        address: _fAddrCtrl.text.trim(),
        style: _fStyle,
        photoBytes: _fPhotoBytes,
        landParcels: List<FarmerLandParcel>.of(_parcels),
      );

  Future<void> _pickFarmerPhoto() async {
    try {
      final shot = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 92);
      if (shot == null) return;
      final b = await shot.readAsBytes();
      if (b.isEmpty || !mounted) return;
      setState(() => _fPhotoBytes = b);
    } catch (e) {
      _toast('Photo error: $e', error: true);
    }
  }

  Future<void> _exportFarmer({required bool asPdf, bool share = false}) async {
    setState(() => _busy = true);
    try {
      final data = _farmerData();
      if (asPdf) {
        final bytes = await _isolateFarmerPdf(data);
        final f = widget.appState.storage.freeFile('Farmer_ID_Sheet', 'pdf', _outDir);
        await f.writeAsBytes(bytes, flush: true);
        widget.appState.storage.notifyChanged();
        if (!mounted) return;
        setState(() => _busy = false);
        widget.onOpenViewer(f.path, p.basename(f.path));
      } else {
        final bytes = await _isolateFarmerPng(data);
        final f = widget.appState.storage.freeFile('Farmer_ID_Front', 'png', _outDir);
        await f.writeAsBytes(bytes, flush: true);
        widget.appState.storage.notifyChanged();
        if (!mounted) return;
        setState(() => _busy = false);
        if (share) {
          await PlatformFiles.shareFile(f.path, title: p.basename(f.path));
        } else {
          _toast('Saved ${p.basename(f.path)}');
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast('$e', error: true);
      }
    }
  }

  Future<void> _addLandRowDialog() async {
    final c = PaletteScope.of(context);
    final dCtrl = TextEditingController(
      text: _parcels.isNotEmpty ? _parcels.first.district : '',
    );
    final tCtrl = TextEditingController(
      text: _parcels.isNotEmpty ? _parcels.first.tehsil : '',
    );
    final vCtrl = TextEditingController();
    final sCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text('Add Land Parcel', style: AppType.title(c.ink).copyWith(fontSize: 18)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: dCtrl, decoration: const InputDecoration(labelText: 'District', isDense: true)),
              const SizedBox(height: 8),
              TextField(controller: tCtrl, decoration: const InputDecoration(labelText: 'Tehsil', isDense: true)),
              const SizedBox(height: 8),
              TextField(controller: vCtrl, decoration: const InputDecoration(labelText: 'Village', isDense: true)),
              const SizedBox(height: 8),
              TextField(controller: sCtrl, decoration: const InputDecoration(labelText: 'Survey No & Area (ha)', isDense: true)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      setState(() {
        _parcels.add(
          FarmerLandParcel(
            district: dCtrl.text.trim(),
            tehsil: tCtrl.text.trim(),
            village: vCtrl.text.trim(),
            surveyAndArea: sCtrl.text.trim(),
          ),
        );
      });
    }
  }

  Future<void> _pickColorImage() async {
    try {
      final shot = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 90);
      if (shot == null) return;
      final b = await shot.readAsBytes();
      if (b.isEmpty || !mounted) return;
      setState(() => _busy = true);
      final pal = await _isolateExtractPalette(b);
      if (!mounted) return;
      setState(() {
        _pickedImgBytes = b;
        _imgPalette = pal;
        if (pal.isNotEmpty) {
          _setColor(pal.first);
        }
        _busy = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast('Image error: $e', error: true);
      }
    }
  }

  void _setColor(RgbColor col) {
    setState(() {
      _selectedColor = col;
      _hexInputCtrl.text = col.hex;
    });
  }

  Widget _field(AppPalette c, TextEditingController ctrl, String label, {int maxLines = 1}) {
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      style: AppType.body(c.ink),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) => setState(() {}),
    );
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
                FilterChipPill('Saved Files', false, onTap: widget.onOpenFiles),
              ],
            ),
            const SizedBox(height: 6),
            SegmentedPill<FarmerColorMode>(
              items: const [
                (FarmerColorMode.farmerCard, 'Farmer ID Card'),
                (FarmerColorMode.colorPicker, 'Color Picker'),
              ],
              value: _mode,
              onChanged: (m) => setState(() => _mode = m),
            ),
            const SizedBox(height: 12),
            if (_mode == FarmerColorMode.farmerCard) _buildFarmerTab(c),
            if (_mode == FarmerColorMode.colorPicker) _buildColorPickerTab(c),
          ],
        ),
      ),
    );
  }

  Widget _buildFarmerTab(AppPalette c) {
    final data = _farmerData();
    final darkHdr = _fStyle == FarmerCardStyle.emeraldAgri
        ? const Color(0xFF14532D)
        : const Color(0xFF7C2D12);
    final softBg = _fStyle == FarmerCardStyle.emeraldAgri
        ? const Color(0xFFF0FDF4)
        : const Color(0xFFFFFBEB);
    final borderC = _fStyle == FarmerCardStyle.emeraldAgri
        ? const Color(0xFF15803D)
        : const Color(0xFFB45309);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Live visual preview card
        Container(
          decoration: BoxDecoration(
            color: softBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderC, width: 1.8),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: darkHdr,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${(data.stateName.isEmpty ? 'INDIA' : data.stateName).toUpperCase()} · FARMER ID',
                        style: AppType.label(Colors.white),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const MdiIcon(Mdi.accountSwitchOutline, size: 18, color: Colors.white),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Container(
                      width: 64,
                      height: 76,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: borderC, width: 1.3),
                      ),
                      clipBehavior: Clip.antiAlias,
                      alignment: Alignment.center,
                      child: _fPhotoBytes != null
                          ? Image.memory(_fPhotoBytes!, fit: BoxFit.cover)
                          : MdiIcon(Mdi.imageOutline, size: 22, color: borderC),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            data.farmerName.isEmpty ? 'Farmer Name' : data.farmerName,
                            style: AppType.bold(const Color(0xFF0F172A)).copyWith(fontSize: 16),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'ID: ${data.farmerId.isEmpty ? '-' : data.farmerId}',
                            style: AppType.label(darkHdr),
                          ),
                          Text(
                            'DOB: ${data.dob} · ${data.gender} · ${data.mobile}',
                            style: AppType.small(const Color(0xFF475569)),
                          ),
                          Text(
                            'Aadhaar: ${maskAadhaarText(data.aadhaarNo)}',
                            style: AppType.small(const Color(0xFF475569)),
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
        const GroupLabel('Card Design Theme'),
        Wrap(
          spacing: 8,
          children: [
            FilterChipPill(
              'Emerald Agri',
              _fStyle == FarmerCardStyle.emeraldAgri,
              onTap: () => setState(() => _fStyle = FarmerCardStyle.emeraldAgri),
            ),
            FilterChipPill(
              'Saffron Official',
              _fStyle == FarmerCardStyle.saffronOfficial,
              onTap: () => setState(() => _fStyle = FarmerCardStyle.saffronOfficial),
            ),
          ],
        ),
        const GroupLabel('Farmer Details'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  _field(c, _fNameCtrl, 'Farmer Full Name *'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _field(c, _fIdCtrl, 'Farmer / AgriStack ID *')),
                      const SizedBox(width: 8),
                      Expanded(child: _field(c, _fStateCtrl, 'State Name')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _field(c, _fDobCtrl, 'DOB (DD-MM-YYYY)')),
                      const SizedBox(width: 8),
                      Expanded(child: _field(c, _fMobileCtrl, 'Mobile')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final g in const ['Male', 'Female', 'Other']) ...[
                        FilterChipPill(
                          g,
                          _fGender == g,
                          onTap: () => setState(() => _fGender = g),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  _field(c, _fAadhaarCtrl, 'Aadhaar No. (Masked on Card)'),
                  const SizedBox(height: 10),
                  _field(c, _fAddrCtrl, 'Village / Full Address', maxLines: 2),
                ],
              ),
            ),
            ListRow(
              title: _fPhotoBytes == null ? 'Upload Farmer Photo' : 'Farmer Photo Uploaded',
              leading: MdiIcon(Mdi.imageOutline, color: c.accent),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilterChipPill('Pick', false, onTap: _pickFarmerPhoto),
                  if (_fPhotoBytes != null) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: () => setState(() => _fPhotoBytes = null),
                      icon: MdiIcon(Mdi.deleteOutline, size: 19, color: c.accent),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        GroupLabel(
          'Land Holdings (${_parcels.length})',
          actionLabel: '+ Add Land',
          onAction: _addLandRowDialog,
        ),
        GroupCard(
          children: [
            for (var i = 0; i < _parcels.length; i++)
              ListRow(
                title: '${_parcels[i].village} (${_parcels[i].surveyAndArea})',
                subtitle: '${_parcels[i].tehsil}, ${_parcels[i].district}',
                trailing: _parcels.length > 1
                    ? IconButton(
                        onPressed: () => setState(() => _parcels.removeAt(i)),
                        icon: MdiIcon(Mdi.deleteOutline, size: 18, color: c.accent),
                      )
                    : null,
              ),
          ],
        ),
        const SizedBox(height: 16),
        AppBtn(
          'Export A4 CR-80 Front & Back PDF',
          icon: Mdi.filePdfBox,
          kind: BtnKind.accent,
          busy: _busy,
          onTap: () => _exportFarmer(asPdf: true),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: AppBtn(
                'Save Front PNG',
                icon: Mdi.contentSaveOutline,
                kind: BtnKind.secondary,
                busy: _busy,
                onTap: () => _exportFarmer(asPdf: false),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppBtn(
                'Share PNG',
                icon: Mdi.shareVariantOutline,
                kind: BtnKind.secondary,
                busy: _busy,
                onTap: () => _exportFarmer(asPdf: false, share: true),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildColorPickerTab(AppPalette c) {
    final col = _selectedColor;
    final hsl = rgbToHsl(col.r, col.g, col.b);
    final hsv = rgbToHsv(col.r, col.g, col.b);
    final contrastWhite = wcagContrastRatio(col, const RgbColor(255, 255, 255));
    final contrastBlack = wcagContrastRatio(col, const RgbColor(0, 0, 0));
    final onSwatch = relativeLuminance(col.r, col.g, col.b) > 0.35
        ? const Color(0xFF0F172A)
        : Colors.white;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Color(col.argb),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: c.lineStrong),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(col.hex, style: AppType.title(onSwatch).copyWith(fontSize: 24)),
                  const Spacer(),
                  MdiIcon(Mdi.eyedropper, size: 22, color: onSwatch),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'RGB(${col.r}, ${col.g}, ${col.b}) · HSL(${hsl.h}°, ${hsl.s}%, ${hsl.l}%) · HSV(${hsv.h}°, ${hsv.s}%, ${hsv.v}%)',
                style: AppType.small(onSwatch.withValues(alpha: 0.9)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: AppBtn(
                'Copy ${col.hex}',
                icon: Mdi.clipboardListOutline,
                kind: BtnKind.primary,
                height: 42,
                onTap: () {
                  Clipboard.setData(ClipboardData(text: col.hex));
                  _toast('Copied ${col.hex}');
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppBtn(
                'Pick From Image',
                icon: Mdi.imageOutline,
                kind: BtnKind.accent,
                height: 42,
                busy: _busy,
                onTap: _pickColorImage,
              ),
            ),
          ],
        ),
        if (_pickedImgBytes != null) ...[
          const GroupLabel('Tap Image to Sample Pixel'),
          GroupCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(10),
                child: LayoutBuilder(
                  builder: (ctx, box) => GestureDetector(
                    onTapDown: (d) async {
                      final nx = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0).toDouble();
                      final ny = (d.localPosition.dy / 200.0).clamp(0.0, 1.0).toDouble();
                      try {
                        final sampled = await _isolateSamplePixel(_pickedImgBytes!, nx, ny);
                        if (mounted) _setColor(sampled);
                      } catch (_) {}
                    },
                    child: SizedBox(
                      height: 200,
                      width: double.infinity,
                      child: Image.memory(_pickedImgBytes!, fit: BoxFit.fill),
                    ),
                  ),
                ),
              ),
              if (_imgPalette.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final sw in _imgPalette)
                        GestureDetector(
                          onTap: () => _setColor(sw),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: Color(sw.argb),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: sw.hex == col.hex ? c.ink : c.lineStrong,
                                    width: sw.hex == col.hex ? 2.2 : 1,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(sw.hex, style: AppType.caption(c.sub).copyWith(fontSize: 9.5)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
        const GroupLabel('Manual RGB & HEX'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(
                    controller: _hexInputCtrl,
                    style: AppType.body(c.ink),
                    decoration: const InputDecoration(
                      labelText: 'HEX Code (#RRGGBB)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) {
                      final parsed = parseHexColor(v);
                      if (parsed != null) setState(() => _selectedColor = parsed);
                    },
                  ),
                  const SizedBox(height: 8),
                  _rgbSlider('Red (R)', col.r, (v) => _setColor(RgbColor(v, col.g, col.b))),
                  _rgbSlider('Green (G)', col.g, (v) => _setColor(RgbColor(col.r, v, col.b))),
                  _rgbSlider('Blue (B)', col.b, (v) => _setColor(RgbColor(col.r, col.g, v))),
                ],
              ),
            ),
            ListRow(
              title: 'WCAG Contrast vs White',
              value: '${contrastWhite.toStringAsFixed(2)}:1 (${wcagBadgeLabel(contrastWhite)})',
            ),
            ListRow(
              title: 'WCAG Contrast vs Black',
              value: '${contrastBlack.toStringAsFixed(2)}:1 (${wcagBadgeLabel(contrastBlack)})',
            ),
          ],
        ),
      ],
    );
  }

  Widget _rgbSlider(String label, int val, ValueChanged<int> onChange) {
    return Row(
      children: [
        SizedBox(width: 72, child: Text('$label: $val', style: AppType.small(PaletteScope.of(context).ink))),
        Expanded(
          child: Slider(
            value: val.toDouble(),
            min: 0,
            max: 255,
            onChanged: (d) => onChange(d.round()),
          ),
        ),
      ],
    );
  }
}
