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
    final erp = widget.appState.erp;
    final daily = erp.dailySummary();
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59, 999).millisecondsSinceEpoch;
    final todayReport = erp.periodReport(startMs: todayStart, endMs: todayEnd);
    final dueCustomers = erp.customers.where((cu) => cu.balancePaise > 0).toList();
    final openOrders = erp.workOrders.where((o) => !o.isTerminal).toList();
    final pinned = widget.appState.pinnedIds
        .map(toolById)
        .whereType<ToolDef>()
        .toList();

    final tokens = _searchCtrl.text
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    final searching = tokens.isNotEmpty;
    final matchedFiles =
        searching ? files.where((f) => _matches(f.name, tokens)).toList() : <SavedFile>[];

    return AppRefreshIndicator(
      onRefresh: () => widget.appState.reloadWorkspace(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 140),
        children: [
          Row(
            children: [
              Expanded(
                child: Text('ProCscTools', style: AppType.largeTitle(c.ink)),
              ),
              HeaderReloadButton(
                onReload: () => widget.appState.reloadWorkspace(),
                busy: widget.appState.refreshing,
                tooltip: 'Refresh Home',
              ),
              const SizedBox(width: 8),
              HeaderScanButton(onTap: widget.onOpenScanner),
            ],
          ),
          Text(
            'CSC Desk · Today\'s summary, pinned tools & recent files.',
            style: AppType.small(c.sub),
          ),
          const SizedBox(height: 12),
          AnimatedReloadBanner(
            visible: widget.appState.refreshing,
            label: 'Refreshing ERP summary, files & Drive sync…',
          ),
          SearchBox(
            controller: _searchCtrl,
            hint: 'Search recent & saved files…',
            onChanged: (_) => setState(() {}),
          ),
          if (!searching) ...[
            const SizedBox(height: 16),
            _buildHeroCard(c, files),
            const SizedBox(height: 14),
            _buildQuickActionsRow(c),
            GroupLabel(
              "Today's ERP Summary",
              actionLabel: 'Open ERP',
              onAction: () => widget.appState.openErpSection('dashboard'),
            ),
            _buildTodayErpSummaryCard(c, daily, todayReport),
            GroupLabel(
              'Pending Khata & Work Orders',
              actionLabel: 'Manage',
              onAction: () => widget.appState.openErpSection('khata'),
            ),
            _buildPendingKhataOrdersCard(c, daily, dueCustomers, openOrders),
            GroupLabel(
              pinned.isEmpty ? 'Pinned Tools' : 'Pinned Tools · ${pinned.length}',
              actionLabel: 'All Tools',
              onAction: () => widget.appState.setTab(AppTab.allTools),
            ),
            if (pinned.isEmpty)
              GroupCard(
                children: [
                  ListRow(
                    title: 'Pin your favorite tools here',
                    subtitle: 'Tap the pin icon inside All Tools tab to add shortcuts',
                    leading: Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.accentSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: MdiIcon(Mdi.pinOutline, size: 18, color: c.accent),
                    ),
                    chevron: true,
                    onTap: () => widget.appState.setTab(AppTab.allTools),
                  ),
                ],
              )
            else
              _buildToolGrid(c, pinned),
            SmoothReveal(
              visible: files.isNotEmpty,
              child: Padding(
                padding: const EdgeInsets.only(top: 18),
                child: _buildRecentPanel(files.take(4).toList()),
              ),
            ),
          ],
          if (searching && matchedFiles.isNotEmpty) ...[
            GroupLabel(
              'Files · ${matchedFiles.length}',
              actionLabel: 'All files',
              onAction: () => widget.appState.setTab(AppTab.files),
            ),
            GroupCard(
              children: [
                for (final f in matchedFiles.take(10))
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
          if (searching && matchedFiles.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Text(
                'No saved files match "${_searchCtrl.text.trim()}". Use the Tools tab to search tools.',
                style: AppType.body(c.sub),
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsRow(AppPalette c) {
    Widget tile({
      required int icon,
      required String label,
      required VoidCallback onTap,
      bool primary = false,
    }) {
      return Expanded(
        child: TapBounce(
          scaleTo: 0.94,
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
            decoration: BoxDecoration(
              color: primary ? c.accent : c.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: primary ? c.accent : c.lineStrong,
                width: 0.8,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                MdiIcon(icon, size: 21, color: primary ? Colors.white : c.accent),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: AppType.label(primary ? Colors.white : c.ink).copyWith(fontSize: 11.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tile(
          icon: Mdi.cameraOutline,
          label: 'Scan Doc',
          primary: true,
          onTap: widget.onOpenScanner,
        ),
        const SizedBox(width: 8),
        tile(
          icon: Mdi.receiptOutline,
          label: 'New Bill',
          onTap: () => widget.appState.openErpSection('billing'),
        ),
        const SizedBox(width: 8),
        tile(
          icon: Mdi.walletOutline,
          label: 'Khata',
          onTap: () => widget.appState.openErpSection('khata'),
        ),
        const SizedBox(width: 8),
        tile(
          icon: Mdi.viewGridOutline,
          label: 'All Tools',
          onTap: () => widget.appState.setTab(AppTab.allTools),
        ),
      ],
    );
  }

  Widget _buildTodayErpSummaryCard(
    AppPalette c,
    ErpDailySummary daily,
    ErpPeriodReport todayReport,
  ) {
    Widget metric(String label, String value, {Color? valColor}) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppType.caption(c.sub)),
            const SizedBox(height: 3),
            Text(
              value,
              style: AppType.bold(valColor ?? c.ink).copyWith(fontSize: 15),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      );
    }

    return TapBounce(
      scaleTo: 0.98,
      borderRadius: BorderRadius.circular(AppRadii.group),
      onTap: () => widget.appState.openErpSection('dashboard'),
      child: GroupCard(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                metric(
                  'COLLECTED',
                  formatInr(daily.collectedPaise, compactWhole: true),
                  valColor: c.accent,
                ),
                metric('BILLS', '${todayReport.billsCount}'),
                metric(
                  'NET CASH',
                  formatInr(daily.netCashPaise, compactWhole: true),
                ),
              ],
            ),
          ),
          ListRow(
            title: 'Expense: ${formatInr(daily.expensePaise, compactWhole: true)} · Revenue: ${formatInr(daily.serviceRevenuePaise, compactWhole: true)}',
            subtitle: 'Tap to open full ERP Dashboard & Reports',
            leading: MdiIcon(Mdi.currencyInr, size: 19, color: c.accent),
            chevron: true,
            onTap: () => widget.appState.openErpSection('dashboard'),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingKhataOrdersCard(
    AppPalette c,
    ErpDailySummary daily,
    List<ErpCustomer> dueCustomers,
    List<ErpWorkOrder> openOrders,
  ) {
    return GroupCard(
      children: [
        ListRow(
          title: 'Pending Khata (Udhar)',
          subtitle: dueCustomers.isEmpty
              ? 'All customer balances cleared'
              : '${dueCustomers.length} customer(s) with balance due',
          value: formatInr(daily.totalOutstandingUdharPaise, compactWhole: true),
          titleColor: daily.totalOutstandingUdharPaise > 0 ? c.accent : c.ink,
          leading: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.accentSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: MdiIcon(Mdi.walletOutline, size: 18, color: c.accent),
          ),
          chevron: true,
          onTap: () => widget.appState.openErpSection('khata'),
        ),
        ListRow(
          title: 'Pending Work Orders',
          subtitle: openOrders.isEmpty
              ? 'No active jobs in queue'
              : '${daily.readyCount} ready for pickup · ${openOrders.length} active',
          value: '${openOrders.length}',
          leading: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.sunken,
              borderRadius: BorderRadius.circular(10),
            ),
            child: MdiIcon(Mdi.clipboardListOutline, size: 18, color: c.accent),
          ),
          chevron: true,
          onTap: () => widget.appState.openErpSection('khata'),
        ),
        for (final o in openOrders.take(2))
          ListRow(
            title: '${o.tokenNumber} · ${o.serviceName}',
            subtitle: '${o.customerName} · ${o.status.name}',
            value: o.duePaise > 0 ? 'Due ${formatInr(o.duePaise, compactWhole: true)}' : 'Paid',
            onTap: () => widget.appState.openErpSection('khata'),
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
