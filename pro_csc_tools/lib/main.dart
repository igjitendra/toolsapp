import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import 'app/icons.dart';
import 'app/kit.dart';
import 'app/state.dart';
import 'app/theme.dart';
import 'screens/all_tools_screen.dart';
import 'screens/calculators_screen.dart';
import 'screens/consent_screen.dart';
import 'screens/erp_screen.dart';
import 'screens/farmer_color_studio_screen.dart';
import 'screens/files_screen.dart';
import 'screens/forms_docs_screen.dart';
import 'screens/home_screen.dart';
import 'screens/id_card_studio_screen.dart';
import 'screens/image_kb_studio_screen.dart';
import 'screens/images_to_pdf_screen.dart';
import 'screens/passport_photo_screen.dart';
import 'screens/photo_sign_joiner_screen.dart';
import 'screens/pvc_print_studio_screen.dart';
import 'screens/qr_studio_screen.dart';
import 'screens/quick_utilities_screen.dart';
import 'screens/resume_builder_screen.dart';
import 'screens/scanner_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/tool_screen.dart';
import 'screens/utility_makers_screen.dart';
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

const Cubic _emphCurve = Cubic(0.22, 1.0, 0.36, 1.0);

Route<void> _smoothSlideRoute(Widget page) {
  return PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 360),
    reverseTransitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (_, anim, secondary, child) {
      final curved = CurvedAnimation(parent: anim, curve: _emphCurve);
      final outCurved = CurvedAnimation(parent: secondary, curve: _emphCurve);
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.18, 0),
          end: Offset.zero,
        ).animate(curved),
        child: FadeTransition(
          opacity: Tween<double>(begin: 0.0, end: 1.0).animate(
            CurvedAnimation(parent: anim, curve: const Interval(0.0, 0.7)),
          ),
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset.zero,
              end: const Offset(-0.08, 0),
            ).animate(outCurved),
            child: child,
          ),
        ),
      );
    },
  );
}

Route<void> _modalSlideUpRoute(Widget page) {
  return PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 400),
    reverseTransitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (_, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: _emphCurve);
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 1.0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      );
    },
  );
}

class _MainShell extends StatelessWidget {
  final AppState appState;
  const _MainShell({required this.appState});

  void _openViewer(BuildContext context, String path, String name) {
    Navigator.of(context).push(
      _smoothSlideRoute(ViewerScreen(path: path, name: name)),
    );
  }

  void _openScanner(BuildContext context, {String? scanId}) {
    Navigator.of(context).push(
      _modalSlideUpRoute(
        ScannerScreen(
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
        _smoothSlideRoute(
          PassportPhotoScreen(
            appState: appState,
            onOpenViewer: (p, n) => _openViewer(context, p, n),
            onOpenFiles: () => appState.setTab(AppTab.files),
          ),
        ),
      );
      return;
    }
    if (id == 'photoSignJoiner') {
      Navigator.of(context).push(
        _smoothSlideRoute(
          PhotoSignJoinerScreen(
            appState: appState,
            onOpenViewer: (p, n) => _openViewer(context, p, n),
            onOpenFiles: () => appState.setTab(AppTab.files),
          ),
        ),
      );
      return;
    }
    if (id == 'imageKbStudio') {
      Navigator.of(context).push(
        _smoothSlideRoute(
          ImageKbStudioScreen(
            appState: appState,
            onOpenViewer: (p, n) => _openViewer(context, p, n),
            onOpenFiles: () => appState.setTab(AppTab.files),
          ),
        ),
      );
      return;
    }
    if (id == 'resumeBuilder') {
      Navigator.of(context).push(
        _smoothSlideRoute(
          ResumeBuilderScreen(
            appState: appState,
            onOpenViewer: (p, n) => _openViewer(context, p, n),
            onOpenFiles: () => appState.setTab(AppTab.files),
          ),
        ),
      );
      return;
    }
    if (id == 'pvcPrintStudio') {
      Navigator.of(context).push(
        _smoothSlideRoute(
          PvcPrintStudioScreen(
            appState: appState,
            onOpenViewer: (p, n) => _openViewer(context, p, n),
            onOpenFiles: () => appState.setTab(AppTab.files),
          ),
        ),
      );
      return;
    }
    if (id == 'cscIdCardMaker') {
      Navigator.of(context).push(
        _smoothSlideRoute(
          IdCardStudioScreen(
            appState: appState,
            onOpenViewer: (p, n) => _openViewer(context, p, n),
            onOpenFiles: () => appState.setTab(AppTab.files),
          ),
        ),
      );
      return;
    }
    if (id == 'imagesToPdf') {
      Navigator.of(context).push(
        _smoothSlideRoute(
          ImagesToPdfScreen(
            appState: appState,
            onOpenViewer: (p, n) => _openViewer(context, p, n),
            onOpenFiles: () => appState.setTab(AppTab.files),
          ),
        ),
      );
      return;
    }
    if (id == 'qrGeneratorStudio') {
      Navigator.of(context).push(
        _smoothSlideRoute(
          QrStudioScreen(
            appState: appState,
            onOpenViewer: (p, n) => _openViewer(context, p, n),
            onOpenFiles: () => appState.setTab(AppTab.files),
            onOpenQrStampTool: () {
              Navigator.of(context).pop();
              _openTool(context, 'qrPdf');
            },
          ),
        ),
      );
      return;
    }
    if (id == 'cscCalculators') {
      Navigator.of(context).push(
        _smoothSlideRoute(CalculatorsScreen(appState: appState)),
      );
      return;
    }
    if (id == 'notebookSticker' || id == 'coverLetter' || id == 'farmerDirectory') {
      final mode = switch (id) {
        'coverLetter' => UtilityMakerMode.coverLetter,
        'farmerDirectory' => UtilityMakerMode.farmerPortals,
        _ => UtilityMakerMode.stickers,
      };
      Navigator.of(context).push(
        _smoothSlideRoute(
          UtilityMakersScreen(
            appState: appState,
            initialMode: mode,
            onOpenViewer: (p, n) => _openViewer(context, p, n),
            onOpenFiles: () => appState.setTab(AppTab.files),
            onOpenTool: (tid) {
              Navigator.of(context).pop();
              _openTool(context, tid);
            },
          ),
        ),
      );
      return;
    }
    if (id == 'selfDeclaration' || id == 'cscAffidavit' || id == 'salarySlip') {
      final mode = switch (id) {
        'cscAffidavit' => FormsDocMode.affidavit,
        'salarySlip' => FormsDocMode.salarySlip,
        _ => FormsDocMode.declaration,
      };
      Navigator.of(context).push(
        _smoothSlideRoute(
          FormsDocsScreen(
            appState: appState,
            initialMode: mode,
            onOpenViewer: (p, n) => _openViewer(context, p, n),
            onOpenFiles: () => appState.setTab(AppTab.files),
          ),
        ),
      );
      return;
    }
    if (id == 'whatsappDirect' || id == 'passwordGen' || id == 'typingTest') {
      final mode = switch (id) {
        'passwordGen' => QuickUtilityMode.password,
        'typingTest' => QuickUtilityMode.typing,
        _ => QuickUtilityMode.whatsapp,
      };
      Navigator.of(context).push(
        _smoothSlideRoute(
          QuickUtilitiesScreen(
            appState: appState,
            initialMode: mode,
            onOpenFiles: () => appState.setTab(AppTab.files),
          ),
        ),
      );
      return;
    }
    if (id == 'farmerIdCard' || id == 'colorPicker') {
      Navigator.of(context).push(
        _smoothSlideRoute(
          FarmerColorStudioScreen(
            appState: appState,
            initialMode: id == 'colorPicker'
                ? FarmerColorMode.colorPicker
                : FarmerColorMode.farmerCard,
            onOpenViewer: (p, n) => _openViewer(context, p, n),
            onOpenFiles: () => appState.setTab(AppTab.files),
          ),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      _smoothSlideRoute(
        ToolScreen(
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

    final body = _AnimatedTabBody(
      activeTab: appState.activeTab,
      child: KeyedSubtree(
        key: ValueKey(appState.activeTab),
        child: switch (appState.activeTab) {
          AppTab.tools => HomeScreen(
              appState: appState,
              onOpenTool: (id, {resume = false}) => _openTool(context, id, resume: resume),
              onOpenScanner: () => _openScanner(context),
              onOpenViewer: (p, n) => _openViewer(context, p, n),
            ),
          AppTab.erp => ErpScreen(
              appState: appState,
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
        },
      ),
    );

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
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    switchInCurve: _emphCurve,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (w, anim) => SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.35),
                        end: Offset.zero,
                      ).animate(anim),
                      child: FadeTransition(opacity: anim, child: w),
                    ),
                    child: (draft != null && draftTool != null)
                        ? Padding(
                            key: ValueKey('draft-${draftTool.id}-${draft.files.length}'),
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                            child: _ResumeBar(
                              tool: draftTool,
                              fileCount: draft.files.length,
                              onOpen: () => _openTool(context, draftTool.id, resume: true),
                              onDiscard: () => appState.setDraft(null),
                            ),
                          )
                        : const SizedBox.shrink(),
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

class _AnimatedTabBody extends StatefulWidget {
  final AppTab activeTab;
  final Widget child;

  const _AnimatedTabBody({
    required this.activeTab,
    required this.child,
  });

  @override
  State<_AnimatedTabBody> createState() => _AnimatedTabBodyState();
}

class _AnimatedTabBodyState extends State<_AnimatedTabBody> {
  int _dir = 1;

  @override
  void didUpdateWidget(covariant _AnimatedTabBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeTab != widget.activeTab) {
      _dir = widget.activeTab.index >= oldWidget.activeTab.index ? 1 : -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: _emphCurve,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, anim) {
        final isIncoming = child.key == ValueKey(widget.activeTab);
        final offset = isIncoming ? Offset(0.18 * _dir, 0) : Offset(-0.14 * _dir, 0);
        return SlideTransition(
          position: Tween<Offset>(begin: offset, end: Offset.zero).animate(anim),
          child: FadeTransition(opacity: anim, child: child),
        );
      },
      child: widget.child,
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
          _sideNavItem(c, Mdi.storefrontOutline, 'CSC ERP', appState.activeTab == AppTab.erp, () => appState.setTab(AppTab.erp)),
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
      (AppTab.erp, Mdi.storefrontOutline, 'ERP'),
      (AppTab.allTools, Mdi.viewGridOutline, 'Tools'),
      (AppTab.files, Mdi.folderOutline, 'Files'),
      (AppTab.settings, Mdi.cogOutline, 'Settings'),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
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
            child: LayoutBuilder(
              builder: (_, box) {
                final activeIdx = slots.indexWhere((s) => s.$1 == activeTab);
                final idx = activeIdx < 0 ? 0 : activeIdx;
                final slotW = box.maxWidth / slots.length;
                return Stack(
                  children: [
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutBack,
                      left: slotW * idx,
                      top: 0,
                      bottom: 0,
                      width: slotW,
                      child: Container(
                        decoration: BoxDecoration(
                          color: c.accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (final slot in slots)
                          Expanded(
                            child: TapBounce(
                              scaleTo: 0.88,
                              borderRadius: BorderRadius.circular(999),
                              onTap: () => onSelectTab(slot.$1),
                              child: SizedBox(
                                height: double.infinity,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    AnimatedScale(
                                      scale: slot.$1 == activeTab ? 1.06 : 1.0,
                                      duration: const Duration(milliseconds: 200),
                                      child: MdiIcon(
                                        slot.$2,
                                        size: 18,
                                        color: slot.$1 == activeTab
                                            ? Colors.white
                                            : c.onPanel.withValues(alpha: 0.85),
                                        semanticLabel: slot.$3,
                                      ),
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
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
