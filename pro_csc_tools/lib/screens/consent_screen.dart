import 'package:flutter/material.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import 'onboarding_screen.dart';

class ConsentScreen extends StatefulWidget {
  final AppState appState;
  final VoidCallback? onAccept;
  final VoidCallback? onClose;

  const ConsentScreen({
    super.key,
    required this.appState,
    this.onAccept,
    this.onClose,
  });

  @override
  State<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<ConsentScreen> {
  late bool _showIntro;
  bool _privacyChecked = false;
  bool _termsChecked = false;
  String? _readingDoc;

  static const _privacyText = '''1. What we collect
Nothing. ProCscTools has no accounts, no analytics, no advertising and no crash reporting.

2. Where your files live
Every tool runs locally on your device (Android, iOS, macOS, or Linux). Saved PDFs stay in your app data folder.

3. Google Drive backup
Off unless you turn it on. Uses the drive.file scope so the app only sees files it created in your own Drive.

4. Permissions
Camera and photos are used only when scanning or importing images.

5. Contact
Questions: bhingesamarth@gmail.com''';

  static const _termsText = '''1. The app
ProCscTools is provided free of charge, as is, for use on your own devices.

2. Your files are your responsibility
Some operations cannot be undone: redaction removes content permanently, passwords lock files, and cropping trims pages. Keep backups of important documents.

3. Acceptable use
Do not use ProCscTools to forge signatures or alter documents unlawfully.

4. No warranty
Page detection, OCR and compression are approximate by nature. Verify outputs before relying on them.''';

  @override
  void initState() {
    super.initState();
    _showIntro = widget.onAccept != null;
  }

  @override
  Widget build(BuildContext context) {
    if (_showIntro) {
      return OnboardingScreen(
        appState: widget.appState,
        onDone: () => setState(() => _showIntro = false),
      );
    }

    final c = PaletteScope.of(context);
    if (_readingDoc != null) {
      final isPrivacy = _readingDoc == 'privacy';
      return Scaffold(
        backgroundColor: c.bg,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        isPrivacy ? 'Privacy Policy' : 'Terms & Conditions',
                        style: AppType.title(c.ink).copyWith(fontSize: 20),
                      ),
                    ),
                    IconButton(
                      icon: MdiIcon(Mdi.close, size: 22, color: c.ink),
                      onPressed: () => setState(() => _readingDoc = null),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  child: Text(
                    isPrivacy ? _privacyText : _termsText,
                    style: AppType.body(c.sub),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    const points = [
      (Mdi.cellphoneLock, 'Every tool runs locally on your device'),
      (Mdi.accountOffOutline, 'No account, no tracking, no ads'),
      (Mdi.googleDrive, 'Google Drive backup is optional'),
      (Mdi.wifiOff, 'Works offline on Android, iOS, Mac & Linux'),
    ];

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            if (widget.onClose != null)
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  icon: MdiIcon(Mdi.close, size: 22, color: c.ink),
                  onPressed: widget.onClose,
                ),
              ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      children: [
                        GlowSurface(
                          colors: c.hero,
                          radius: 26,
                          child: const SizedBox(
                            width: 84,
                            height: 84,
                            child: Center(
                              child: MdiIcon(
                                Mdi.filePdfBox,
                                size: 46,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text('ProCscTools', style: AppType.largeTitle(c.ink)),
                        const SizedBox(height: 4),
                        Text(
                          'Your documents stay private on your device.',
                          style: AppType.body(c.sub),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 28),
                        for (final p in points)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: c.sunken,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: MdiIcon(p.$1, size: 18, color: c.sub),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(p.$2, style: AppType.body(c.ink)),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                child: Column(
                  children: [
                    if (widget.onAccept != null) ...[
                      _tickRow(
                        c,
                        _privacyChecked,
                        'I have read the',
                        'Privacy Policy',
                        () => setState(() => _privacyChecked = !_privacyChecked),
                        () => setState(() => _readingDoc = 'privacy'),
                      ),
                      _tickRow(
                        c,
                        _termsChecked,
                        'I agree to the',
                        'Terms & Conditions',
                        () => setState(() => _termsChecked = !_termsChecked),
                        () => setState(() => _readingDoc = 'terms'),
                      ),
                      const SizedBox(height: 12),
                      AppBtn(
                        'Continue',
                        enabled: _privacyChecked && _termsChecked,
                        onTap: widget.onAccept,
                      ),
                    ] else ...[
                      ListTile(
                        title: Text('Privacy Policy', style: AppType.item(c.accent)),
                        onTap: () => setState(() => _readingDoc = 'privacy'),
                      ),
                      ListTile(
                        title: Text('Terms & Conditions', style: AppType.item(c.accent)),
                        onTap: () => setState(() => _readingDoc = 'terms'),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(
                      'Last updated ${StorageManager.termsUpdated}',
                      style: AppType.small(c.faint),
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

  Widget _tickRow(
    AppPalette c,
    bool value,
    String before,
    String link,
    VoidCallback toggle,
    VoidCallback open,
  ) {
    return TapBounce(
      onTap: toggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: value ? c.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: value ? c.accent : c.lineStrong,
                  width: 2,
                ),
              ),
              child: value
                  ? const MdiIcon(Mdi.check, size: 14, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 12),
            Text('$before ', style: AppType.small(c.sub)),
            GestureDetector(
              onTap: open,
              child: Text(link, style: AppType.label(c.accent)),
            ),
          ],
        ),
      ),
    );
  }
}
