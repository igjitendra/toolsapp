import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

/// Full-featured offline QR & UPI Payment Generator matching
/// `procsctools.in/tools/qr-code-generator/` + Dark Red ProCscTools UI.
class QrStudioScreen extends StatefulWidget {
  final AppState appState;
  final void Function(String path, String name) onOpenViewer;
  final VoidCallback onOpenFiles;
  final VoidCallback? onOpenQrStampTool;

  const QrStudioScreen({
    super.key,
    required this.appState,
    required this.onOpenViewer,
    required this.onOpenFiles,
    this.onOpenQrStampTool,
  });

  @override
  State<QrStudioScreen> createState() => _QrStudioScreenState();
}

class _QrStudioScreenState extends State<QrStudioScreen> {
  static const List<(String, String)> _swatches = [
    ('#000000', 'Ink Black'),
    ('#B91C1C', 'Dark Red'),
    ('#2B0B10', 'Deep Wine'),
    ('#1E293B', 'Charcoal'),
    ('#0F4C81', 'Ink Navy'),
  ];

  // Form controllers
  final _urlCtrl = TextEditingController(text: 'https://procsctools.in');
  final _upiVpaCtrl = TextEditingController();
  final _upiNameCtrl = TextEditingController();
  final _upiAmountCtrl = TextEditingController();
  final _upiNoteCtrl = TextEditingController();
  final _wifiSsidCtrl = TextEditingController();
  final _wifiPassCtrl = TextEditingController();
  final _vcardNameCtrl = TextEditingController();
  final _vcardPhoneCtrl = TextEditingController();
  final _vcardEmailCtrl = TextEditingController();
  final _vcardOrgCtrl = TextEditingController();
  final _textCtrl = TextEditingController();
  final _bannerTitleCtrl = TextEditingController(text: 'SCAN TO PAY');
  final _bannerSubCtrl = TextEditingController();

  QrStudioConfig _cfg = const QrStudioConfig(
    type: QrContentType.url,
    fgHex: '#000000',
    sizePx: 520,
    errLevel: QrErrLevel.m,
  );
  String _wifiSec = 'WPA';
  bool _hideWifiPass = true;

  String? _activePayload;
  QrMatrixData? _matrix;
  String? _errorMsg;
  String? _statusMsg;
  SavedFile? _lastSaved;
  bool _busy = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _regenerate(silent: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [
      _urlCtrl,
      _upiVpaCtrl,
      _upiNameCtrl,
      _upiAmountCtrl,
      _upiNoteCtrl,
      _wifiSsidCtrl,
      _wifiPassCtrl,
      _vcardNameCtrl,
      _vcardPhoneCtrl,
      _vcardEmailCtrl,
      _vcardOrgCtrl,
      _textCtrl,
      _bannerTitleCtrl,
      _bannerSubCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 160), () {
      if (mounted) _regenerate(silent: true);
    });
  }

  String? _tryBuildPayload({bool throwOnError = false}) {
    try {
      return switch (_cfg.type) {
        QrContentType.url => buildUrlQrPayload(_urlCtrl.text),
        QrContentType.upi => buildUpiQrPayload(
            vpa: _upiVpaCtrl.text,
            payeeName: _upiNameCtrl.text,
            amountPaise: parseQrAmountPaise(_upiAmountCtrl.text),
            note: _upiNoteCtrl.text,
          ),
        QrContentType.wifi => buildWifiQrPayload(
            ssid: _wifiSsidCtrl.text,
            password: _wifiPassCtrl.text,
            security: _wifiSec,
          ),
        QrContentType.vcard => buildVcardQrPayload(
            fullName: _vcardNameCtrl.text,
            phone: _vcardPhoneCtrl.text,
            email: _vcardEmailCtrl.text,
            organization: _vcardOrgCtrl.text,
          ),
        QrContentType.text => buildPlainTextQrPayload(_textCtrl.text),
      };
    } on UserError catch (e) {
      if (throwOnError) rethrow;
      return null;
    }
  }

  void _regenerate({bool silent = false}) {
    try {
      final payload = _tryBuildPayload(throwOnError: !silent);
      if (payload == null) {
        setState(() {
          _activePayload = null;
          _matrix = null;
          if (!silent) _errorMsg = 'Fill in the required fields first.';
        });
        return;
      }
      final m = buildQrMatrix(payload, _cfg.effectiveErrLevel);
      setState(() {
        _activePayload = payload;
        _matrix = m;
        _errorMsg = null;
        if (!silent) _statusMsg = 'QR code updated.';
      });
    } on UserError catch (e) {
      setState(() {
        _errorMsg = e.message;
        _statusMsg = null;
      });
    }
  }

  QrStudioConfig _effectiveConfig() => _cfg.copyWith(
        bannerTitle: _bannerTitleCtrl.text.trim(),
        bannerSubtitle: _bannerSubCtrl.text.trim().isNotEmpty
            ? _bannerSubCtrl.text.trim()
            : (_cfg.type == QrContentType.upi ? _upiVpaCtrl.text.trim() : ''),
      );

  String _suggestFileName() {
    final prefix = switch (_cfg.type) {
      QrContentType.upi => () {
          final name = cleanFileName(_upiNameCtrl.text.trim());
          return name.isNotEmpty ? 'UPI-QR-$name' : 'UPI-Payment-QR';
        }(),
      QrContentType.wifi => () {
          final ssid = cleanFileName(_wifiSsidCtrl.text.trim());
          return ssid.isNotEmpty ? 'WiFi-QR-$ssid' : 'WiFi-QR';
        }(),
      QrContentType.vcard => () {
          final who = cleanFileName(_vcardNameCtrl.text.trim());
          return who.isNotEmpty ? 'Contact-QR-$who' : 'Contact-vCard-QR';
        }(),
      QrContentType.url => 'Website-QR',
      QrContentType.text => 'Text-QR',
    };
    return prefix;
  }

  Future<void> _exportPng({bool shareAfter = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _errorMsg = null;
      _statusMsg = null;
    });
    try {
      final payload = _tryBuildPayload(throwOnError: true)!;
      final cfg = _effectiveConfig();
      final bytes = renderQrPngBytes(payload, cfg);
      final saved = widget.appState.storage.saveBytes(_suggestFileName(), 'png', bytes);
      if (!mounted) return;
      setState(() {
        _activePayload = payload;
        _matrix = buildQrMatrix(payload, cfg.effectiveErrLevel);
        _lastSaved = saved;
        _statusMsg = 'Saved ${saved.name} (${formatSize(saved.size)})';
      });
      if (shareAfter) {
        await PlatformFiles.shareFile(saved.path, title: saved.name);
      }
    } catch (e) {
      if (mounted) setState(() => _errorMsg = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportSvg() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _errorMsg = null;
      _statusMsg = null;
    });
    try {
      final payload = _tryBuildPayload(throwOnError: true)!;
      final cfg = _effectiveConfig();
      final svg = buildQrSvg(payload, cfg);
      final bytes = Uint8List.fromList(utf8.encode(svg));
      final saved = widget.appState.storage.saveBytes(_suggestFileName(), 'svg', bytes);
      if (!mounted) return;
      setState(() {
        _lastSaved = saved;
        _statusMsg = 'Saved vector ${saved.name} (${formatSize(saved.size)})';
      });
    } catch (e) {
      if (mounted) setState(() => _errorMsg = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPdfPoster() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _errorMsg = null;
      _statusMsg = null;
    });
    try {
      final payload = _tryBuildPayload(throwOnError: true)!;
      final cfg = _effectiveConfig();
      final bytes = await buildQrPosterPdfBytes(payload, cfg);
      final saved = widget.appState.storage.saveBytes('${_suggestFileName()}-Poster', 'pdf', bytes);
      if (!mounted) return;
      setState(() {
        _lastSaved = saved;
        _statusMsg = 'Saved ${saved.name} (${formatSize(saved.size)})';
      });
      widget.onOpenViewer(saved.path, saved.name);
    } catch (e) {
      if (mounted) setState(() => _errorMsg = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickCustomLogo() async {
    final picked = await PlatformFiles.pickImages(multi: false);
    if (picked.isEmpty || !mounted) return;
    final bytes = await File(picked.first.path).readAsBytes();
    if (!mounted) return;
    setState(() {
      _cfg = _cfg.copyWith(logoKind: QrLogoKind.custom, customLogoBytes: bytes);
    });
    _regenerate(silent: true);
  }

  Future<void> _pickCustomColor() async {
    final c = PaletteScope.of(context);
    final hexCtrl = TextEditingController(text: _cfg.fgHex);
    var hsv = HSVColor.fromColor(_hexToColor(_cfg.fgHex));

    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final preview = hsv.toColor();
          final hex =
              '#${preview.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
          return AlertDialog(
            backgroundColor: c.surface,
            title: Text('Custom QR Color', style: AppType.bold(c.ink)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 52,
                    width: double.infinity,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: preview,
                      borderRadius: BorderRadius.circular(AppRadii.control),
                    ),
                    child: Text(hex, style: AppType.bold(Colors.white)),
                  ),
                  const SizedBox(height: 12),
                  _ColorChannelSlider(
                    label: 'Hue',
                    value: hsv.hue,
                    max: 360,
                    activeColor: preview,
                    onChanged: (v) => setDlg(() {
                      hsv = hsv.withHue(v);
                      hexCtrl.text =
                          '#${hsv.toColor().toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
                    }),
                  ),
                  _ColorChannelSlider(
                    label: 'Saturation',
                    value: hsv.saturation,
                    max: 1,
                    activeColor: preview,
                    onChanged: (v) => setDlg(() {
                      hsv = hsv.withSaturation(v);
                      hexCtrl.text =
                          '#${hsv.toColor().toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
                    }),
                  ),
                  _ColorChannelSlider(
                    label: 'Brightness',
                    value: hsv.value,
                    max: 0.85,
                    activeColor: preview,
                    onChanged: (v) => setDlg(() {
                      hsv = hsv.withValue(v);
                      hexCtrl.text =
                          '#${hsv.toColor().toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
                    }),
                  ),
                  TextField(
                    controller: hexCtrl,
                    decoration: const InputDecoration(labelText: 'Hex Color (#RRGGBB)'),
                    onChanged: (v) {
                      final clean = v.trim().replaceFirst('#', '');
                      if (clean.length == 6) {
                        final parsed = int.tryParse('FF$clean', radix: 16);
                        if (parsed != null) {
                          setDlg(() => hsv = HSVColor.fromColor(Color(parsed)));
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text('Cancel', style: AppType.label(c.sub)),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(hex),
                child: Text('Apply', style: AppType.label(c.accent)),
              ),
            ],
          );
        },
      ),
    );
    hexCtrl.dispose();
    if (chosen != null && mounted) {
      setState(() => _cfg = _cfg.copyWith(fgHex: chosen));
    }
  }

  Future<void> _copyPayload() async {
    final p = _activePayload ?? _tryBuildPayload();
    if (p == null) {
      setState(() => _errorMsg = 'Nothing valid to copy yet.');
      return;
    }
    await Clipboard.setData(ClipboardData(text: p));
    if (mounted) {
      setState(() {
        _errorMsg = null;
        _statusMsg = 'QR data copied to clipboard.';
      });
    }
  }

  void _resetAll() {
    setState(() {
      _urlCtrl.text = 'https://procsctools.in';
      _upiVpaCtrl.clear();
      _upiNameCtrl.clear();
      _upiAmountCtrl.clear();
      _upiNoteCtrl.clear();
      _wifiSsidCtrl.clear();
      _wifiPassCtrl.clear();
      _vcardNameCtrl.clear();
      _vcardPhoneCtrl.clear();
      _vcardEmailCtrl.clear();
      _vcardOrgCtrl.clear();
      _textCtrl.clear();
      _bannerTitleCtrl.text = 'SCAN TO PAY';
      _bannerSubCtrl.clear();
      _wifiSec = 'WPA';
      _cfg = const QrStudioConfig(type: QrContentType.url);
      _errorMsg = null;
      _statusMsg = null;
      _lastSaved = null;
    });
    _regenerate(silent: true);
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
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: BackHeader(
                      'Tools',
                      onBack: () => Navigator.of(context).pop(),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Reset fields',
                    onPressed: _resetAll,
                    icon: MdiIcon(Mdi.restore, size: 22, color: c.accent),
                  ),
                ],
              ),
            ),
            Expanded(
              child: wide
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 6,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.only(right: 14, bottom: 24),
                              child: _buildFormColumn(c),
                            ),
                          ),
                          Expanded(
                            flex: 5,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.only(left: 10, bottom: 24),
                              child: _buildPreviewColumn(c),
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 36),
                      children: [
                        GlowSurface(
                          colors: c.hero,
                          radius: AppRadii.card,
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Row(
                              children: [
                                const ToolArtTile(
                                  'qrGeneratorStudio',
                                  size: 54,
                                  bg: BrandColors.cool,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'QR & UPI Studio',
                                        style: AppType.title(Colors.white).copyWith(fontSize: 21),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'UPI Pay, WiFi, URL, vCard & A4 Standee PDF offline.',
                                        style: AppType.small(BrandColors.cool),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _buildPreviewColumn(c),
                        const SizedBox(height: 18),
                        _buildFormColumn(c),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewColumn(AppPalette c) {
    final eff = _effectiveConfig();
    final fgColor = _hexToColor(eff.fgHex);
    final ready = _matrix != null && _activePayload != null;
    final subBanner = eff.bannerSubtitle.trim().isNotEmpty
        ? eff.bannerSubtitle.trim()
        : (_cfg.type == QrContentType.upi ? _upiVpaCtrl.text.trim() : '');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(color: c.lineStrong),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Text('Live QR Preview', style: AppType.bold(c.ink)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: ready ? c.accentSoft : c.sunken,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      ready ? 'Ready · ${eff.sizePx}px' : 'Waiting',
                      style: AppType.label(ready ? c.accentInk : c.sub).copyWith(fontSize: 11.5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: 230,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadii.group),
                  border: Border.all(color: c.lineStrong),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x18000000),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: ready
                            ? Stack(
                                alignment: Alignment.center,
                                children: [
                                  CustomPaint(
                                    size: Size.infinite,
                                    painter: _QrMatrixPainter(
                                      matrix: _matrix!,
                                      fgColor: fgColor,
                                    ),
                                  ),
                                  if (eff.hasLogo)
                                    _CenterLogoBadge(
                                      cfg: eff,
                                      fgColor: fgColor,
                                    ),
                                ],
                              )
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  MdiIcon(Mdi.qrcode, size: 48, color: c.faint),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Fill required details below',
                                    style: AppType.small(c.sub),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                      ),
                    ),
                    if (eff.showBanner)
                      Container(
                        width: double.infinity,
                        color: fgColor,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                        child: Column(
                          children: [
                            Text(
                              eff.bannerTitle.trim().isEmpty
                                  ? 'SCAN TO PAY'
                                  : eff.bannerTitle.trim(),
                              style: AppType.bold(Colors.white).copyWith(fontSize: 13),
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (subBanner.isNotEmpty)
                              Text(
                                subBanner,
                                style: AppType.small(Colors.white.withValues(alpha: 0.9))
                                    .copyWith(fontSize: 11),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: AppBtn(
                      'Save PNG',
                      icon: Mdi.imageOutline,
                      kind: BtnKind.accent,
                      height: 44,
                      enabled: !_busy,
                      onTap: () => _exportPng(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppBtn(
                      'Save SVG',
                      icon: Mdi.codeTags,
                      kind: BtnKind.primary,
                      height: 44,
                      enabled: !_busy,
                      onTap: _exportSvg,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: AppBtn(
                      'Print PDF',
                      icon: Mdi.filePdfBox,
                      kind: BtnKind.secondary,
                      height: 44,
                      enabled: !_busy,
                      onTap: _exportPdfPoster,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppBtn(
                      'Share QR',
                      icon: Mdi.shareVariantOutline,
                      kind: BtnKind.secondary,
                      height: 44,
                      enabled: !_busy,
                      onTap: () => _exportPng(shareAfter: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilterChipPill(
                    'Copy QR Data',
                    false,
                    onTap: _copyPayload,
                  ),
                  if (widget.onOpenQrStampTool != null)
                    FilterChipPill(
                      'Stamp on PDF',
                      false,
                      onTap: widget.onOpenQrStampTool!,
                    ),
                ],
              ),
            ],
          ),
        ),
        if (_errorMsg != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.accentSoft,
              borderRadius: BorderRadius.circular(AppRadii.control),
              border: Border.all(color: c.accent.withValues(alpha: 0.4)),
            ),
            child: Text(_errorMsg!, style: AppType.small(c.accentInk)),
          ),
        ],
        if (_statusMsg != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(AppRadii.control),
              border: Border.all(color: c.lineStrong),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    MdiIcon(Mdi.check, size: 18, color: c.accent),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_statusMsg!, style: AppType.med(c.ink))),
                  ],
                ),
                if (_lastSaved != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (_lastSaved!.name.toLowerCase().endsWith('.pdf'))
                        FilterChipPill(
                          'Open PDF',
                          true,
                          onTap: () => widget.onOpenViewer(_lastSaved!.path, _lastSaved!.name),
                        ),
                      FilterChipPill(
                        'Save to Downloads',
                        false,
                        onTap: () async {
                          final msg = await PlatformFiles.saveToDevice(_lastSaved!);
                          if (mounted) setState(() => _statusMsg = msg);
                        },
                      ),
                      FilterChipPill(
                        'Open Files',
                        false,
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.onOpenFiles();
                        },
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFormColumn(AppPalette c) {
    const types = [
      (QrContentType.url, 'URL'),
      (QrContentType.upi, 'UPI Pay'),
      (QrContentType.wifi, 'WiFi'),
      (QrContentType.vcard, 'vCard'),
      (QrContentType.text, 'Text'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupLabel('1. QR Type'),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final item in types) ...[
                FilterChipPill(
                  item.$2,
                  _cfg.type == item.$1,
                  onTap: () {
                    setState(() {
                      _cfg = _cfg.copyWith(type: item.$1);
                      _errorMsg = null;
                    });
                    _regenerate(silent: true);
                  },
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        const GroupLabel('2. Enter Details'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  ..._buildFieldsForType(c),
                  const SizedBox(height: 12),
                  AppBtn(
                    'Generate QR Code Now',
                    icon: Mdi.qrcode,
                    kind: BtnKind.accent,
                    height: 46,
                    onTap: () => _regenerate(silent: false),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const GroupLabel('3. Custom Styling & Branding'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('QR Color', style: AppType.bold(c.ink)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final s in _swatches)
                        TapBounce(
                          scaleTo: 0.9,
                          onTap: () => setState(() => _cfg = _cfg.copyWith(fgHex: s.$1)),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: _hexToColor(s.$1),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _cfg.fgHex.toUpperCase() == s.$1
                                    ? c.accent
                                    : c.lineStrong,
                                width: _cfg.fgHex.toUpperCase() == s.$1 ? 3 : 1.5,
                              ),
                            ),
                            child: _cfg.fgHex.toUpperCase() == s.$1
                                ? const Center(
                                    child: MdiIcon(Mdi.check, size: 16, color: Colors.white),
                                  )
                                : null,
                          ),
                        ),
                      TapBounce(
                        scaleTo: 0.92,
                        onTap: _pickCustomColor,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: c.sunken,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: c.lineStrong),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              MdiIcon(Mdi.brush, size: 16, color: c.accent),
                              const SizedBox(width: 5),
                              Text('Custom', style: AppType.label(c.ink)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text('Center Logo Badge', style: AppType.bold(c.ink)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChipPill(
                        'None',
                        _cfg.logoKind == QrLogoKind.none,
                        onTap: () {
                          setState(() => _cfg = _cfg.copyWith(logoKind: QrLogoKind.none));
                          _regenerate(silent: true);
                        },
                      ),
                      FilterChipPill(
                        'CSC Badge',
                        _cfg.logoKind == QrLogoKind.cscCrown,
                        onTap: () {
                          setState(
                            () => _cfg = _cfg.copyWith(logoKind: QrLogoKind.cscCrown),
                          );
                          _regenerate(silent: true);
                        },
                      ),
                      FilterChipPill(
                        'UPI Badge',
                        _cfg.logoKind == QrLogoKind.upiBadge,
                        onTap: () {
                          setState(
                            () => _cfg = _cfg.copyWith(logoKind: QrLogoKind.upiBadge),
                          );
                          _regenerate(silent: true);
                        },
                      ),
                      FilterChipPill(
                        'Pick Image',
                        _cfg.logoKind == QrLogoKind.custom,
                        onTap: _pickCustomLogo,
                      ),
                    ],
                  ),
                  if (_cfg.hasLogo) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Logo active — Error Correction locked to H (30%) for reliable scanning.',
                      style: AppType.small(c.accentInk),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text('Resolution', style: AppType.bold(c.ink)),
                      const Spacer(),
                      Text('${_cfg.sizePx} × ${_cfg.sizePx} px', style: AppType.num(c.accent)),
                    ],
                  ),
                  Slider(
                    value: _cfg.sizePx.toDouble(),
                    min: 240,
                    max: 1200,
                    divisions: 16,
                    activeColor: c.accent,
                    onChanged: (v) => setState(
                      () => _cfg = _cfg.copyWith(sizePx: v.round().clamp(240, 1200).toInt()),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('Error Correction Level', style: AppType.bold(c.ink)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final lvl in [
                        (QrErrLevel.l, 'L (7%)'),
                        (QrErrLevel.m, 'M (15%)'),
                        (QrErrLevel.q, 'Q (25%)'),
                        (QrErrLevel.h, 'H (30%)'),
                      ])
                        FilterChipPill(
                          lvl.$2,
                          _cfg.effectiveErrLevel == lvl.$1,
                          onTap: () {
                            if (_cfg.hasLogo && lvl.$1 != QrErrLevel.h) {
                              setState(
                                () => _statusMsg =
                                    'Remove center logo to use levels below H (30%).',
                              );
                              return;
                            }
                            setState(() => _cfg = _cfg.copyWith(errLevel: lvl.$1));
                            _regenerate(silent: true);
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
            ListRow(
              title: 'Shop Standee Poster Frame',
              subtitle: 'Adds shop header & UPI/URL footer cleanly for printing',
              trailing: Switch(
                value: _cfg.showBanner,
                activeThumbColor: c.accent,
                onChanged: (v) => setState(() => _cfg = _cfg.copyWith(showBanner: v)),
              ),
              onTap: () => setState(
                () => _cfg = _cfg.copyWith(showBanner: !_cfg.showBanner),
              ),
            ),
            if (_cfg.showBanner)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                child: Column(
                  children: [
                    TextField(
                      controller: _bannerTitleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Poster Header (e.g. SCAN TO PAY)',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _bannerSubCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Shop Name / Sub-label (optional)',
                        hintText: 'Pal CSC Center',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  List<Widget> _buildFieldsForType(AppPalette c) {
    switch (_cfg.type) {
      case QrContentType.url:
        return [
          TextField(
            controller: _urlCtrl,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Website URL / Link *',
              hintText: 'https://procsctools.in',
            ),
            onChanged: (_) => _scheduleRefresh(),
          ),
        ];
      case QrContentType.upi:
        return [
          TextField(
            controller: _upiVpaCtrl,
            decoration: const InputDecoration(
              labelText: 'UPI ID / VPA *',
              hintText: '6387617678@paytm',
            ),
            onChanged: (_) => _scheduleRefresh(),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _upiNameCtrl,
            decoration: const InputDecoration(
              labelText: 'Payee / Shop Name *',
              hintText: 'Pal CSC Center',
            ),
            onChanged: (_) => _scheduleRefresh(),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _upiAmountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Amount (Optional ₹)',
                    hintText: '500',
                  ),
                  onChanged: (_) => _scheduleRefresh(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _upiNoteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Note (Optional)',
                    hintText: 'CSC Fee',
                  ),
                  onChanged: (_) => _scheduleRefresh(),
                ),
              ),
            ],
          ),
        ];
      case QrContentType.wifi:
        return [
          TextField(
            controller: _wifiSsidCtrl,
            decoration: const InputDecoration(
              labelText: 'Network Name (SSID) *',
              hintText: 'Pal_CSC_WiFi',
            ),
            onChanged: (_) => _scheduleRefresh(),
          ),
          const SizedBox(height: 10),
          if (_wifiSec != 'nopass') ...[
            TextField(
              controller: _wifiPassCtrl,
              obscureText: _hideWifiPass,
              decoration: InputDecoration(
                labelText: 'WiFi Password',
                suffixIcon: IconButton(
                  icon: MdiIcon(
                    _hideWifiPass ? Mdi.eyeOutline : Mdi.eyeOffOutline,
                    size: 20,
                    color: c.accent,
                  ),
                  onPressed: () => setState(() => _hideWifiPass = !_hideWifiPass),
                ),
              ),
              onChanged: (_) => _scheduleRefresh(),
            ),
            const SizedBox(height: 10),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final sec in [
                  ('WPA', 'WPA / WPA2'),
                  ('WEP', 'WEP'),
                  ('nopass', 'Open (No Password)'),
                ])
                  FilterChipPill(
                    sec.$2,
                    _wifiSec == sec.$1,
                    onTap: () {
                      setState(() => _wifiSec = sec.$1);
                      _scheduleRefresh();
                    },
                  ),
              ],
            ),
          ),
        ];
      case QrContentType.vcard:
        return [
          TextField(
            controller: _vcardNameCtrl,
            decoration: const InputDecoration(
              labelText: 'Full Name *',
              hintText: 'Ramesh Kumar',
            ),
            onChanged: (_) => _scheduleRefresh(),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _vcardPhoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Mobile Number',
              hintText: '+91 98765 43210',
            ),
            onChanged: (_) => _scheduleRefresh(),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _vcardEmailCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email Address',
              hintText: 'ramesh@gmail.com',
            ),
            onChanged: (_) => _scheduleRefresh(),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _vcardOrgCtrl,
            decoration: const InputDecoration(
              labelText: 'Organization / Shop',
              hintText: 'Pal CSC Center',
            ),
            onChanged: (_) => _scheduleRefresh(),
          ),
        ];
      case QrContentType.text:
        return [
          TextField(
            controller: _textCtrl,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Text Message / Content *',
              hintText: 'Enter any message, ID, address, or portal note...',
            ),
            onChanged: (_) => _scheduleRefresh(),
          ),
        ];
    }
  }

  Color _hexToColor(String hex) {
    final clean = hex.replaceFirst('#', '').trim();
    if (clean.length != 6) return Colors.black;
    return Color(int.tryParse('FF$clean', radix: 16) ?? 0xFF000000);
  }
}

class _QrMatrixPainter extends CustomPainter {
  final QrMatrixData matrix;
  final Color fgColor;

  const _QrMatrixPainter({required this.matrix, required this.fgColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = fgColor
      ..style = PaintingStyle.fill;
    final cell = size.width / matrix.moduleCount;
    for (var r = 0; r < matrix.moduleCount; r++) {
      for (var c = 0; c < matrix.moduleCount; c++) {
        if (!matrix.isDark(r, c)) continue;
        canvas.drawRect(
          Rect.fromLTWH(c * cell, r * cell, cell + 0.3, cell + 0.3),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrMatrixPainter old) =>
      old.matrix != matrix || old.fgColor != fgColor;
}

class _CenterLogoBadge extends StatelessWidget {
  final QrStudioConfig cfg;
  final Color fgColor;

  const _CenterLogoBadge({required this.cfg, required this.fgColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: fgColor, width: 1.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: cfg.logoKind == QrLogoKind.custom && cfg.customLogoBytes != null
          ? ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.memory(cfg.customLogoBytes!, fit: BoxFit.cover),
            )
          : Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: cfg.logoKind == QrLogoKind.cscCrown
                    ? BrandColors.crimson
                    : fgColor,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                cfg.logoKind == QrLogoKind.cscCrown ? 'CSC' : 'UPI',
                style: AppType.bold(Colors.white).copyWith(fontSize: 11),
              ),
            ),
    );
  }
}

class _ColorChannelSlider extends StatelessWidget {
  final String label;
  final double value;
  final double max;
  final Color activeColor;
  final ValueChanged<double> onChanged;

  const _ColorChannelSlider({
    required this.label,
    required this.value,
    required this.max,
    required this.activeColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Row(
      children: [
        SizedBox(width: 74, child: Text(label, style: AppType.small(c.sub))),
        Expanded(
          child: Slider(
            value: value.clamp(0.0, max).toDouble(),
            min: 0,
            max: max,
            activeColor: activeColor,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
