import 'package:flutter/material.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';

enum _ToolFilter {
  all('All'),
  pinned('Pinned'),
  singlePdf('Single PDF'),
  multiPdf('Multi-PDF'),
  images('Images'),
  editors('Editors');

  final String label;
  const _ToolFilter(this.label);
}

enum _ToolSort {
  category('Category'),
  az('A–Z'),
  pinnedFirst('Pinned first');

  final String label;
  const _ToolSort(this.label);
}

class AllToolsScreen extends StatefulWidget {
  final AppState appState;
  final void Function(String toolId) onOpenTool;
  final VoidCallback onOpenScanner;

  const AllToolsScreen({
    super.key,
    required this.appState,
    required this.onOpenTool,
    required this.onOpenScanner,
  });

  @override
  State<AllToolsScreen> createState() => _AllToolsScreenState();
}

class _AllToolsScreenState extends State<AllToolsScreen> {
  final _searchCtrl = TextEditingController();
  int _selectedCategory = -1; // -1 = all categories
  _ToolFilter _filter = _ToolFilter.all;
  _ToolSort _sort = _ToolSort.category;
  bool _listView = false;

  static const _editorIds = {
    'cscIdCardMaker',
    'organize',
    'crop',
    'fillSign',
    'redact',
    'watermark',
    'metadata',
    'qrGeneratorStudio',
    'photoSignJoiner',
    'imageKbStudio',
    'resumeBuilder',
    'pvcPrintStudio',
    'cscCalculators',
    'notebookSticker',
    'coverLetter',
    'farmerDirectory',
    'selfDeclaration',
    'cscAffidavit',
    'salarySlip',
    'whatsappDirect',
    'passwordGen',
    'typingTest',
    'farmerIdCard',
    'colorPicker',
    'workflow',
  };

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _matchesQuery(ToolDef t, List<String> tokens) {
    if (tokens.isEmpty) return true;
    final cat = toolSections[t.section];
    final haystack = '${t.title} ${t.desc} $cat'.toLowerCase();
    return tokens.every(haystack.contains);
  }

  bool _matchesFilter(ToolDef t) {
    final pinned = widget.appState.pinnedIds;
    return switch (_filter) {
      _ToolFilter.all => true,
      _ToolFilter.pinned => pinned.contains(t.id),
      _ToolFilter.singlePdf => t.input == ToolInputKind.pdf,
      _ToolFilter.multiPdf => t.input == ToolInputKind.pdfs,
      _ToolFilter.images => t.input == ToolInputKind.images,
      _ToolFilter.editors => _editorIds.contains(t.id),
    };
  }

  List<ToolDef> _filteredTools() {
    final tokens = _searchCtrl.text
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();

    final out = allTools.where((t) {
      if (_selectedCategory != -1 && t.section != _selectedCategory) return false;
      if (!_matchesFilter(t)) return false;
      return _matchesQuery(t, tokens);
    }).toList();

    final pinned = widget.appState.pinnedIds;
    switch (_sort) {
      case _ToolSort.category:
        break;
      case _ToolSort.az:
        out.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case _ToolSort.pinnedFirst:
        out.sort((a, b) {
          final pa = pinned.contains(a.id) ? 0 : 1;
          final pb = pinned.contains(b.id) ? 0 : 1;
          if (pa != pb) return pa.compareTo(pb);
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
    }
    return out;
  }

  void _resetFilters() {
    setState(() {
      _searchCtrl.clear();
      _selectedCategory = -1;
      _filter = _ToolFilter.all;
      _sort = _ToolSort.category;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final items = _filteredTools();
    final pinnedTools = widget.appState.pinnedIds
        .map(toolById)
        .whereType<ToolDef>()
        .toList();
    final hasActiveFilters = _searchCtrl.text.trim().isNotEmpty ||
        _selectedCategory != -1 ||
        _filter != _ToolFilter.all;

    return AppRefreshIndicator(
      onRefresh: () => widget.appState.reloadWorkspace(syncDrive: false),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 140),
        children: [
          Row(
            children: [
              Expanded(child: Text('All Tools', style: AppType.largeTitle(c.ink))),
              HeaderReloadButton(
                onReload: () => widget.appState.reloadWorkspace(syncDrive: false),
                busy: widget.appState.refreshing,
                tooltip: 'Refresh Tools',
              ),
              const SizedBox(width: 8),
              HeaderScanButton(onTap: widget.onOpenScanner),
            ],
          ),
          Text(
            hasActiveFilters
                ? 'Showing ${items.length} of ${allTools.length} tools'
                : '${allTools.length} tools across ${toolSections.length} categories',
            style: AppType.small(c.sub),
          ),
          const SizedBox(height: 10),
          AnimatedReloadBanner(
            visible: widget.appState.refreshing,
            label: 'Reloading tools & pinned shortcuts…',
          ),
          SearchBox(
            controller: _searchCtrl,
            hint: 'Search tools, categories, PDF, OCR, QR…',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),

        // ── Category selector ──
        Text('CATEGORY', style: AppType.caption(c.sub)),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChipPill(
                'All (${allTools.length})',
                _selectedCategory == -1,
                onTap: () => setState(() => _selectedCategory = -1),
              ),
              for (var si = 0; si < toolSections.length; si++) ...[
                const SizedBox(width: 8),
                FilterChipPill(
                  '${toolSections[si]} (${allTools.where((t) => t.section == si).length})',
                  _selectedCategory == si,
                  onTap: () => setState(() => _selectedCategory = si),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // ── Filters & Sort / View bar ──
        Row(
          children: [
            Expanded(child: Text('FILTERS', style: AppType.caption(c.sub))),
            TapBounce(
              scaleTo: 0.94,
              onTap: () {
                const values = _ToolSort.values;
                setState(() => _sort = values[(_sort.index + 1) % values.length]);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: c.lineStrong),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MdiIcon(Mdi.swapHorizontal, size: 15, color: c.accent),
                    const SizedBox(width: 5),
                    Text(_sort.label, style: AppType.small(c.ink)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            TapBounce(
              scaleTo: 0.92,
              onTap: () => setState(() => _listView = !_listView),
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.lineStrong),
                ),
                child: MdiIcon(
                  _listView ? Mdi.viewGridOutline : Mdi.menuDown,
                  size: 18,
                  color: c.accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in _ToolFilter.values) ...[
                FilterChipPill(
                  f.label,
                  _filter == f,
                  onTap: () => setState(() => _filter = f),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (items.isEmpty)
          EmptyState(
            graphic: const ToolArtTile('workflow', size: 78),
            title: 'No matching tools',
            subtitle: 'Try clearing the category or filter selection.',
            actions: [
              AppBtn(
                'Reset filters',
                icon: Mdi.restore,
                kind: BtnKind.secondary,
                onTap: _resetFilters,
              ),
            ],
          )
        else if (_sort == _ToolSort.category && _selectedCategory == -1) ...[
          if (!hasActiveFilters && pinnedTools.isNotEmpty) ...[
            GroupLabel('Pinned · ${pinnedTools.length}'),
            _buildSectionItems(c, pinnedTools),
          ],
          for (var si = 0; si < toolSections.length; si++) ...[
            if (items.any((t) => t.section == si)) ...[
              GroupLabel(
                '${toolSections[si]} · ${items.where((t) => t.section == si).length}',
              ),
              _buildSectionItems(
                c,
                items.where((t) => t.section == si).toList(),
              ),
            ],
          ],
        ] else
          _buildSectionItems(c, items),
        ],
      ),
    );
  }

  Widget _buildSectionItems(AppPalette c, List<ToolDef> items) {
    if (_listView) {
      return GroupCard(
        children: [
          for (final t in items)
            ListRow(
              title: t.title,
              subtitle: '${toolSections[t.section]} · ${_inputLabel(t)}',
              leading: ToolArtTile(t.id, size: 42),
              onTap: () => widget.onOpenTool(t.id),
              trailing: IconButton(
                icon: MdiIcon(
                  widget.appState.pinnedIds.contains(t.id) ? Mdi.pin : Mdi.pinOutline,
                  size: 18,
                  color: widget.appState.pinnedIds.contains(t.id) ? c.accent : c.faint,
                ),
                onPressed: () => widget.appState.togglePin(t.id),
              ),
            ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (_, constraints) {
        final cols = constraints.maxWidth >= 900
            ? 4
            : constraints.maxWidth >= 600
                ? 3
                : 2;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.96,
          ),
          itemBuilder: (_, i) {
            final t = items[i];
            final pinned = widget.appState.pinnedIds.contains(t.id);
            return TapBounce(
              scaleTo: 0.96,
              borderRadius: BorderRadius.circular(AppRadii.group),
              onTap: () => widget.onOpenTool(t.id),
              child: Container(
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(AppRadii.group),
                  border: Border.all(color: c.lineStrong, width: 0.7),
                ),
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ToolArtTile(t.id, size: 44),
                          const SizedBox(height: 10),
                          Text(
                            t.title,
                            style: AppType.bold(c.ink),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Expanded(
                            child: Text(
                              t.desc,
                              style: AppType.small(c.sub)
                                  .copyWith(fontSize: 11.5, height: 1.32),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.sunken,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _inputLabel(t),
                              style: AppType.num(c.sub).copyWith(fontSize: 10.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: IconButton(
                        icon: MdiIcon(
                          pinned ? Mdi.pin : Mdi.pinOutline,
                          size: 18,
                          color: pinned ? c.accent : c.faint,
                        ),
                        onPressed: () => widget.appState.togglePin(t.id),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _inputLabel(ToolDef t) => switch (t.input) {
        ToolInputKind.pdf => 'Single PDF',
        ToolInputKind.pdfs => 'Multi-PDF',
        ToolInputKind.images => 'Images / Camera',
      };
}
