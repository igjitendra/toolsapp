import 'package:flutter/material.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

class HomeScreen extends StatefulWidget {
  final AppState appState;
  final void Function(String toolId, {bool resume}) onOpenTool;
  final VoidCallback onOpenScanner;
  final void Function(String path, String name) onOpenViewer;

  const HomeScreen({
    super.key,
    required this.appState,
    required this.onOpenTool,
    required this.onOpenScanner,
    required this.onOpenViewer,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchCtrl = TextEditingController();
  int _section = -1;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour <= 11) return 'Good morning!';
    if (hour >= 12 && hour <= 16) return 'Good afternoon!';
    return 'Good evening!';
  }

  bool _matches(String target, List<String> tokens) {
    final lower = target.toLowerCase();
    return tokens.every(lower.contains);
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final files = widget.appState.storage.listAllFiles();
    final tokens = _searchCtrl.text
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    final searching = tokens.isNotEmpty;
    final matchedTools = searching
        ? allTools.where((t) => _matches('${t.title} ${t.desc}', tokens)).toList()
        : allTools;
    final matchedFiles =
        searching ? files.where((f) => _matches(f.name, tokens)).toList() : <SavedFile>[];
    final pinned = widget.appState.pinnedIds
        .map(toolById)
        .whereType<ToolDef>()
        .toList();
    final sections = [
      for (var i = 0; i < toolSections.length; i++)
        if (allTools.any((t) => t.section == i && t.id != 'scan')) i,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 140),
      children: [
        Row(
          children: [
            Expanded(
              child: Text('ProCscTools', style: AppType.largeTitle(c.ink)),
            ),
            HeaderScanButton(onTap: widget.onOpenScanner),
          ],
        ),
        Text(
          '${allTools.length} tools. Everything runs offline on your device.',
          style: AppType.small(c.sub),
        ),
        const SizedBox(height: 14),
        SearchBox(
          controller: _searchCtrl,
          hint: 'Merge, split, compress, OCR, QR…',
          onChanged: (_) => setState(() {}),
        ),
        if (!searching) ...[
          const SizedBox(height: 16),
          _buildHeroCard(c, files),
          if (files.isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildRecentPanel(files.take(3).toList()),
          ],
          const SizedBox(height: 20),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChipPill('All tools', _section == -1, onTap: () => setState(() => _section = -1)),
                for (final si in sections) ...[
                  const SizedBox(width: 8),
                  FilterChipPill(
                    toolSections[si],
                    _section == si,
                    onTap: () => setState(() => _section = si),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (matchedFiles.isNotEmpty) ...[
          GroupLabel(
            'Files',
            actionLabel: 'All files',
            onAction: () => widget.appState.setTab(AppTab.files),
          ),
          GroupCard(
            children: [
              for (final f in matchedFiles.take(5))
                ListRow(
                  title: stemName(f.name),
                  subtitle: '${formatSize(f.size)} · ${formatDate(f.modified)}',
                  leading: DocGlyph(docKindOf(f.name)),
                  onTap: () => _openSavedFile(f),
                  trailing: IconButton(
                    icon: MdiIcon(Mdi.shareVariantOutline, size: 18, color: c.accent),
                    onPressed: () => PlatformFiles.shareFile(f.path, title: f.name),
                  ),
                ),
            ],
          ),
        ],
        if (!searching && _section == -1 && pinned.isNotEmpty) ...[
          GroupLabel('Pinned · ${pinned.length}'),
          _buildToolGrid(c, pinned),
        ],
        for (var si = 0; si < toolSections.length; si++)
          if (searching || _section == -1 || _section == si) ...[
            if (matchedTools.where((t) => t.section == si && (searching || t.id != 'scan')).isNotEmpty) ...[
              GroupLabel(
                '${toolSections[si]} · ${matchedTools.where((t) => t.section == si && (searching || t.id != 'scan')).length}',
              ),
              _buildToolGrid(
                c,
                matchedTools
                    .where((t) => t.section == si && (searching || t.id != 'scan'))
                    .toList(),
              ),
            ],
          ],
        if (matchedTools.isEmpty && matchedFiles.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Text(
              'No tools or files match "${_searchCtrl.text.trim()}". Try "merge", "split" or "qr".',
              style: AppType.body(c.sub),
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }

  Widget _buildHeroCard(AppPalette c, List<SavedFile> files) {
    final today = files
        .where((f) => dayLabel(f.modified).startsWith('Today'))
        .length;
    final totalBytes = files.fold<int>(0, (s, f) => s + f.size);
    final backup = widget.appState.backup;

    return TapBounce(
      scaleTo: 0.98,
      borderRadius: BorderRadius.circular(AppRadii.hero),
      onTap: widget.onOpenScanner,
      child: GlowSurface(
        colors: c.hero,
        radius: AppRadii.hero,
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      formatDay(DateTime.now().millisecondsSinceEpoch),
                      style: AppType.bold(Colors.white.withValues(alpha: 0.85)),
                    ),
                  ),
                  if (backup.state.enabled)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        children: [
                          const MdiIcon(Mdi.googleDrive, size: 14, color: Colors.white),
                          const SizedBox(width: 5),
                          Text(
                            backup.syncing ? 'Syncing' : 'Synced',
                            style: AppType.num(Colors.white),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              RichText(
                text: TextSpan(
                  style: AppType.hero(Colors.white),
                  children: [
                    TextSpan(text: _greeting()),
                    const TextSpan(
                      text: ' Ready to scan?',
                      style: TextStyle(color: BrandColors.cool),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 18,
                      runSpacing: 8,
                      children: [
                        _stat('Today', pluralize(today, 'file')),
                        _stat('Saved', formatSize(totalBytes).isEmpty ? '0 KB' : formatSize(totalBytes)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
                    decoration: BoxDecoration(
                      color: BrandColors.cool,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      children: [
                        Text('Open scanner', style: AppType.label(BrandColors.crimson)),
                        const SizedBox(width: 4),
                        const MdiIcon(Mdi.arrowRight, size: 16, color: BrandColors.crimson),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppType.num(Colors.white.withValues(alpha: 0.72))),
        Text(value, style: AppType.bold(Colors.white)),
      ],
    );
  }

  Widget _buildRecentPanel(List<SavedFile> recent) {
    const ink = BrandColors.cherry;
    final dim = ink.withValues(alpha: 0.65);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
      decoration: BoxDecoration(
        color: BrandColors.cool,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text('RECENT', style: AppType.caption(dim))),
              TapBounce(
                scaleTo: 0.92,
                onTap: () => widget.appState.setTab(AppTab.files),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text('All files', style: AppType.small(dim)),
                ),
              ),
            ],
          ),
          for (final f in recent)
            TapBounce(
              scaleTo: 0.98,
              onTap: () => _openSavedFile(f),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            stemName(f.name),
                            style: AppType.item(ink),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${docKindOf(f.name).name.toUpperCase()} · ${formatSize(f.size)} · ${formatDate(f.modified)}',
                            style: AppType.small(dim).copyWith(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const MdiIcon(Mdi.shareVariantOutline, size: 18, color: BrandColors.crimson),
                      onPressed: () => PlatformFiles.shareFile(f.path, title: f.name),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildToolGrid(AppPalette c, List<ToolDef> items) {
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
            childAspectRatio: 1.05,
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
                          ToolArtTile(t.id, size: 46),
                          const SizedBox(height: 12),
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
                              style: AppType.small(c.sub).copyWith(fontSize: 12, height: 1.35),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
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

  void _openSavedFile(SavedFile f) {
    if (f.name.toLowerCase().endsWith('.pdf')) {
      widget.onOpenViewer(f.path, f.name);
    } else {
      PlatformFiles.openExternally(f.path);
    }
  }
}
