import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import 'app/icons.dart';
import 'app/kit.dart';
import 'app/state.dart';
import 'app/theme.dart';
import 'screens/all_tools_screen.dart';
import 'screens/consent_screen.dart';
import 'screens/files_screen.dart';
import 'screens/home_screen.dart';
import 'screens/passport_photo_screen.dart';
import 'screens/scanner_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/tool_screen.dart';
import 'screens/viewer_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    pdfrxFlutterInitialize();
  } catch (_) {}
  final state = AppState();
  try {
    await state.init();
    runApp(ProCscToolsApp(state: state));
  } catch (e, st) {
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: SingleChildScrollView(
                child: Text('Startup error:\n$e\n\n$st'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProCscToolsApp extends StatefulWidget {
  final AppState state;
  const ProCscToolsApp({super.key, required this.state});

  @override
  State<ProCscToolsApp> createState() => _ProCscToolsAppState();
}

class _ProCscToolsAppState extends State<ProCscToolsApp> {
  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.state.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final brightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final dark = switch (widget.state.themePref) {
      ThemePref.system => brightness == Brightness.dark,
      ThemePref.light => false,
      ThemePref.dark => true,
    };
    final palette = dark ? darkPalette : lightPalette;

    return PaletteScope(
      palette: palette,
      child: MaterialApp(
        title: 'ProCscTools',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          fontFamily: 'Poppins',
          useMaterial3: true,
          brightness: dark ? Brightness.dark : Brightness.light,
          colorSchemeSeed: BrandColors.crimson,
          scaffoldBackgroundColor: palette.bg,
        ),
        home: widget.state.agreed
            ? _MainShell(appState: widget.state)
            : ConsentScreen(
                appState: widget.state,
                onAccept: widget.state.acceptTerms,
              ),
      ),
    );
  }
}

class _MainShell extends StatelessWidget {
  final AppState appState;
  const _MainShell({required this.appState});

  void _openViewer(BuildContext context, String path, String name) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ViewerScreen(path: path, name: name),
      ),
    );
  }

  void _openScanner(BuildContext context, {String? scanId}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ScannerScreen(
          appState: appState,
          scanId: scanId,
          onOpenViewer: (p, n) => _openViewer(context, p, n),
        ),
      ),
    );
  }

  void _openTool(BuildContext context, String id, {bool resume = false}) {
    if (id == 'scan') {
      _openScanner(context);
      return;
    }
    if (id == 'passportPhoto') {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PassportPhotoScreen(
            appState: appState,
            onOpenViewer: (p, n) => _openViewer(context, p, n),
            onOpenFiles: () => appState.setTab(AppTab.files),
          ),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ToolScreen(
          appState: appState,
          toolId: id,
          resume: resume,
          onOpenViewer: (p, n) => _openViewer(context, p, n),
          onOpenFiles: () => appState.setTab(AppTab.files),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final wide = MediaQuery.of(context).size.width >= 820;

    final body = switch (appState.activeTab) {
      AppTab.tools => HomeScreen(
          appState: appState,
          onOpenTool: (id, {resume = false}) => _openTool(context, id, resume: resume),
          onOpenScanner: () => _openScanner(context),
          onOpenViewer: (p, n) => _openViewer(context, p, n),
        ),
      AppTab.allTools => AllToolsScreen(
          appState: appState,
          onOpenTool: (id) => _openTool(context, id),
          onOpenScanner: () => _openScanner(context),
        ),
      AppTab.files => FilesScreen(
          appState: appState,
          onOpenViewer: (p, n) => _openViewer(context, p, n),
          onEditScan: (id) => _openScanner(context, scanId: id),
          onOpenScanner: () => _openScanner(context),
        ),
      AppTab.settings => SettingsScreen(
          appState: appState,
          onOpenScanner: () => _openScanner(context),
        ),
    };

    if (wide) {
      return Scaffold(
        backgroundColor: c.bg,
        body: SafeArea(
          child: Row(
            children: [
              _DesktopSidebar(
                appState: appState,
                onOpenScanner: () => _openScanner(context),
                onOpenDraft: (id) => _openTool(context, id, resume: true),
              ),
              Container(width: 0.7, color: c.line),
              Expanded(child: body),
            ],
          ),
        ),
      );
    }

    final draft = appState.currentDraft;
    final draftTool = draft == null ? null : toolById(draft.tool);

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            body,
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.of(context).padding.bottom + 14,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (draft != null && draftTool != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                      child: _ResumeBar(
                        tool: draftTool,
                        fileCount: draft.files.length,
                        onOpen: () => _openTool(context, draftTool.id, resume: true),
                        onDiscard: () => appState.setDraft(null),
                      ),
                    ),
                  _MobileNavPill(
                    activeTab: appState.activeTab,
                    onSelectTab: appState.setTab,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  final AppState appState;
  final VoidCallback onOpenScanner;
  final ValueChanged<String> onOpenDraft;

  const _DesktopSidebar({
    required this.appState,
    required this.onOpenScanner,
    required this.onOpenDraft,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final draft = appState.currentDraft;
    final draftTool = draft == null ? null : toolById(draft.tool);

    return Container(
      width: 230,
      color: c.surface,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset(
                  'assets/icon/app_icon.jpg',
                  width: 38,
                  height: 38,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 10),
              Text('ProCscTools', style: AppType.bold(c.ink).copyWith(fontSize: 16)),
            ],
          ),
          const SizedBox(height: 22),
          _sideNavItem(c, Mdi.homeOutline, 'Home', appState.activeTab == AppTab.tools, () => appState.setTab(AppTab.tools)),
          _sideNavItem(c, Mdi.viewGridOutline, 'All Tools', appState.activeTab == AppTab.allTools, () => appState.setTab(AppTab.allTools)),
          _sideNavItem(c, Mdi.folderOutline, 'Files', appState.activeTab == AppTab.files, () => appState.setTab(AppTab.files)),
          _sideNavItem(c, Mdi.cogOutline, 'Settings', appState.activeTab == AppTab.settings, () => appState.setTab(AppTab.settings)),
          const SizedBox(height: 16),
          AppBtn(
            'Scan Document',
            icon: Mdi.cameraPlusOutline,
            kind: BtnKind.accent,
            height: 46,
            onTap: onOpenScanner,
          ),
          const Spacer(),
          if (draft != null && draftTool != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.sunken,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Open draft', style: AppType.caption(c.sub)),
                  const SizedBox(height: 4),
                  Text(draftTool.title, style: AppType.bold(c.ink)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => appState.setDraft(null),
                        child: Text('Discard', style: AppType.small(c.sub)),
                      ),
                      const Spacer(),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: c.ink),
                        onPressed: () => onOpenDraft(draftTool.id),
                        child: Text('Open', style: AppType.small(c.onInk)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _sideNavItem(
    AppPalette c,
    int glyph,
    String label,
    bool active,
    VoidCallback onTap,
  ) {
    return TapBounce(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: active ? c.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            MdiIcon(glyph, size: 20, color: active ? c.accent : c.sub),
            const SizedBox(width: 12),
            Text(label, style: active ? AppType.bold(c.accent) : AppType.item(c.ink)),
          ],
        ),
      ),
    );
  }
}

class _ResumeBar extends StatelessWidget {
  final ToolDef tool;
  final int fileCount;
  final VoidCallback onOpen;
  final VoidCallback onDiscard;

  const _ResumeBar({
    required this.tool,
    required this.fileCount,
    required this.onOpen,
    required this.onDiscard,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return TapBounce(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(color: c.lineStrong, width: 0.8),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            ToolArtTile(tool.id, size: 42),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tool.title, style: AppType.bold(c.ink), maxLines: 1),
                  Text(
                    'Still open · ${pluralize(fileCount, 'file')}',
                    style: AppType.small(c.sub),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: onDiscard,
              child: Text('Discard', style: AppType.label(c.sub)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: c.ink,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text('Open', style: AppType.label(c.onInk)),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileNavPill extends StatelessWidget {
  final AppTab activeTab;
  final ValueChanged<AppTab> onSelectTab;

  const _MobileNavPill({
    required this.activeTab,
    required this.onSelectTab,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    const slots = <(AppTab, int, String)>[
      (AppTab.tools, Mdi.homeOutline, 'Home'),
      (AppTab.allTools, Mdi.viewGridOutline, 'All Tools'),
      (AppTab.files, Mdi.folderOutline, 'Files'),
      (AppTab.settings, Mdi.cogOutline, 'Settings'),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            height: 64,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: c.panel.withValues(alpha: c.dark ? 0.65 : 0.78),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                for (final slot in slots)
                  Expanded(
                    child: TapBounce(
                      scaleTo: 0.88,
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => onSelectTab(slot.$1),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        height: double.infinity,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: activeTab == slot.$1
                              ? c.accent
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            MdiIcon(
                              slot.$2,
                              size: slot.$1 == activeTab ? 19 : 18,
                              color: slot.$1 == activeTab
                                  ? Colors.white
                                  : c.onPanel.withValues(alpha: 0.85),
                              semanticLabel: slot.$3,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              slot.$3,
                              style: TextStyle(
                                fontFamily: 'Poppins',
                                fontSize: 10,
                                fontWeight: slot.$1 == activeTab
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: slot.$1 == activeTab
                                    ? Colors.white
                                    : c.onPanel.withValues(alpha: 0.82),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
