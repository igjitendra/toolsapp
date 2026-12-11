import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

enum QuickUtilityMode { whatsapp, password, typing }

// Top-level isolate launcher prevents capturing `State` / `BuildContext` in AOT builds.
Future<Uint8List> _isolateBuildWaQrPng(
  String phone,
  String cc,
  String msg,
  String bizName,
) =>
    Isolate.run(
      () => buildWhatsappQrCardPng(
        rawPhone: phone,
        countryCode: cc,
        message: msg,
        businessName: bizName,
      ),
    );

class QuickUtilitiesScreen extends StatefulWidget {
  final AppState appState;
  final QuickUtilityMode initialMode;
  final VoidCallback onOpenFiles;

  const QuickUtilitiesScreen({
    super.key,
    required this.appState,
    this.initialMode = QuickUtilityMode.whatsapp,
    required this.onOpenFiles,
  });

  @override
  State<QuickUtilitiesScreen> createState() => _QuickUtilitiesScreenState();
}

class _QuickUtilitiesScreenState extends State<QuickUtilitiesScreen> {
  late QuickUtilityMode _mode;

  // ── 1. WhatsApp State ──
  final _waCcCtrl = TextEditingController(text: '91');
  final _waPhoneCtrl = TextEditingController();
  final _waMsgCtrl = TextEditingController(
    text: cscWhatsappTemplates.first.message,
  );
  final _waBizCtrl = TextEditingController(text: 'ProCsc Digital Center');
  final _waBulkCtrl = TextEditingController();
  bool _showBulk = false;
  Uint8List? _waQrPng;
  bool _qrBusy = false;

  // ── 2. Password Generator State ──
  PasswordOptions _pwdOpts = const PasswordOptions(length: 14);
  late PasswordResult _pwdCurrent;
  List<PasswordResult> _pwdBatch = const [];

  // ── 3. Typing Speed Test State ──
  int _passageIndex = 0;
  int _durationSec = 60;
  int _elapsedSec = 0;
  bool _typingRunning = false;
  bool _typingFinished = false;
  int _bestNetWpm = 0;
  Timer? _timer;
  final _typingCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _pwdCurrent = generatePassword(_pwdOpts);
    _pwdBatch = generatePasswordBatch(_pwdOpts, count: 5);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _waCcCtrl.dispose();
    _waPhoneCtrl.dispose();
    _waMsgCtrl.dispose();
    _waBizCtrl.dispose();
    _waBulkCtrl.dispose();
    _typingCtrl.dispose();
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

  void _regeneratePasswords([PasswordOptions? nextOpts]) {
    setState(() {
      if (nextOpts != null) _pwdOpts = nextOpts;
      _pwdCurrent = generatePassword(_pwdOpts);
      _pwdBatch = generatePasswordBatch(_pwdOpts, count: 5);
    });
  }

  void _wrapWaFormatting(String sym) {
    final sel = _waMsgCtrl.selection;
    final txt = _waMsgCtrl.text;
    if (sel.isValid && !sel.isCollapsed) {
      final chosen = txt.substring(sel.start, sel.end);
      final next = txt.replaceRange(sel.start, sel.end, '$sym$chosen$sym');
      _waMsgCtrl.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: sel.start + sym.length * 2 + chosen.length),
      );
    } else {
      _waMsgCtrl.text = '$txt ${sym}text$sym'.trimLeft();
    }
    setState(() {});
  }

  Future<void> _generateWaQr({bool saveFile = false}) async {
    try {
      final phone = _waPhoneCtrl.text.trim();
      final cc = _waCcCtrl.text.trim();
      final msg = _waMsgCtrl.text.trim();
      final biz = _waBizCtrl.text.trim();
      setState(() => _qrBusy = true);
      final bytes = await _isolateBuildWaQrPng(phone, cc, msg, biz);
      if (!mounted) return;
      setState(() {
        _waQrPng = bytes;
        _qrBusy = false;
      });
      if (saveFile) {
        final f = widget.appState.storage.freeFile('WhatsApp_QR', 'png', _outDir);
        await f.writeAsBytes(bytes, flush: true);
        widget.appState.storage.notifyChanged();
        _toast('Saved ${p.basename(f.path)}');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _qrBusy = false);
        _toast('$e', error: true);
      }
    }
  }

  void _startOrUpdateTyping(String val) {
    if (_typingFinished) return;
    if (!_typingRunning && val.isNotEmpty) {
      _typingRunning = true;
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        setState(() {
          _elapsedSec++;
          if (_elapsedSec >= _durationSec) {
            _finishTypingTest();
          }
        });
      });
    }
    final target = typingTestPassages[_passageIndex];
    if (val.length >= target.length) {
      _finishTypingTest();
    } else {
      setState(() {});
    }
  }

  void _finishTypingTest() {
    _timer?.cancel();
    _typingRunning = false;
    _typingFinished = true;
    final m = evaluateTypingSession(
      targetText: typingTestPassages[_passageIndex],
      typedText: _typingCtrl.text,
      elapsedSeconds: _elapsedSec > 0 ? _elapsedSec : 1,
    );
    if (m.netWpm > _bestNetWpm) {
      _bestNetWpm = m.netWpm;
    }
  }

  void _resetTyping({int? newPassage, int? newDuration}) {
    _timer?.cancel();
    setState(() {
      if (newPassage != null) _passageIndex = newPassage;
      if (newDuration != null) _durationSec = newDuration;
      _elapsedSec = 0;
      _typingRunning = false;
      _typingFinished = false;
      _typingCtrl.clear();
    });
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
            SegmentedPill<QuickUtilityMode>(
              items: const [
                (QuickUtilityMode.whatsapp, 'WhatsApp'),
                (QuickUtilityMode.password, 'Passwords'),
                (QuickUtilityMode.typing, 'Typing Test'),
              ],
              value: _mode,
              onChanged: (m) => setState(() => _mode = m),
            ),
            const SizedBox(height: 12),
            if (_mode == QuickUtilityMode.whatsapp) _buildWhatsappTab(c),
            if (_mode == QuickUtilityMode.password) _buildPasswordTab(c),
            if (_mode == QuickUtilityMode.typing) _buildTypingTab(c),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TAB 1: WHATSAPP DIRECT CHAT, CSC TEMPLATES, QR CARD & BULK
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildWhatsappTab(AppPalette c) {
    String? validUrl;
    try {
      if (_waPhoneCtrl.text.trim().isNotEmpty) {
        validUrl = buildWhatsappUrl(
          rawPhone: _waPhoneCtrl.text,
          countryCode: _waCcCtrl.text,
          message: _waMsgCtrl.text,
        );
      }
    } catch (_) {
      validUrl = null;
    }

    final bulkData = _showBulk
        ? buildWhatsappBroadcastLinks(
            _waBulkCtrl.text,
            countryCode: _waCcCtrl.text,
            message: _waMsgCtrl.text,
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GroupLabel('Direct WhatsApp Chat (No Contact Save)', first: true),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 78,
                        child: TextField(
                          controller: _waCcCtrl,
                          keyboardType: TextInputType.number,
                          style: AppType.body(c.ink),
                          decoration: const InputDecoration(
                            labelText: 'Code',
                            prefixText: '+',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _waPhoneCtrl,
                          keyboardType: TextInputType.phone,
                          style: AppType.body(c.ink),
                          decoration: const InputDecoration(
                            labelText: 'Customer Mobile Number',
                            hintText: '10-digit number',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() => _waQrPng = null),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('CSC Quick Templates', style: AppType.label(c.sub)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tpl in cscWhatsappTemplates)
                        FilterChipPill(
                          tpl.title,
                          _waMsgCtrl.text.trim() == tpl.message,
                          onTap: () => setState(() => _waMsgCtrl.text = tpl.message),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      FilterChipPill('Bold *', false, onTap: () => _wrapWaFormatting('*')),
                      const SizedBox(width: 6),
                      FilterChipPill('Italic _', false, onTap: () => _wrapWaFormatting('_')),
                      const SizedBox(width: 6),
                      FilterChipPill('Strike ~', false, onTap: () => _wrapWaFormatting('~')),
                      const Spacer(),
                      FilterChipPill('Clear', false, onTap: () => setState(() => _waMsgCtrl.clear())),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _waMsgCtrl,
                    maxLines: 3,
                    style: AppType.body(c.ink),
                    decoration: const InputDecoration(
                      labelText: 'Pre-filled Message',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  if (validUrl != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      validUrl,
                      style: AppType.small(c.accent),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AppBtn(
          'Open WhatsApp Chat',
          icon: Mdi.whatsapp,
          kind: BtnKind.accent,
          enabled: validUrl != null,
          onTap: validUrl == null ? null : () => PlatformFiles.openUrl(validUrl!),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: AppBtn(
                'Copy Link',
                icon: Mdi.clipboardListOutline,
                kind: BtnKind.secondary,
                enabled: validUrl != null,
                onTap: validUrl == null
                    ? null
                    : () {
                        Clipboard.setData(ClipboardData(text: validUrl!));
                        _toast('WhatsApp link copied');
                      },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppBtn(
                'WhatsApp QR',
                icon: Mdi.qrcode,
                kind: BtnKind.secondary,
                busy: _qrBusy,
                enabled: validUrl != null,
                onTap: validUrl == null ? null : () => _generateWaQr(saveFile: false),
              ),
            ),
          ],
        ),
        if (_waQrPng != null) ...[
          const GroupLabel('WhatsApp Chat QR Card'),
          GroupCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Image.memory(_waQrPng!, height: 220, fit: BoxFit.contain),
                    const SizedBox(height: 10),
                    AppBtn(
                      'Save QR Card PNG',
                      icon: Mdi.contentSaveOutline,
                      kind: BtnKind.primary,
                      height: 44,
                      onTap: () => _generateWaQr(saveFile: true),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
        GroupLabel(
          'Bulk Customer Broadcast Links',
          actionLabel: _showBulk ? 'Hide' : 'Show',
          onAction: () => setState(() => _showBulk = !_showBulk),
        ),
        if (_showBulk)
          GroupCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: _waBulkCtrl,
                  maxLines: 4,
                  style: AppType.body(c.ink),
                  decoration: const InputDecoration(
                    labelText: 'Numbers (one per line or comma separated)',
                    hintText: '9876543210\n9123456789',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (bulkData != null)
                for (final item in bulkData.valid)
                  ListRow(
                    title: '+${item.phone}',
                    subtitle: 'Tap to send message directly on WhatsApp',
                    leading: MdiIcon(Mdi.whatsapp, color: c.accent),
                    trailing: MdiIcon(Mdi.openInNew, size: 18, color: c.accent),
                    onTap: () => PlatformFiles.openUrl(item.url),
                  ),
            ],
          ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TAB 2: PASSWORD & CSC PIN GENERATOR
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildPasswordTab(AppPalette c) {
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
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${_pwdCurrent.strengthLabel} · ${_pwdCurrent.entropyBits.round()} bits',
                        style: AppType.caption(Colors.white),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => _regeneratePasswords(),
                      icon: const MdiIcon(Mdi.sync, color: Colors.white),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SelectableText(
                  _pwdCurrent.value,
                  style: AppType.title(Colors.white).copyWith(
                    fontSize: 21,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: AppBtn(
                        'Copy Password',
                        icon: Mdi.clipboardListOutline,
                        kind: BtnKind.primary,
                        height: 44,
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: _pwdCurrent.value));
                          _toast('Copied to clipboard');
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppBtn(
                        'New Batch',
                        icon: Mdi.sync,
                        kind: BtnKind.secondary,
                        height: 44,
                        onTap: () => _regeneratePasswords(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const GroupLabel('Quick Modes'),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            FilterChipPill(
              'Portal Strong (14)',
              !_pwdOpts.pinOnly && !_pwdOpts.pronounceable && _pwdOpts.length == 14,
              onTap: () => _regeneratePasswords(
                const PasswordOptions(length: 14, upper: true, lower: true, numbers: true, symbols: true),
              ),
            ),
            FilterChipPill(
              'Pronounceable (12)',
              !_pwdOpts.pinOnly && _pwdOpts.pronounceable,
              onTap: () => _regeneratePasswords(
                const PasswordOptions(length: 12, pronounceable: true),
              ),
            ),
            FilterChipPill(
              '4-Digit PIN',
              _pwdOpts.pinOnly && _pwdOpts.length == 4,
              onTap: () => _regeneratePasswords(
                const PasswordOptions(length: 4, pinOnly: true),
              ),
            ),
            FilterChipPill(
              '6-Digit PIN',
              _pwdOpts.pinOnly && _pwdOpts.length == 6,
              onTap: () => _regeneratePasswords(
                const PasswordOptions(length: 6, pinOnly: true),
              ),
            ),
          ],
        ),
        const GroupLabel('Customize'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('Length', style: AppType.label(c.ink)),
                      const Spacer(),
                      Text('${_pwdOpts.length} chars', style: AppType.bold(c.accent)),
                    ],
                  ),
                  Slider(
                    value: _pwdOpts.length.toDouble(),
                    min: 4,
                    max: 32,
                    divisions: 28,
                    onChanged: (v) => _regeneratePasswords(_pwdOpts.copyWith(length: v.round())),
                  ),
                ],
              ),
            ),
            if (!_pwdOpts.pinOnly) ...[
              ListRow(
                title: 'Uppercase (A–Z)',
                trailing: Switch(
                  value: _pwdOpts.upper,
                  onChanged: (v) => _tryTogglePwd(_pwdOpts.copyWith(upper: v)),
                ),
              ),
              ListRow(
                title: 'Lowercase (a–z)',
                trailing: Switch(
                  value: _pwdOpts.lower,
                  onChanged: (v) => _tryTogglePwd(_pwdOpts.copyWith(lower: v)),
                ),
              ),
              ListRow(
                title: 'Numbers (0–9)',
                trailing: Switch(
                  value: _pwdOpts.numbers,
                  onChanged: (v) => _tryTogglePwd(_pwdOpts.copyWith(numbers: v)),
                ),
              ),
              ListRow(
                title: 'Symbols (!@#\$%)',
                trailing: Switch(
                  value: _pwdOpts.symbols,
                  onChanged: (v) => _tryTogglePwd(_pwdOpts.copyWith(symbols: v)),
                ),
              ),
              ListRow(
                title: 'Avoid Ambiguous Characters (O/0/l/1)',
                trailing: Switch(
                  value: _pwdOpts.excludeSimilar,
                  onChanged: (v) => _tryTogglePwd(_pwdOpts.copyWith(excludeSimilar: v)),
                ),
              ),
            ],
          ],
        ),
        const GroupLabel('Batch Suggestions (Tap to Copy)'),
        GroupCard(
          children: [
            for (final item in _pwdBatch)
              ListRow(
                title: item.value,
                subtitle: '${item.strengthLabel} · ${item.entropyBits.round()} bits',
                leading: MdiIcon(Mdi.shieldCheckOutline, color: c.accent),
                trailing: MdiIcon(Mdi.clipboardListOutline, size: 18, color: c.sub),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: item.value));
                  _toast('Copied to clipboard');
                },
              ),
          ],
        ),
      ],
    );
  }

  void _tryTogglePwd(PasswordOptions next) {
    if (!next.pinOnly && !next.upper && !next.lower && !next.numbers && !next.symbols) {
      _toast('Keep at least one character type enabled', error: true);
      return;
    }
    _regeneratePasswords(next);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TAB 3: CPCT / SSC / CSC TYPING SPEED TEST
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildTypingTab(AppPalette c) {
    final target = typingTestPassages[_passageIndex];
    final typed = _typingCtrl.text;
    final metrics = evaluateTypingSession(
      targetText: target,
      typedText: typed,
      elapsedSeconds: _elapsedSec > 0 ? _elapsedSec : 1,
    );
    final remSec = (_durationSec - _elapsedSec).clamp(0, _durationSec).toInt();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlowSurface(
          colors: c.hero,
          radius: 18,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('NET SPEED', style: AppType.caption(Colors.white.withValues(alpha: 0.78))),
                      Text(
                        '${metrics.netWpm} WPM',
                        style: AppType.title(Colors.white).copyWith(fontSize: 25),
                      ),
                      Text(
                        'Gross: ${metrics.grossWpm} WPM · Best: $_bestNetWpm WPM',
                        style: AppType.small(Colors.white.withValues(alpha: 0.85)),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        _typingFinished ? 'DONE' : '${remSec}s',
                        style: AppType.bold(Colors.white),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Acc: ${metrics.accuracyPct.toStringAsFixed(1)}%',
                      style: AppType.label(BrandColors.cool),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final sec in const [30, 60, 120])
              FilterChipPill(
                '${sec}s',
                _durationSec == sec,
                onTap: () => _resetTyping(newDuration: sec),
              ),
            FilterChipPill(
              'Next Passage',
              false,
              onTap: () => _resetTyping(newPassage: (_passageIndex + 1) % typingTestPassages.length),
            ),
            FilterChipPill(
              'Restart',
              false,
              onTap: () => _resetTyping(),
            ),
          ],
        ),
        const GroupLabel('Practice Passage'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: RichText(
                text: TextSpan(
                  style: AppType.body(c.ink).copyWith(height: 1.55),
                  children: [
                    for (var i = 0; i < target.length; i++)
                      TextSpan(
                        text: target[i],
                        style: i < typed.length
                            ? TextStyle(
                                color: typed[i] == target[i] ? c.ink : c.accent,
                                backgroundColor: typed[i] == target[i]
                                    ? c.accentSoft
                                    : c.accent.withValues(alpha: 0.18),
                                fontWeight: FontWeight.w600,
                              )
                            : TextStyle(color: c.sub),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _typingCtrl,
                enabled: !_typingFinished,
                maxLines: 4,
                autocorrect: false,
                enableSuggestions: false,
                style: AppType.body(c.ink),
                decoration: InputDecoration(
                  labelText: _typingFinished
                      ? 'Test finished! Tap Restart above'
                      : 'Start typing the passage above (timer starts automatically)…',
                  border: const OutlineInputBorder(),
                ),
                onChanged: _startOrUpdateTyping,
              ),
            ),
            ListRow(
              title: 'Characters Typed: ${metrics.totalTyped}',
              subtitle: 'Correct: ${metrics.correctChars} · Mistakes: ${metrics.wrongChars}',
            ),
          ],
        ),
      ],
    );
  }
}
