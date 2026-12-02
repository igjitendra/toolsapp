import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

/// Offline CSC ID Card Maker matching `procsctools.in/tools/csc-id-card-maker/`
/// with Dark Red ProCscTools UI, 6+ Templates, 3D Flip, Signature Pad,
/// QR + Code128 Barcode, CR-80 8.6x5.4 cm PNG & 2-page / A4 Print Sheet PDF.
class IdCardStudioScreen extends StatefulWidget {
  final AppState appState;
  final void Function(String path, String name) onOpenViewer;
  final VoidCallback onOpenFiles;

  const IdCardStudioScreen({
    super.key,
    required this.appState,
    required this.onOpenViewer,
    required this.onOpenFiles,
  });

  @override
  State<IdCardStudioScreen> createState() => _IdCardStudioScreenState();
}

class _IdCardStudioScreenState extends State<IdCardStudioScreen>
    with SingleTickerProviderStateMixin {
  final _roleCtrl = TextEditingController(text: 'CSC VLE');
  final _badgeCtrl = TextEditingController(text: 'Identity Card');
  final _nameCtrl = TextEditingController(text: 'Rajesh Kumar');
  final _idCtrl = TextEditingController(text: 'CSC789012');
  final _centerCtrl = TextEditingController(text: 'Digital India Center');
  final _mobileCtrl = TextEditingController(text: '9876543210');
  final _emailCtrl = TextEditingController(text: 'vle@digitalseva.in');
  final _addressCtrl = TextEditingController(text: '123, Main Road, New Delhi - 110001');

  final _issueCtrl = TextEditingController(text: '26-06-2026');
  final _expiryCtrl = TextEditingController(text: '26-06-2028');
  final _helplineCtrl = TextEditingController(text: '1800-111-2222');
  final _authorityCtrl =
      TextEditingController(text: 'CSC e-Governance Services India Ltd.');
  final _termsCtrl = TextEditingController(
    text:
        'This ID card is the property of CSC e-Governance Services. It must be presented upon request. Unauthorized use is prohibited. Valid only with authorized signature and photo.',
  );

  IdCardTemplateId _template = IdCardTemplateId.proCrimson;
  IdCardOrientation _orientation = IdCardOrientation.landscape;
  bool _showBack = false;
  int _formSection = 0; // 0 = Front Side, 1 = Back Side

  Uint8List? _photoBytes;
  Uint8List? _uploadedSigBytes;
  final List<List<SignaturePoint>> _strokes = [];

  late final AnimationController _flipCtrl;
  final GlobalKey _frontCaptureKey = GlobalKey();
  final GlobalKey _backCaptureKey = GlobalKey();

  SavedFile? _lastSaved;
  String? _statusMsg;
  String? _errorMsg;
  bool _busy = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _flipCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    for (final ctrl in _allCtrls) {
      ctrl.addListener(_onFormChanged);
    }
  }

  List<TextEditingController> get _allCtrls => [
        _roleCtrl,
        _badgeCtrl,
        _nameCtrl,
        _idCtrl,
        _centerCtrl,
        _mobileCtrl,
        _emailCtrl,
        _addressCtrl,
        _issueCtrl,
        _expiryCtrl,
        _helplineCtrl,
        _authorityCtrl,
        _termsCtrl,
      ];

  @override
  void dispose() {
    _debounce?.cancel();
    _flipCtrl.dispose();
    for (final ctrl in _allCtrls) {
      ctrl.dispose();
    }
    super.dispose();
  }

  void _onFormChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 90), () {
      if (mounted) setState(() => _errorMsg = null);
    });
  }

  void _setFace(bool back) {
    if (_showBack == back) return;
    setState(() => _showBack = back);
    if (back) {
      _flipCtrl.forward();
    } else {
      _flipCtrl.reverse();
    }
  }

  IdCardData _currentData() {
    Uint8List? sigBytes = _uploadedSigBytes;
    if (_strokes.isNotEmpty) {
      sigBytes = renderSignaturePngBytes(_strokes);
    }
    return IdCardData(
      roleTitle: _roleCtrl.text,
      badgeLabel: _badgeCtrl.text,
      fullName: _nameCtrl.text,
      idNumber: _idCtrl.text,
      centerName: _centerCtrl.text,
      mobile: _mobileCtrl.text,
      email: _emailCtrl.text,
      address: _addressCtrl.text,
      issueDate: _issueCtrl.text,
      expiryDate: _expiryCtrl.text,
      helpline: _helplineCtrl.text,
      issuingAuthority: _authorityCtrl.text,
      terms: _termsCtrl.text,
      template: _template,
      orientation: _orientation,
      photoBytes: _photoBytes,
      signatureBytes: sigBytes,
    );
  }

  void _fillFromShopProfile() {
    final p = widget.appState.erp.profile;
    setState(() {
      if (p.operatorName.trim().isNotEmpty) _nameCtrl.text = p.operatorName.trim();
      if (p.cscId.trim().isNotEmpty) _idCtrl.text = p.cscId.trim();
      if (p.shopName.trim().isNotEmpty) _centerCtrl.text = p.shopName.trim();
      if (p.phone.trim().isNotEmpty) _mobileCtrl.text = p.phone.trim();
      if (p.address.trim().isNotEmpty) _addressCtrl.text = p.address.trim();
      _errorMsg = null;
      _statusMsg = 'Shop profile details filled into ID card.';
    });
  }

  void _resetSample() {
    const def = IdCardData();
    setState(() {
      _roleCtrl.text = def.roleTitle;
      _badgeCtrl.text = def.badgeLabel;
      _nameCtrl.text = def.fullName;
      _idCtrl.text = def.idNumber;
      _centerCtrl.text = def.centerName;
      _mobileCtrl.text = def.mobile;
      _emailCtrl.text = def.email;
      _addressCtrl.text = def.address;
      _issueCtrl.text = def.issueDate;
      _expiryCtrl.text = def.expiryDate;
      _helplineCtrl.text = def.helpline;
      _authorityCtrl.text = def.issuingAuthority;
      _termsCtrl.text = def.terms;
      _template = IdCardTemplateId.proCrimson;
      _orientation = IdCardOrientation.landscape;
      _photoBytes = null;
      _uploadedSigBytes = null;
      _strokes.clear();
      _errorMsg = null;
      _statusMsg = 'Sample CSC ID details restored.';
    });
    _setFace(false);
  }

  Future<void> _pickPhoto() async {
    try {
      final picked = await PlatformFiles.pickImages(multi: false);
      if (picked.isEmpty) return;
      final bytes = await File(picked.first.path).readAsBytes();
      if (!mounted) return;
      setState(() {
        _photoBytes = bytes;
        _statusMsg = 'Photo added (${formatSize(bytes.length)}).';
        _errorMsg = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMsg = 'Could not load photo: $e');
    }
  }

  Future<void> _pickSignatureImage() async {
    try {
      final picked = await PlatformFiles.pickImages(multi: false);
      if (picked.isEmpty) return;
      final bytes = await File(picked.first.path).readAsBytes();
      if (!mounted) return;
      setState(() {
        _strokes.clear();
        _uploadedSigBytes = bytes;
        _statusMsg = 'Signature image attached.';
        _errorMsg = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMsg = 'Could not load signature image: $e');
    }
  }

  Future<Uint8List?> _captureBoundaryPng(GlobalKey key) async {
    try {
      final ctx = key.currentContext;
      if (ctx == null) return null;
      final boundary = ctx.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null || !boundary.hasSize) return null;
      final uiImg = await boundary.toImage(pixelRatio: 3.5);
      final bd = await uiImg.toByteData(format: ui.ImageByteFormat.png);
      return bd?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  String _safeBaseName(String idNum) {
    final clean =
        idNum.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
    return clean.isEmpty ? 'CSC_ID_Card' : 'CSC_ID_$clean';
  }

  Future<void> _exportPng({required bool isBack}) async {
    if (_busy) return;
    final data = _currentData();
    try {
      validateIdCardData(data);
    } catch (e) {
      setState(() => _errorMsg = e is UserError ? e.message : '$e');
      return;
    }

    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    try {
      final captured =
          await _captureBoundaryPng(isBack ? _backCaptureKey : _frontCaptureKey);
      final bytes = captured ?? renderIdCardFacePngBytes(data, isBack: isBack);
      final suffix = isBack ? 'Back' : 'Front';
      final saved = widget.appState.storage.saveBytes(
        '${_safeBaseName(data.idNumber)}_$suffix',
        'png',
        bytes,
      );
      if (!mounted) return;
      setState(() {
        _lastSaved = saved;
        _statusMsg = '$suffix PNG saved (${formatSize(saved.size)})';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMsg = e is UserError ? e.message : '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPdf({required bool a4PrintSheet}) async {
    if (_busy) return;
    final data = _currentData();
    try {
      validateIdCardData(data);
    } catch (e) {
      setState(() => _errorMsg = e is UserError ? e.message : '$e');
      return;
    }

    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    try {
      final frontPng = await _captureBoundaryPng(_frontCaptureKey);
      final backPng = await _captureBoundaryPng(_backCaptureKey);
      final pdfBytes = await buildIdCardPdfBytes(
        data,
        a4PrintSheet: a4PrintSheet,
        frontPngOverride: frontPng,
        backPngOverride: backPng,
      );
      final tag = a4PrintSheet ? 'A4_PrintSheet' : 'CR80_BothSides';
      final saved = widget.appState.storage.saveBytes(
        '${_safeBaseName(data.idNumber)}_$tag',
        'pdf',
        pdfBytes,
      );
      if (!mounted) return;
      setState(() {
        _lastSaved = saved;
        _statusMsg = a4PrintSheet
            ? 'A4 Print Sheet PDF saved (${formatSize(saved.size)})'
            : 'CR-80 Both-Sides PDF saved (${formatSize(saved.size)})';
      });
      widget.onOpenViewer(saved.path, saved.name);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMsg = e is UserError ? e.message : '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveLastToDownloads() async {
    final f = _lastSaved;
    if (f == null) return;
    try {
      final loc = await PlatformFiles.saveToDevice(f);
      if (!mounted) return;
      setState(() => _statusMsg = 'Saved to $loc');
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMsg = 'Could not save to device: $e');
    }
  }

  Future<void> _shareLast() async {
    final f = _lastSaved;
    if (f == null) return;
    await PlatformFiles.shareFile(f.path, title: f.name);
  }

  Color _parseHex(String hex) {
    final clean = hex.replaceAll('#', '').trim();
    return Color(int.parse('FF$clean', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final data = _currentData();
    final qrPayload = buildIdCardQrPayload(data);
    final qrMatrix = buildQrMatrix(qrPayload, errLevel: QrErrLevel.h);
    final bars = encodeCode128B(data.idNumber);
    final portrait = _orientation == IdCardOrientation.portrait;
    final logicalW = portrait ? 228.0 : 344.0;
    final logicalH = portrait ? 363.0 : 216.0;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Stack(
          children: [
            // Off-screen-layer (hidden under solid c.bg) so both faces stay painted
            // at exact CR-80 resolution for instant 300-DPI PNG / PDF export.
            IgnorePointer(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RepaintBoundary(
                      key: _frontCaptureKey,
                      child: SizedBox(
                        width: logicalW,
                        height: logicalH,
                        child: _IdCardFaceWidget(
                          data: data,
                          qrMatrix: qrMatrix,
                          code128Bars: bars,
                          isBack: false,
                        ),
                      ),
                    ),
                    RepaintBoundary(
                      key: _backCaptureKey,
                      child: SizedBox(
                        width: logicalW,
                        height: logicalH,
                        child: _IdCardFaceWidget(
                          data: data,
                          qrMatrix: qrMatrix,
                          code128Bars: bars,
                          isBack: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned.fill(
              child: ColoredBox(
                color: c.bg,
                child: Column(
                  children: [
                    BackHeader(
                      'Tools',
                      onBack: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 660),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildTitleHeader(c),
                                const SizedBox(height: 14),
                                _buildLivePreviewCard(
                                  c,
                                  data: data,
                                  qrMatrix: qrMatrix,
                                  code128Bars: bars,
                                  logicalW: logicalW,
                                  logicalH: logicalH,
                                ),
                                if (_errorMsg != null) ...[
                                  const SizedBox(height: 12),
                                  _StatusBanner(
                                    text: _errorMsg!,
                                    isError: true,
                                  ),
                                ],
                                if (_statusMsg != null) ...[
                                  const SizedBox(height: 12),
                                  _StatusBanner(
                                    text: _statusMsg!,
                                    isError: false,
                                    saved: _lastSaved,
                                    onShare: _lastSaved != null ? _shareLast : null,
                                    onDownloads:
                                        _lastSaved != null ? _saveLastToDownloads : null,
                                    onOpenFiles: widget.onOpenFiles,
                                  ),
                                ],
                                const SizedBox(height: 14),
                                _buildExportBar(c),
                                const SizedBox(height: 6),
                                _buildTemplatePicker(c),
                                const SizedBox(height: 6),
                                _buildFormTabs(c),
                                const SizedBox(height: 12),
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  child: _formSection == 0
                                      ? _buildFrontForm(c)
                                      : _buildBackForm(c),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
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

  Widget _buildTitleHeader(AppPalette c) {
    return GlowSurface(
      colors: c.hero,
      radius: AppRadii.card,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const ToolArtTile('cscIdCardMaker', size: 54, bg: BrandColors.cool),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CSC ID Card Maker',
                        style: AppType.title(Colors.white).copyWith(fontSize: 21),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'CR-80 (${_orientation == IdCardOrientation.portrait ? "5.4 × 8.6" : "8.6 × 5.4"} cm) • QR & Code128',
                        style: AppType.small(BrandColors.cool),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _HeroActionChip(
                  icon: Mdi.storefrontOutline,
                  label: 'Fill Shop Profile',
                  onTap: _fillFromShopProfile,
                ),
                _HeroActionChip(
                  icon: Mdi.restore,
                  label: 'Reset',
                  onTap: _resetSample,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLivePreviewCard(
    AppPalette c, {
    required IdCardData data,
    required QrMatrixData qrMatrix,
    required List<bool> code128Bars,
    required double logicalW,
    required double logicalH,
  }) {
    return GroupCard(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: SegmentedPill<bool>(
                      items: const [(false, 'Front'), (true, 'Back')],
                      value: _showBack,
                      onChanged: _setFace,
                    ),
                  ),
                  const SizedBox(width: 10),
                  TapBounce(
                    onTap: () => _setFace(!_showBack),
                    borderRadius: BorderRadius.circular(AppRadii.control),
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: c.accentSoft,
                        borderRadius: BorderRadius.circular(AppRadii.control),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MdiIcon(Mdi.swapHorizontal, size: 17, color: c.accent),
                          const SizedBox(width: 5),
                          Text('Flip', style: AppType.label(c.accentInk)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SegmentedPill<IdCardOrientation>(
                items: const [
                  (IdCardOrientation.landscape, 'Landscape (8.6×5.4)'),
                  (IdCardOrientation.portrait, 'Portrait (5.4×8.6)'),
                ],
                value: _orientation,
                onChanged: (v) => setState(() => _orientation = v),
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: () => _setFace(!_showBack),
                child: AnimatedBuilder(
                  animation: _flipCtrl,
                  builder: (_, __) {
                    final angle = _flipCtrl.value * math.pi;
                    final showingBack = angle > (math.pi / 2);
                    return Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0012)
                        ..rotateY(angle),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Container(
                          width: logicalW,
                          height: logicalH,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 18,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: showingBack
                              ? Transform(
                                  alignment: Alignment.center,
                                  transform: Matrix4.identity()..rotateY(math.pi),
                                  child: _IdCardFaceWidget(
                                    data: data,
                                    qrMatrix: qrMatrix,
                                    code128Bars: code128Bars,
                                    isBack: true,
                                  ),
                                )
                              : _IdCardFaceWidget(
                                  data: data,
                                  qrMatrix: qrMatrix,
                                  code128Bars: code128Bars,
                                  isBack: false,
                                ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Tap card to flip • Auto-updates QR & Code128 Barcode offline',
                style: AppType.caption(c.sub).copyWith(letterSpacing: 0),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildExportBar(AppPalette c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: AppBtn(
                'PDF (Both)',
                icon: Mdi.filePdfBox,
                kind: BtnKind.accent,
                busy: _busy,
                onTap: () => _exportPdf(a4PrintSheet: false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppBtn(
                'A4 Print Sheet',
                icon: Mdi.printerOutline,
                kind: BtnKind.primary,
                busy: _busy,
                onTap: () => _exportPdf(a4PrintSheet: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: AppBtn(
                'PNG (Front)',
                icon: Mdi.fileImageOutline,
                kind: BtnKind.secondary,
                height: 46,
                enabled: !_busy,
                onTap: () => _exportPng(isBack: false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppBtn(
                'PNG (Back)',
                icon: Mdi.imageOutline,
                kind: BtnKind.secondary,
                height: 46,
                enabled: !_busy,
                onTap: () => _exportPng(isBack: true),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTemplatePicker(AppPalette c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Choose Card Template'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                height: 82,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: idCardTemplates.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final tpl = idCardTemplates[i];
                    final selected = _template == tpl.id;
                    return TapBounce(
                      onTap: () => setState(() => _template = tpl.id),
                      borderRadius: BorderRadius.circular(14),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 78,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: selected ? c.accentSoft : c.sunken,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? c.accent : c.lineStrong,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    _parseHex(tpl.gradStartHex),
                                    _parseHex(tpl.gradEndHex),
                                  ],
                                ),
                                border: tpl.borderHex != null
                                    ? Border.all(
                                        color: _parseHex(tpl.borderHex!),
                                        width: 1.5,
                                      )
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: selected
                                  ? const MdiIcon(
                                      Mdi.check,
                                      size: 18,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                            const SizedBox(height: 5),
                            Text(
                              tpl.label,
                              style: AppType.num(
                                selected ? c.accentInk : c.ink,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFormTabs(AppPalette c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Card Details'),
        SegmentedPill<int>(
          items: const [
            (0, 'Front Side + Sign'),
            (1, 'Back Side & Terms'),
          ],
          value: _formSection,
          onChanged: (v) {
            setState(() => _formSection = v);
            _setFace(v == 1);
          },
        ),
      ],
    );
  }

  Widget _buildFrontForm(AppPalette c) {
    return GroupCard(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _FieldBox(
                      controller: _roleCtrl,
                      label: 'Card Heading',
                      hint: 'CSC VLE / Employee / Student',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _FieldBox(
                      controller: _badgeCtrl,
                      label: 'Badge Tag',
                      hint: 'Identity Card',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _FieldBox(
                controller: _nameCtrl,
                label: 'VLE / Holder Name *',
                hint: 'Rajesh Kumar',
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _FieldBox(
                      controller: _idCtrl,
                      label: 'CSC ID / Roll No *',
                      hint: 'CSC789012',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _FieldBox(
                      controller: _mobileCtrl,
                      label: 'Mobile Number',
                      hint: '9876543210',
                      keyboardType: TextInputType.phone,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _FieldBox(
                controller: _centerCtrl,
                label: 'Center / Organization Name',
                hint: 'Digital India Center',
              ),
              const SizedBox(height: 10),
              _FieldBox(
                controller: _emailCtrl,
                label: 'Email ID',
                hint: 'vle@digitalseva.in',
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 10),
              _FieldBox(
                controller: _addressCtrl,
                label: 'Address',
                hint: '123, Main Road, New Delhi - 110001',
                maxLines: 2,
              ),
              const SizedBox(height: 14),
              // Photo picker row
              Text('Photo (Passport Style)', style: AppType.label(c.ink)),
              const SizedBox(height: 8),
              Row(
                children: [
                  ClipOval(
                    child: Container(
                      width: 58,
                      height: 58,
                      color: c.sunken,
                      alignment: Alignment.center,
                      child: _photoBytes != null
                          ? Image.memory(
                              _photoBytes!,
                              width: 58,
                              height: 58,
                              fit: BoxFit.cover,
                            )
                          : MdiIcon(Mdi.accountGroupOutline, size: 28, color: c.accent),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppBtn(
                      _photoBytes == null ? 'Upload Photo' : 'Change Photo',
                      icon: Mdi.imageOutline,
                      kind: BtnKind.secondary,
                      height: 44,
                      onTap: _pickPhoto,
                    ),
                  ),
                  if (_photoBytes != null) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Remove Photo',
                      onPressed: () => setState(() => _photoBytes = null),
                      icon: MdiIcon(Mdi.close, color: c.accent),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              // Signature drawing pad + Upload
              Row(
                children: [
                  Expanded(
                    child: Text('Authorized Signature', style: AppType.label(c.ink)),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        if (_strokes.isNotEmpty) {
                          _strokes.removeLast();
                        }
                      });
                    },
                    icon: MdiIcon(Mdi.undo, size: 16, color: c.accent),
                    label: Text('Undo', style: AppType.num(c.accent)),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        _strokes.clear();
                        _uploadedSigBytes = null;
                      });
                    },
                    icon: MdiIcon(Mdi.eraser, size: 16, color: c.accent),
                    label: Text('Clear', style: AppType.num(c.accent)),
                  ),
                  TextButton.icon(
                    onPressed: _pickSignatureImage,
                    icon: MdiIcon(Mdi.imageOutline, size: 16, color: c.accent),
                    label: Text('Upload', style: AppType.num(c.accent)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _SignaturePadBox(
                strokes: _strokes,
                uploadedImage: _uploadedSigBytes,
                onStrokeStart: (pt) {
                  setState(() {
                    _uploadedSigBytes = null;
                    _strokes.add([pt]);
                  });
                },
                onStrokeUpdate: (pt) {
                  if (_strokes.isEmpty) return;
                  setState(() => _strokes.last.add(pt));
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBackForm(AppPalette c) {
    return GroupCard(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _FieldBox(
                      controller: _issueCtrl,
                      label: 'Issue Date',
                      hint: 'DD-MM-YYYY',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _FieldBox(
                      controller: _expiryCtrl,
                      label: 'Expiry Date',
                      hint: 'DD-MM-YYYY',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _FieldBox(
                controller: _helplineCtrl,
                label: 'Helpline / Support',
                hint: '1800-111-2222',
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 10),
              _FieldBox(
                controller: _authorityCtrl,
                label: 'Issuing Authority',
                hint: 'CSC e-Governance Services India Ltd.',
              ),
              const SizedBox(height: 10),
              _FieldBox(
                controller: _termsCtrl,
                label: 'Terms & Conditions',
                hint: 'Enter ID card terms...',
                maxLines: 3,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _IdCardFaceWidget extends StatelessWidget {
  final IdCardData data;
  final QrMatrixData qrMatrix;
  final List<bool> code128Bars;
  final bool isBack;

  const _IdCardFaceWidget({
    required this.data,
    required this.qrMatrix,
    required this.code128Bars,
    required this.isBack,
  });

  Color _hex(String h) => Color(int.parse('FF${h.replaceAll('#', '')}', radix: 16));

  @override
  Widget build(BuildContext context) {
    final style = idCardTemplateStyle(data.template);
    final gradStart = _hex(style.gradStartHex);
    final gradEnd = _hex(style.gradEndHex);
    final accent = _hex(style.accentHex);
    final badgeBg = _hex(style.badgeBgHex);
    final badgeText = _hex(style.badgeTextHex);
    final qrColor = _hex(style.qrHex);
    final borderCol = style.borderHex != null ? _hex(style.borderHex!) : null;
    final portrait = data.orientation == IdCardOrientation.portrait;
    final primaryInk = style.isLight ? const Color(0xFF2B0B10) : Colors.white;
    final titleColor = style.goldTitle ? accent : primaryInk;
    final dimInk = style.isLight
        ? const Color(0xFF7A5B60)
        : Colors.white.withValues(alpha: 0.84);

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [gradStart, gradEnd],
          ),
          borderRadius: BorderRadius.circular(14),
          border: borderCol != null ? Border.all(color: borderCol, width: 2.0) : null,
        ),
        padding: EdgeInsets.fromLTRB(
          portrait ? 13 : 14,
          portrait ? 12 : 10,
          portrait ? 13 : 14,
          portrait ? 10 : 8,
        ),
        child: isBack
            ? _buildBackFace(accent, badgeBg, badgeText, primaryInk, dimInk, portrait)
            : _buildFrontFace(
                accent: accent,
                badgeBg: badgeBg,
                badgeText: badgeText,
                titleColor: titleColor,
                dimWhite: dimInk,
                qrColor: qrColor,
                isLight: style.isLight,
                portrait: portrait,
              ),
      ),
    );
  }

  Widget _buildHeaderRow(Color accent, Color badgeBg, Color badgeText, {required String badge}) {
    final role = data.roleTitle.trim().isEmpty ? 'CSC VLE' : data.roleTitle.trim();
    return Row(
      children: [
        Expanded(
          child: Text(
            role,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: accent,
              letterSpacing: 0.4,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: badgeBg,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            badge,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 8.5,
              fontWeight: FontWeight.w700,
              color: badgeText,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAvatar(Color accent, double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: accent, width: 2.4),
        color: Colors.white.withValues(alpha: 0.18),
      ),
      clipBehavior: Clip.antiAlias,
      child: data.photoBytes != null
          ? Image.memory(
              data.photoBytes!,
              width: size,
              height: size,
              fit: BoxFit.cover,
            )
          : Center(
              child: MdiIcon(
                Mdi.accountGroupOutline,
                size: size * 0.5,
                color: Colors.white.withValues(alpha: 0.8),
              ),
            ),
    );
  }

  Widget _buildSignatureTile(Color accent, {double width = 74, double height = 24}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: width,
          height: height,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(4),
          ),
          child: data.signatureBytes != null
              ? Image.memory(data.signatureBytes!, fit: BoxFit.contain)
              : Center(
                  child: Text(
                    'Signature',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 7,
                      color: Colors.black.withValues(alpha: 0.4),
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 2),
        Text(
          'Authorized',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 7.2,
            fontWeight: FontWeight.w600,
            color: accent,
          ),
        ),
      ],
    );
  }

  Widget _buildFrontFace({
    required Color accent,
    required Color badgeBg,
    required Color badgeText,
    required Color titleColor,
    required Color dimWhite,
    required Color qrColor,
    required bool isLight,
    required bool portrait,
  }) {
    final name = data.fullName.trim().isEmpty ? 'VLE Name' : data.fullName.trim();
    final idNo = data.idNumber.trim().isEmpty ? 'CSC000' : data.idNumber.trim();
    final center = data.centerName.trim().isEmpty ? 'Center Name' : data.centerName.trim();
    final badge = data.badgeLabel.trim().isEmpty ? 'Identity Card' : data.badgeLabel.trim();

    if (!portrait) {
      return Column(
        children: [
          _buildHeaderRow(accent, badgeBg, badgeText, badge: badge),
          const SizedBox(height: 8),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildAvatar(accent, 64),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: isLight
                            ? badgeBg
                            : Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        idNo,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        name,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                          height: 1.15,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        center,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      _CardInfoLine(
                        icon: Mdi.phoneOutline,
                        text: data.mobile.trim().isEmpty ? '—' : data.mobile.trim(),
                        color: dimWhite,
                      ),
                      if (data.email.trim().isNotEmpty)
                        _CardInfoLine(
                          icon: Mdi.informationOutline,
                          text: data.email.trim(),
                          color: dimWhite,
                        ),
                      if (data.address.trim().isNotEmpty)
                        _CardInfoLine(
                          icon: Mdi.storefrontOutline,
                          text: data.address.trim(),
                          color: dimWhite,
                          maxLines: 2,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            height: 1,
            color: accent.withValues(alpha: 0.25),
            margin: const EdgeInsets.only(bottom: 6),
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: SizedBox(
                  width: 34,
                  height: 34,
                  child: CustomPaint(
                    painter: _MiniQrPainter(matrix: qrMatrix, fg: qrColor),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: CustomPaint(
                    painter: _Code128Painter(bars: code128Bars, fg: qrColor),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildSignatureTile(accent),
            ],
          ),
        ],
      );
    }

    // Portrait Layout (5.4 x 8.6 cm)
    return Column(
      children: [
        _buildHeaderRow(accent, badgeBg, badgeText, badge: badge),
        const SizedBox(height: 10),
        _buildAvatar(accent, 74),
        const SizedBox(height: 8),
        Text(
          name,
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: titleColor,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
        ),
        Text(
          '$idNo  •  $center',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 9,
            fontWeight: FontWeight.w600,
            color: accent,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CardInfoLine(
                icon: Mdi.phoneOutline,
                text: data.mobile.trim().isEmpty ? '—' : data.mobile.trim(),
                color: dimWhite,
              ),
              if (data.email.trim().isNotEmpty)
                _CardInfoLine(
                  icon: Mdi.informationOutline,
                  text: data.email.trim(),
                  color: dimWhite,
                ),
              if (data.address.trim().isNotEmpty)
                _CardInfoLine(
                  icon: Mdi.storefrontOutline,
                  text: data.address.trim(),
                  color: dimWhite,
                  maxLines: 2,
                ),
            ],
          ),
        ),
        const Spacer(),
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(5),
              ),
              child: SizedBox(
                width: 46,
                height: 46,
                child: CustomPaint(
                  painter: _MiniQrPainter(matrix: qrMatrix, fg: qrColor),
                ),
              ),
            ),
            const Spacer(),
            _buildSignatureTile(accent, width: 92, height: 28),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 32,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(4),
          ),
          child: CustomPaint(
            painter: _Code128Painter(bars: code128Bars, fg: qrColor),
          ),
        ),
      ],
    );
  }

  Widget _buildBackFace(
    Color accent,
    Color badgeBg,
    Color badgeText,
    Color primaryInk,
    Color dimInk,
    bool portrait,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeaderRow(accent, badgeBg, badgeText, badge: 'Authorized'),
        Container(
          height: 1,
          color: accent.withValues(alpha: 0.28),
          margin: const EdgeInsets.symmetric(vertical: 6),
        ),
        _BackFieldRow(label: 'Issue Date', value: data.issueDate, accent: accent, ink: primaryInk),
        _BackFieldRow(label: 'Expiry Date', value: data.expiryDate, accent: accent, ink: primaryInk),
        _BackFieldRow(label: 'Helpline', value: data.helpline, accent: accent, ink: primaryInk),
        _BackFieldRow(label: 'Authority', value: data.issuingAuthority, accent: accent, ink: primaryInk),
        const SizedBox(height: 6),
        Text(
          'Terms & Conditions',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 8.5,
            fontWeight: FontWeight.w700,
            color: accent,
          ),
        ),
        const SizedBox(height: 2),
        Expanded(
          child: Text(
            data.terms.trim().isEmpty ? 'No terms specified.' : data.terms.trim(),
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: portrait ? 8.2 : 7.5,
              height: 1.32,
              color: dimInk,
            ),
            maxLines: portrait ? 7 : 4,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '◆ CSC ◆',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 8,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
            Text(
              portrait ? '5.4 cm × 8.6 cm' : '8.6 cm × 5.4 cm',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 7.5,
                fontWeight: FontWeight.w600,
                color: dimInk,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CardInfoLine extends StatelessWidget {
  final int icon;
  final String text;
  final Color color;
  final int maxLines;

  const _CardInfoLine({
    required this.icon,
    required this.text,
    required this.color,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 1.8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1.5),
            child: MdiIcon(icon, size: 9, color: color),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 8,
                color: color,
                height: 1.22,
              ),
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _BackFieldRow extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;
  final Color ink;

  const _BackFieldRow({
    required this.label,
    required this.value,
    required this.accent,
    required this.ink,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: accent.withValues(alpha: 0.14), width: 0.7),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 68,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 8,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.trim().isEmpty ? '—' : value.trim(),
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 8.2,
                fontWeight: FontWeight.w500,
                color: ink,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniQrPainter extends CustomPainter {
  final QrMatrixData matrix;
  final Color fg;

  const _MiniQrPainter({required this.matrix, required this.fg});

  @override
  void paint(Canvas canvas, Size size) {
    final count = matrix.moduleCount;
    if (count <= 0) return;
    final cell = size.width / count;
    final paint = Paint()
      ..color = fg
      ..style = PaintingStyle.fill
      ..isAntiAlias = false;
    for (var r = 0; r < count; r++) {
      for (var c = 0; c < count; c++) {
        if (!matrix.isDark(r, c)) continue;
        canvas.drawRect(
          Rect.fromLTWH(c * cell, r * cell, cell + 0.25, cell + 0.25),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MiniQrPainter old) =>
      old.matrix != matrix || old.fg != fg;
}

class _Code128Painter extends CustomPainter {
  final List<bool> bars;
  final Color fg;

  const _Code128Painter({required this.bars, required this.fg});

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    final modW = size.width / bars.length;
    final paint = Paint()
      ..color = fg
      ..style = PaintingStyle.fill
      ..isAntiAlias = false;
    for (var i = 0; i < bars.length; i++) {
      if (!bars[i]) continue;
      canvas.drawRect(
        Rect.fromLTWH(i * modW, 0, math.max(0.8, modW), size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Code128Painter old) =>
      old.bars != bars || old.fg != fg;
}

class _SignaturePadBox extends StatelessWidget {
  final List<List<SignaturePoint>> strokes;
  final Uint8List? uploadedImage;
  final ValueChanged<SignaturePoint> onStrokeStart;
  final ValueChanged<SignaturePoint> onStrokeUpdate;

  const _SignaturePadBox({
    required this.strokes,
    required this.uploadedImage,
    required this.onStrokeStart,
    required this.onStrokeUpdate,
  });

  SignaturePoint _norm(Offset local, Size size) {
    final nx = (local.dx / math.max(1.0, size.width)).clamp(0.0, 1.0).toDouble();
    final ny = (local.dy / math.max(1.0, size.height)).clamp(0.0, 1.0).toDouble();
    return SignaturePoint(nx, ny);
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return LayoutBuilder(
      builder: (_, constraints) {
        final boxSize = Size(constraints.maxWidth, 108);
        return GestureDetector(
          onPanStart: (d) => onStrokeStart(_norm(d.localPosition, boxSize)),
          onPanUpdate: (d) => onStrokeUpdate(_norm(d.localPosition, boxSize)),
          child: Container(
            height: boxSize.height,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadii.control),
              border: Border.all(color: c.lineStrong),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                if (uploadedImage != null)
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Image.memory(uploadedImage!, fit: BoxFit.contain),
                    ),
                  ),
                Positioned.fill(
                  child: CustomPaint(
                    painter: _SignaturePadPainter(strokes: strokes),
                  ),
                ),
                if (strokes.isEmpty && uploadedImage == null)
                  Center(
                    child: Text(
                      'Draw signature here with finger',
                      style: AppType.small(Colors.black45),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SignaturePadPainter extends CustomPainter {
  final List<List<SignaturePoint>> strokes;

  const _SignaturePadPainter({required this.strokes});

  @override
  void paint(Canvas canvas, Size size) {
    final guidePaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(14, size.height * 0.78),
      Offset(size.width - 14, size.height * 0.78),
      guidePaint,
    );

    final inkPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        final p = stroke.first;
        canvas.drawCircle(
          Offset(p.x * size.width, p.y * size.height),
          1.4,
          inkPaint..style = PaintingStyle.fill,
        );
        inkPaint.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()
        ..moveTo(stroke.first.x * size.width, stroke.first.y * size.height);
      for (var i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].x * size.width, stroke[i].y * size.height);
      }
      canvas.drawPath(path, inkPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePadPainter old) => true;
}

class _FieldBox extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final int maxLines;
  final TextInputType keyboardType;

  const _FieldBox({
    required this.controller,
    required this.label,
    required this.hint,
    this.maxLines = 1,
    this.keyboardType = TextInputType.text,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppType.label(c.ink)),
        const SizedBox(height: 5),
        TextField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          style: AppType.body(c.ink),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppType.small(c.faint),
            filled: true,
            fillColor: c.sunken,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
    );
  }
}

class _HeroActionChip extends StatelessWidget {
  final int icon;
  final String label;
  final VoidCallback onTap;

  const _HeroActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TapBounce(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: BrandColors.cool,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MdiIcon(icon, size: 15, color: BrandColors.crimson),
            const SizedBox(width: 5),
            Text(label, style: AppType.num(BrandColors.crimson)),
          ],
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final String text;
  final bool isError;
  final SavedFile? saved;
  final VoidCallback? onShare;
  final VoidCallback? onDownloads;
  final VoidCallback? onOpenFiles;

  const _StatusBanner({
    required this.text,
    required this.isError,
    this.saved,
    this.onShare,
    this.onDownloads,
    this.onOpenFiles,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    if (isError) {
      return Container(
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
            Expanded(child: Text(text, style: AppType.med(c.accentInk))),
          ],
        ),
      );
    }

    return GroupCard(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (saved != null)
                    DocGlyph(
                      saved!.name.toLowerCase().endsWith('.pdf')
                          ? DocKind.pdf
                          : DocKind.jpg,
                    )
                  else
                    MdiIcon(Mdi.check, size: 18, color: c.accent),
                  const SizedBox(width: 10),
                  Expanded(child: Text(text, style: AppType.med(c.ink))),
                ],
              ),
              if (saved != null) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (onDownloads != null)
                      FilterChipPill(
                        'Save to Downloads',
                        false,
                        onTap: onDownloads!,
                      ),
                    if (onShare != null)
                      FilterChipPill(
                        'Share',
                        false,
                        onTap: onShare!,
                      ),
                    if (onOpenFiles != null)
                      FilterChipPill(
                        'Files Tab',
                        false,
                        onTap: () {
                          Navigator.of(context).pop();
                          onOpenFiles?.call();
                        },
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
