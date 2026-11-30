import 'package:flutter/material.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';

class OnboardingScreen extends StatefulWidget {
  final AppState appState;
  final VoidCallback onDone;

  const OnboardingScreen({
    super.key,
    required this.appState,
    required this.onDone,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pager = PageController();
  late final PageController _looks;
  int _page = 0;
  int _lookIndex = 1;
  final List<String> _pinned = [];

  static const _dark = Color(0xFF1C1C1B);
  static const _sub = Color(0xFF9B9B9B);
  static const _row = Color(0xFFF4F4F5);

  static const _looksData = [
    (
      ThemePref.light,
      Color(0xFFECE8FE),
      'LIGHT',
      'Bright pages.\nClean white paper.\nEasy daytime\nreading.',
      'Daylight',
      'Always light',
    ),
    (
      ThemePref.system,
      Color(0xFFFDDDD2),
      'AUTO',
      'Follows your system.\nLight by day,\ndark by night.\nNothing to set.',
      'Auto',
      'Matches your device',
    ),
    (
      ThemePref.dark,
      Color(0xFFDDE9E1),
      'DARK',
      'Lights down low.\nEasy on the eyes\nfor late-night\nreading.',
      'Midnight',
      'Always dark',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _lookIndex = _looksData
        .indexWhere((e) => e.$1 == widget.appState.themePref)
        .clamp(0, _looksData.length - 1);
    _looks = PageController(initialPage: _lookIndex, viewportFraction: 0.72);
  }

  @override
  void dispose() {
    _pager.dispose();
    _looks.dispose();
    super.dispose();
  }

  void _finish() {
    for (final id in _pinned) {
      if (!widget.appState.pinnedIds.contains(id)) {
        widget.appState.togglePin(id);
      }
    }
    final chosen = _looksData[_lookIndex].$1;
    if (chosen != widget.appState.themePref) {
      widget.appState.setTheme(chosen);
    }
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final labels = ['Get started', 'Continue', "That's my look"];
    final footers = [
      'No account needed. Everything runs on your device.',
      'Pin as many as you like. Change these anytime.',
      'A good fit can change. Switch anytime in Settings.',
    ];

    return PaletteScope(
      palette: lightPalette,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    PageView(
                      controller: _pager,
                      onPageChanged: (i) => setState(() => _page = i),
                      children: [
                        _buildWelcome(),
                        _buildPinTools(),
                        _buildLookPicker(),
                      ],
                    ),
                    if (_page > 0)
                      Positioned(
                        left: 12,
                        top: 8,
                        child: IconButton(
                          icon: const MdiIcon(Mdi.chevronLeft, size: 26, color: _dark),
                          onPressed: () => _pager.animateToPage(
                            _page - 1,
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOutCubic,
                          ),
                        ),
                      ),
                    if (_page < 2)
                      Positioned(
                        right: 12,
                        top: 10,
                        child: TextButton(
                          onPressed: widget.onDone,
                          child: Text('Skip', style: AppType.med(_dark)),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
                child: TapBounce(
                  scaleTo: 0.97,
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    if (_page < 2) {
                      _pager.animateToPage(
                        _page + 1,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                      );
                    } else {
                      _finish();
                    }
                  },
                  child: Container(
                    height: 56,
                    width: double.infinity,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _dark,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(labels[_page], style: AppType.button(Colors.white)),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
                child: Text(
                  footers[_page],
                  style: AppType.small(_sub),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWelcome() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset(
                'assets/icon/app_icon.jpg',
                width: 64,
                height: 64,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 12),
            Text('ProCscTools', style: AppType.title(_dark)),
            const SizedBox(height: 28),
            Wrap(
              spacing: 14,
              runSpacing: 14,
              alignment: WrapAlignment.center,
              children: [
                _stickyNote(const Color(0xFFFFF0B0), -0.04, 'More scans.\nLess paper.'),
                _stickyNote(const Color(0xFFE7E1F8), 0.04, 'merged them\nall in one.'),
                _stickyNote(const Color(0xFFFBD9D2), -0.03, 'tiny files,\nbig relief.'),
              ],
            ),
            const SizedBox(height: 36),
            Text(
              'Every PDF tool.\nAndroid, iOS, Mac & Linux.\nAll free.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Poppins',
                fontWeight: FontWeight.w500,
                fontSize: 26,
                height: 1.35,
                color: _dark,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stickyNote(Color bg, double angle, String text) {
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: 118,
        height: 112,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(4),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Center(
          child: Text(
            text,
            style: const TextStyle(
              fontFamily: 'Caveat',
              fontSize: 19,
              height: 1.15,
              color: _dark,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPinTools() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 56, 20, 8),
      child: Column(
        children: [
          Text(
            'Pin Your\nFavourite Tools',
            style: AppType.title(_dark),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            'Pinned tools sit at the top of Home.',
            style: AppType.small(_sub),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: ListView.separated(
              itemCount: allTools.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final t = allTools[i];
                final on =
                    _pinned.contains(t.id) || widget.appState.pinnedIds.contains(t.id);
                return TapBounce(
                  scaleTo: 0.98,
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    setState(() {
                      if (_pinned.contains(t.id)) {
                        _pinned.remove(t.id);
                      } else {
                        _pinned.add(t.id);
                      }
                    });
                  },
                  child: Container(
                    height: 62,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: _row,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        ToolArtTile(t.id, size: 40, bg: Colors.white),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            t.title,
                            style: AppType.item(_dark),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        MdiIcon(
                          on ? Mdi.pin : Mdi.pinOutline,
                          size: 20,
                          color: on ? BrandColors.tangerine : const Color(0xFFB4B4B6),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLookPicker() {
    final current = _looksData[_lookIndex];
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Which Look\nSuits You?',
          style: AppType.title(_dark),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 290,
          child: PageView.builder(
            controller: _looks,
            itemCount: _looksData.length,
            onPageChanged: (i) => setState(() => _lookIndex = i),
            itemBuilder: (_, i) {
              final l = _looksData[i];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: l.$2,
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(l.$3, style: AppType.caption(_dark)),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l.$4,
                        textAlign: TextAlign.center,
                        style: AppType.body(_dark).copyWith(fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        Text(current.$5, style: AppType.title(_dark).copyWith(fontSize: 22)),
        Text(current.$6, style: AppType.small(_sub)),
      ],
    );
  }
}
