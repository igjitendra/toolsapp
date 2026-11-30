import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

class ViewerScreen extends StatefulWidget {
  final String path;
  final String name;
  const ViewerScreen({super.key, required this.path, required this.name});

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  final PdfViewerController _controller = PdfViewerController();
  late final PdfTextSearcher _searcher = PdfTextSearcher(_controller)
    ..addListener(_onSearchChanged);
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  bool _searching = false;
  int _currentPage = 1;
  int _pageCount = 0;
  String? _password;

  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searcher.removeListener(_onSearchChanged);
    _searcher.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<String?> _askPassword() async {
    if (_password != null) {
      final pw = _password;
      _password = null;
      return pw;
    }
    if (!mounted) return null;
    return showPromptDialog(
      context,
      title: 'Password-protected PDF',
      subtitle: 'Enter the password for "${stemName(widget.name)}" to open it.',
      placeholder: 'Password',
      submitLabel: 'Open',
      obscure: true,
    );
  }

  void _showThumbnailsSheet() {
    final c = PaletteScope.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SizedBox(
        height: 460,
        child: PdfDocumentViewBuilder.file(
          widget.path,
          builder: (_, doc) {
            if (doc == null) {
              return Center(child: CircularProgressIndicator(color: c.accent));
            }
            return GridView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: doc.pages.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.68,
              ),
              itemBuilder: (_, i) {
                final active = (i + 1) == _currentPage;
                return TapBounce(
                  scaleTo: 0.94,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _controller.goToPage(pageNumber: i + 1);
                  },
                  child: Column(
                    children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: c.page,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: active ? c.accent : c.lineStrong,
                              width: active ? 2.5 : 1,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: PdfPageView(
                              document: doc,
                              pageNumber: i + 1,
                              alignment: Alignment.center,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${i + 1}',
                        style: AppType.num(active ? c.accent : c.sub),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Future<void> _jumpToPage() async {
    if (_pageCount <= 0) return;
    final typed = await showPromptDialog(
      context,
      title: 'Go to page',
      initial: '$_currentPage',
      subtitle: '1 to $_pageCount',
      placeholder: 'Page number',
      submitLabel: 'Go',
      keyboardType: TextInputType.number,
    );
    final n = int.tryParse(typed ?? '');
    if (n != null && _controller.isReady) {
      await _controller.goToPage(pageNumber: n.clamp(1, _pageCount));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: Row(
                children: _searching
                    ? [
                        IconButton(
                          icon: MdiIcon(Mdi.arrowLeft, color: c.ink),
                          onPressed: () {
                            setState(() {
                              _searching = false;
                              _searchCtrl.clear();
                            });
                            _searcher.resetTextSearch();
                          },
                        ),
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            autofocus: true,
                            style: AppType.body(c.ink),
                            decoration: InputDecoration(
                              hintText: 'Search in this PDF',
                              border: InputBorder.none,
                              hintStyle: AppType.body(c.faint),
                            ),
                            onChanged: (q) {
                              _debounce?.cancel();
                              _debounce = Timer(const Duration(milliseconds: 250), () {
                                if (q.trim().isEmpty) {
                                  _searcher.resetTextSearch();
                                } else {
                                  _searcher.startTextSearch(
                                    q.trim(),
                                    caseInsensitive: true,
                                  );
                                }
                              });
                            },
                          ),
                        ),
                        if (_searchCtrl.text.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              _searcher.matches.isEmpty
                                  ? '0'
                                  : '${(_searcher.currentIndex ?? 0) + 1}/${_searcher.matches.length}',
                              style: AppType.num(c.sub),
                            ),
                          ),
                        IconButton(
                          icon: MdiIcon(Mdi.chevronUp, color: c.ink),
                          onPressed: _searcher.matches.isEmpty
                              ? null
                              : _searcher.goToPrevMatch,
                        ),
                        IconButton(
                          icon: MdiIcon(Mdi.chevronDown, color: c.ink),
                          onPressed: _searcher.matches.isEmpty
                              ? null
                              : _searcher.goToNextMatch,
                        ),
                      ]
                    : [
                        IconButton(
                          icon: MdiIcon(Mdi.arrowLeft, color: c.ink),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        Expanded(
                          child: Text(
                            stemName(widget.name),
                            style: AppType.bold(c.ink).copyWith(fontSize: 16),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: MdiIcon(Mdi.magnify, color: c.ink),
                          onPressed: () => setState(() => _searching = true),
                        ),
                        IconButton(
                          icon: MdiIcon(Mdi.shareVariantOutline, color: c.ink),
                          onPressed: () =>
                              PlatformFiles.shareFile(widget.path, title: widget.name),
                        ),
                        IconButton(
                          icon: MdiIcon(Mdi.openInNew, color: c.ink),
                          onPressed: () => PlatformFiles.openExternally(widget.path),
                        ),
                      ],
              ),
            ),
            Expanded(
              child: Container(
                color: c.sunken,
                child: Stack(
                  children: [
                    PdfViewer.file(
                      widget.path,
                      controller: _controller,
                      passwordProvider: _askPassword,
                      params: PdfViewerParams(
                        pagePaintCallbacks: [_searcher.pageTextMatchPaintCallback],
                        onViewerReady: (doc, ctrl) {
                          if (mounted) {
                            setState(() {
                              _pageCount = doc.pages.length;
                              _currentPage = ctrl.pageNumber ?? 1;
                            });
                          }
                        },
                        onPageChanged: (page) {
                          if (mounted && page != null) {
                            setState(() => _currentPage = page);
                          }
                        },
                      ),
                    ),
                    if (_pageCount > 0)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 16,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: c.panel.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TapBounce(
                                  scaleTo: 0.94,
                                  onTap: _jumpToPage,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    child: Text(
                                      'Page $_currentPage of $_pageCount',
                                      style: AppType.label(c.onPanel),
                                    ),
                                  ),
                                ),
                                TapBounce(
                                  scaleTo: 0.9,
                                  onTap: _showThumbnailsSheet,
                                  child: Container(
                                    width: 36,
                                    height: 36,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: c.accent,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const MdiIcon(
                                      Mdi.viewGridOutline,
                                      size: 18,
                                      color: BrandColors.cherry,
                                    ),
                                  ),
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
          ],
        ),
      ),
    );
  }
}
