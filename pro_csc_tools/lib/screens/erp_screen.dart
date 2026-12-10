import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import 'billing_pos_screen.dart';
import 'erp_more_views.dart';
import 'erp_sheets.dart';

enum _ErpTab {
  dashboard,
  profile,
  services,
  customers,
  billing,
  history,
  reports,
  settings,
  data,
  khata,
}

class ErpScreen extends StatefulWidget {
  final AppState appState;
  final VoidCallback onOpenScanner;
  final void Function(String path, String name) onOpenViewer;

  const ErpScreen({
    super.key,
    required this.appState,
    required this.onOpenScanner,
    required this.onOpenViewer,
  });

  @override
  State<ErpScreen> createState() => _ErpScreenState();
}

class _ErpScreenState extends State<ErpScreen> {
  _ErpTab _tab = _ErpTab.dashboard;
  ErpCustomer? _draftCustomer;
  ErpInvoice? _editingInvoice;
  final _historySearchCtrl = TextEditingController();
  final _tabScrollCtrl = ScrollController();

  late DateTime _reportStart;
  late DateTime _reportEnd;
  ErpPeriodReport? _generatedReport;
  bool _exportingPdf = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _reportStart = DateTime(now.year, now.month, 1);
    _reportEnd = DateTime(now.year, now.month, now.day);
    final req = widget.appState.consumeRequestedErpTab();
    if (req == 'billing') {
      _tab = _ErpTab.billing;
    } else if (req == 'khata') {
      _tab = _ErpTab.khata;
    }
  }

  @override
  void dispose() {
    _historySearchCtrl.dispose();
    _tabScrollCtrl.dispose();
    super.dispose();
  }

  void _switchTab(_ErpTab next, {ErpCustomer? customer, ErpInvoice? editing}) {
    setState(() {
      _tab = next;
      if (next == _ErpTab.billing) {
        _draftCustomer = customer;
        _editingInvoice = editing;
      } else {
        _draftCustomer = null;
        _editingInvoice = null;
      }
    });
  }

  ErpPeriodReport _computeActiveReport(ErpStore erp) {
    final sMs = DateTime(_reportStart.year, _reportStart.month, _reportStart.day).millisecondsSinceEpoch;
    final eMs = DateTime(_reportEnd.year, _reportEnd.month, _reportEnd.day, 23, 59, 59, 999).millisecondsSinceEpoch;
    return erp.periodReport(startMs: sMs, endMs: eMs);
  }

  Future<void> _pickReportDate({required bool isStart}) async {
    final initial = isStart ? _reportStart : _reportEnd;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _reportStart = picked;
        if (_reportEnd.isBefore(_reportStart)) _reportEnd = _reportStart;
      } else {
        _reportEnd = picked;
        if (_reportStart.isAfter(_reportEnd)) _reportStart = _reportEnd;
      }
      _generatedReport = _computeActiveReport(widget.appState.erp);
    });
  }

  Future<void> _exportReportPdf(ErpStore erp, ErpPeriodReport rep) async {
    if (_exportingPdf) return;
    setState(() => _exportingPdf = true);
    try {
      final periodInvoices = erp.invoices
          .where((i) => i.issuedAt >= rep.startMs && i.issuedAt <= rep.endMs)
          .toList();
      final label = '${erpDayKey(rep.startMs)}_to_${erpDayKey(rep.endMs)}';
      final bytes = await buildErpReportPdf(
        report: rep,
        profile: erp.profile,
        periodLabel: '${erpDayKey(rep.startMs)} to ${erpDayKey(rep.endMs)}',
        invoices: periodInvoices,
      );
      final name = 'CSC_Report_$label.pdf';
      final file = File(p.join(erp.receiptsFolder.path, name));
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      widget.onOpenViewer(file.path, name);
    } catch (e) {
      if (mounted) showErpToast(context, 'Report export error: $e', isError: true);
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  Future<void> _reloadErp() async {
    await widget.appState.reloadWorkspace(syncDrive: false);
    if (!mounted) return;
    setState(() {
      _generatedReport = _computeActiveReport(widget.appState.erp);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final erp = widget.appState.erp;
    final profile = erp.profile;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59, 999).millisecondsSinceEpoch;
    final monthStart = DateTime(now.year, now.month, 1).millisecondsSinceEpoch;
    final todayReport = erp.periodReport(startMs: todayStart, endMs: todayEnd);
    final monthReport = erp.periodReport(startMs: monthStart, endMs: todayEnd);
    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: AppRefreshIndicator(
          onRefresh: _reloadErp,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              AnimatedReloadBanner(
                visible: widget.appState.refreshing,
                label: 'Reloading ERP bills, khata & reports…',
              ),
            // ── 1. Clean Hero Section (matches site structure cleanly in Dark Red)
            GlowSurface(
              colors: c.hero,
              radius: AppRadii.card,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const MdiIcon(Mdi.storefrontOutline, size: 25, color: Colors.white),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.shopName.trim().isEmpty
                                ? 'CSC Billing System'
                                : profile.shopName,
                            style: AppType.hero(Colors.white).copyWith(fontSize: 20),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Complete billing solution with QR code payments',
                            style: AppType.small(Colors.white.withValues(alpha: 0.85)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    HeaderReloadButton(
                      onReload: _reloadErp,
                      busy: widget.appState.refreshing,
                      tooltip: 'Reload ERP',
                    ),
                    const SizedBox(width: 8),
                    TapBounce(
                      onTap: () => widget.appState.setTheme(
                        c.dark ? ThemePref.light : ThemePref.dark,
                      ),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          c.dark ? 'Light' : 'Dark Mode',
                          style: AppType.label(Colors.white).copyWith(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // ── 2. 5-Card Stats Dashboard (Icon Left, Label + Value Right)
            _buildStatsGrid(c, erp, todayReport, monthReport, width),
            const SizedBox(height: 14),

            // ── 3. Clean 9-Tab + Khata Navigation Card Bar
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(AppRadii.group),
                border: Border.all(color: c.lineStrong, width: 0.7),
              ),
              child: SingleChildScrollView(
                controller: _tabScrollCtrl,
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _navTab(c, _ErpTab.dashboard, Mdi.homeOutline, 'Dashboard'),
                    _navTab(c, _ErpTab.profile, Mdi.storeOutline, 'Profile'),
                    _navTab(c, _ErpTab.services, Mdi.cogOutline, 'Services'),
                    _navTab(c, _ErpTab.customers, Mdi.accountGroupOutline, 'Customers'),
                    _navTab(c, _ErpTab.billing, Mdi.receiptTextOutline, 'Billing'),
                    _navTab(c, _ErpTab.history, Mdi.history, 'History'),
                    _navTab(c, _ErpTab.reports, Mdi.chartBar, 'Reports'),
                    _navTab(c, _ErpTab.settings, Mdi.tuneVariant, 'Settings'),
                    _navTab(c, _ErpTab.data, Mdi.cloudSyncOutline, 'Data'),
                    _navTab(c, _ErpTab.khata, Mdi.clipboardListOutline, 'Khata & Kaam'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // ── 4. Active Tab Content
            if (_tab == _ErpTab.dashboard)
              _buildDashboard(c, erp, todayReport),
            if (_tab == _ErpTab.profile)
              ErpProfileView(appState: widget.appState),
            if (_tab == _ErpTab.services)
              ErpServicesView(appState: widget.appState),
            if (_tab == _ErpTab.customers)
              ErpCustomersView(
                appState: widget.appState,
                onUseForBill: (cust) => _switchTab(_ErpTab.billing, customer: cust),
              ),
            if (_tab == _ErpTab.billing)
              ErpBillingWorkspace(
                appState: widget.appState,
                onOpenViewer: widget.onOpenViewer,
                initialCustomer: _draftCustomer,
                editingInvoice: _editingInvoice,
                onDone: () {
                  if (_editingInvoice != null) {
                    _switchTab(_ErpTab.history);
                  } else {
                    setState(() {});
                  }
                },
              ),
            if (_tab == _ErpTab.history)
              _buildHistory(c, erp),
            if (_tab == _ErpTab.reports)
              _buildReports(c, erp),
            if (_tab == _ErpTab.settings)
              ErpInvoiceSettingsView(appState: widget.appState),
            if (_tab == _ErpTab.data)
              ErpDataSyncView(appState: widget.appState),
            if (_tab == _ErpTab.khata)
              ErpWorkTokensView(
                appState: widget.appState,
                onOpenViewer: widget.onOpenViewer,
              ),
          ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatsGrid(
    AppPalette c,
    ErpStore erp,
    ErpPeriodReport todayReport,
    ErpPeriodReport monthReport,
    double screenWidth,
  ) {
    final cards = [
      _statCard(
        c,
        icon: Mdi.currencyInr,
        label: "Today's Income",
        value: formatInr(todayReport.totalCollectedPaise, compactWhole: true),
        onTap: () => _switchTab(_ErpTab.reports),
      ),
      _statCard(
        c,
        icon: Mdi.receiptTextOutline,
        label: "Today's Bills",
        value: '${todayReport.billsCount}',
        onTap: () => _switchTab(_ErpTab.history),
      ),
      _statCard(
        c,
        icon: Mdi.accountGroupOutline,
        label: 'Customers',
        value: '${erp.customers.length}',
        onTap: () => _switchTab(_ErpTab.customers),
      ),
      _statCard(
        c,
        icon: Mdi.viewGridOutline,
        label: 'Services',
        value: '${erp.services.length}',
        onTap: () => _switchTab(_ErpTab.services),
      ),
      _statCard(
        c,
        icon: Mdi.chartBar,
        label: 'Monthly',
        value: formatInr(monthReport.totalCollectedPaise, compactWhole: true),
        onTap: () => _switchTab(_ErpTab.reports),
      ),
    ];

    if (screenWidth >= 780) {
      return Row(
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: cards[i]),
          ],
        ],
      );
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 10),
            Expanded(child: cards[1]),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: cards[2]),
            const SizedBox(width: 10),
            Expanded(child: cards[3]),
          ],
        ),
        const SizedBox(height: 10),
        cards[4],
      ],
    );
  }

  Widget _statCard(
    AppPalette c, {
    required int icon,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) =>
      TapBounce(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.group),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(AppRadii.group),
            border: Border.all(color: c.lineStrong, width: 0.7),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: MdiIcon(icon, size: 21, color: c.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppType.caption(c.sub).copyWith(letterSpacing: 0.2),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      value,
                      style: AppType.title(c.ink).copyWith(fontSize: 19),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _navTab(AppPalette c, _ErpTab target, int icon, String label) {
    final active = _tab == target;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: TapBounce(
        onTap: () => _switchTab(target),
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: active ? c.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MdiIcon(icon, size: 17, color: active ? Colors.white : c.sub),
              const SizedBox(width: 6),
              Text(
                label,
                style: AppType.label(active ? Colors.white : c.sub).copyWith(fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Dashboard Tab ──────────────────────────────────────────────────────────

  Widget _buildDashboard(
    AppPalette c,
    ErpStore erp,
    ErpPeriodReport todayReport,
  ) {
    final allTimeRep = erp.periodReport(
      startMs: 0,
      endMs: DateTime.now().millisecondsSinceEpoch + 86400000,
    );
    final topByQty = List<ErpServiceUsageStat>.of(allTimeRep.topServices)
      ..sort((a, b) => b.count.compareTo(a.count));
    final recentBills = erp.invoices.take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Card 1: Quick Actions (2x2 clean grid inside Card)
        _card(
          c,
          title: 'Quick Actions',
          icon: Mdi.plus,
          child: Column(
            children: [
              Row(
                children: [
                  _quickActionBtn(
                    c,
                    icon: Mdi.plus,
                    label: 'New Bill',
                    onTap: () => _switchTab(_ErpTab.billing),
                  ),
                  const SizedBox(width: 10),
                  _quickActionBtn(
                    c,
                    icon: Mdi.accountPlusOutline,
                    label: 'Add Customer',
                    onTap: () {
                      _switchTab(_ErpTab.customers);
                      showAddCustomerSheet(context, widget.appState);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _quickActionBtn(
                    c,
                    icon: Mdi.cogOutline,
                    label: 'Manage Services',
                    onTap: () => _switchTab(_ErpTab.services),
                  ),
                  const SizedBox(width: 10),
                  _quickActionBtn(
                    c,
                    icon: Mdi.tuneVariant,
                    label: 'Invoice Settings',
                    onTap: () => _switchTab(_ErpTab.settings),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Card 2: Recent Bills
        _card(
          c,
          title: 'Recent Bills',
          icon: Mdi.history,
          trailing: recentBills.isNotEmpty
              ? TextButton(
                  onPressed: () => _switchTab(_ErpTab.history),
                  child: Text('View All', style: AppType.label(c.accent)),
                )
              : null,
          child: recentBills.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    children: [
                      Text('No bills generated yet', style: AppType.body(c.sub)),
                      const SizedBox(height: 8),
                      FilterChipPill(
                        '+ Create First Bill',
                        true,
                        onTap: () => _switchTab(_ErpTab.billing),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < recentBills.length; i++) ...[
                      if (i > 0) Divider(color: c.line, height: 14),
                      InkWell(
                        onTap: () => showBillInvoiceModal(
                          context,
                          appState: widget.appState,
                          invoice: recentBills[i],
                          onOpenViewer: widget.onOpenViewer,
                          onNewBill: () => _switchTab(_ErpTab.billing),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${recentBills[i].receiptNo} • ${recentBills[i].customerName}',
                                    style: AppType.item(c.ink),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '${erpShortDateTime(recentBills[i].issuedAt)} • ${paymentModeLabel(recentBills[i].paymentMode)}',
                                    style: AppType.small(c.sub),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              formatInr(recentBills[i].totalPaise, compactWhole: true),
                              style: AppType.label(c.accent),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 14),

        // Card 3: Top Services
        _card(
          c,
          title: 'Top Services',
          icon: Mdi.star,
          child: topByQty.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('Top billed services appear here once you create bills.', style: AppType.small(c.sub)),
                )
              : Column(
                  children: [
                    for (var i = 0; i < topByQty.take(5).length; i++) ...[
                      if (i > 0) Divider(color: c.line, height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(topByQty[i].label, style: AppType.item(c.ink)),
                          ),
                          Text('${topByQty[i].count} sold', style: AppType.small(c.sub)),
                          const SizedBox(width: 10),
                          Text(
                            formatInr(topByQty[i].revenuePaise, compactWhole: true),
                            style: AppType.label(c.ink),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 14),

        // Card 4: Today's Summary Dark Red Gradient Card
        GlowSurface(
          colors: c.hero,
          radius: AppRadii.group,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Today's Summary",
                  style: AppType.title(Colors.white).copyWith(fontSize: 18),
                ),
                const SizedBox(height: 10),
                _summaryRow('Cash Payments:', formatInr(todayReport.cashPaise, compactWhole: true)),
                const SizedBox(height: 6),
                _summaryRow('UPI Payments:', formatInr(todayReport.upiPaise, compactWhole: true)),
                const SizedBox(height: 6),
                _summaryRow(
                  'Card Payments:',
                  formatInr(todayReport.cardPaise + todayReport.bankPaise, compactWhole: true),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(
    AppPalette c, {
    required String title,
    required int icon,
    required Widget child,
    Widget? trailing,
  }) =>
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadii.group),
          border: Border.all(color: c.lineStrong, width: 0.7),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                MdiIcon(icon, size: 20, color: c.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title, style: AppType.bold(c.ink).copyWith(fontSize: 17)),
                ),
                if (trailing != null) trailing,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      );

  Widget _quickActionBtn(
    AppPalette c, {
    required int icon,
    required String label,
    required VoidCallback onTap,
  }) =>
      Expanded(
        child: TapBounce(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
            decoration: BoxDecoration(
              color: c.bg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.accent.withValues(alpha: 0.35), width: 1.3),
            ),
            child: Column(
              children: [
                MdiIcon(icon, size: 26, color: c.accent),
                const SizedBox(height: 8),
                Text(
                  label,
                  style: AppType.label(c.ink).copyWith(fontSize: 13),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      );

  Widget _summaryRow(String label, String val) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: AppType.body(Colors.white.withValues(alpha: 0.88))),
          Text(val, style: AppType.bold(Colors.white)),
        ],
      );

  // ── History Tab ────────────────────────────────────────────────────────────

  Widget _buildHistory(AppPalette c, ErpStore erp) {
    final q = _historySearchCtrl.text.trim().toLowerCase();
    final bills = erp.invoices.where((inv) {
      if (q.isEmpty) return true;
      return inv.receiptNo.toLowerCase().contains(q) ||
          inv.customerName.toLowerCase().contains(q) ||
          inv.customerPhone.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchBox(
          controller: _historySearchCtrl,
          hint: 'Search bills by Bill No, Name, Mobile...',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        if (bills.isEmpty)
          EmptyState(
            graphic: const DocGlyph(),
            title: 'No matching bills',
            subtitle: 'Generated bills appear here sorted newest first.',
            actions: [
              AppBtn(
                'New Bill',
                icon: Mdi.receiptTextOutline,
                kind: BtnKind.accent,
                onTap: () => _switchTab(_ErpTab.billing),
              ),
            ],
          )
        else
          GroupCard(
            children: [
              for (final inv in bills)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: c.accentSoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(inv.receiptNo, style: AppType.caption(c.accentInk)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              inv.customerName,
                              style: AppType.item(c.ink),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            formatInr(inv.totalPaise, compactWhole: true),
                            style: AppType.label(c.ink),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${erpShortDateTime(inv.issuedAt)} • ${inv.items.length} item(s) • ${paymentModeLabel(inv.paymentMode)}'
                        '${inv.duePaise > 0 ? ' • Due ${formatInr(inv.duePaise, compactWhole: true)}' : ''}',
                        style: AppType.small(c.sub),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          FilterChipPill(
                            'View',
                            false,
                            onTap: () => _switchTab(_ErpTab.billing, editing: inv),
                          ),
                          FilterChipPill(
                            'Print',
                            true,
                            onTap: () => showBillInvoiceModal(
                              context,
                              appState: widget.appState,
                              invoice: inv,
                              onOpenViewer: widget.onOpenViewer,
                              onNewBill: () => _switchTab(_ErpTab.billing),
                            ),
                          ),
                          if (inv.duePaise > 0)
                            FilterChipPill(
                              'Collect Due',
                              false,
                              onTap: () => showCollectBillDueSheet(context, widget.appState, inv),
                            ),
                          FilterChipPill(
                            'Delete',
                            false,
                            onTap: () async {
                              final ok = await showConfirmDialog(
                                context,
                                title: 'Delete Bill ${inv.receiptNo}?',
                                message: 'Remove this bill from History?',
                                confirmLabel: 'Delete',
                                danger: true,
                              );
                              if (ok) erp.deleteInvoice(inv.id);
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }

  // ── Reports Tab ────────────────────────────────────────────────────────────

  Widget _buildReports(AppPalette c, ErpStore erp) {
    final rep = _generatedReport ?? _computeActiveReport(erp);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          c,
          title: 'Date Range Report',
          icon: Mdi.chartBar,
          trailing: TextButton(
            onPressed: () => _exportReportPdf(erp, rep),
            child: Text(_exportingPdf ? 'Exporting...' : 'Export PDF', style: AppType.label(c.accent)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _dateTile(
                      c,
                      label: 'Start Date',
                      value: erpDayKey(_reportStart.millisecondsSinceEpoch),
                      onTap: () => _pickReportDate(isStart: true),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Text('to'),
                  ),
                  Expanded(
                    child: _dateTile(
                      c,
                      label: 'End Date',
                      value: erpDayKey(_reportEnd.millisecondsSinceEpoch),
                      onTap: () => _pickReportDate(isStart: false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              AppBtn(
                'Generate Report',
                icon: Mdi.chartBar,
                kind: BtnKind.accent,
                height: 44,
                onTap: () => setState(() => _generatedReport = _computeActiveReport(erp)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        _card(
          c,
          title: 'Daily Income',
          icon: Mdi.chartBar,
          child: rep.dailyPoints.isEmpty
              ? Text('No bills in selected date range.', style: AppType.small(c.sub))
              : _DailyIncomeBarChart(
                  points: rep.dailyPoints,
                  barColor: c.accent,
                  labelColor: c.sub,
                  gridColor: c.line,
                  valueColor: c.ink,
                ),
        ),
        const SizedBox(height: 14),

        _card(
          c,
          title: 'Top Services (Revenue)',
          icon: Mdi.star,
          child: rep.topServices.isEmpty
              ? Text('No services sold in selected range.', style: AppType.small(c.sub))
              : Column(
                  children: [
                    for (var i = 0; i < rep.topServices.length; i++) ...[
                      if (i > 0) Divider(color: c.line, height: 14),
                      Row(
                        children: [
                          Expanded(child: Text(rep.topServices[i].label, style: AppType.item(c.ink))),
                          Text('${rep.topServices[i].count} sold', style: AppType.small(c.sub)),
                          const SizedBox(width: 10),
                          Text(
                            formatInr(rep.topServices[i].revenuePaise, compactWhole: true),
                            style: AppType.label(c.ink),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 14),

        _card(
          c,
          title: 'Payment Modes',
          icon: Mdi.cashMultiple,
          child: Column(
            children: [
              _kvRow(c, 'Cash', formatInr(rep.cashPaise, compactWhole: true)),
              Divider(color: c.line, height: 14),
              _kvRow(c, 'UPI', formatInr(rep.upiPaise, compactWhole: true)),
              Divider(color: c.line, height: 14),
              _kvRow(c, 'Card / Bank', formatInr(rep.cardPaise + rep.bankPaise, compactWhole: true)),
              Divider(color: c.line, height: 14),
              _kvRow(c, 'Total (${rep.billsCount} bills)', formatInr(rep.totalBilledPaise, compactWhole: true)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _kvRow(AppPalette c, String k, String v) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: AppType.item(c.ink)),
          Text(v, style: AppType.label(c.accent)),
        ],
      );

  Widget _dateTile(
    AppPalette c, {
    required String label,
    required String value,
    required VoidCallback onTap,
  }) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.control),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: c.sunken,
            borderRadius: BorderRadius.circular(AppRadii.control),
            border: Border.all(color: c.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppType.caption(c.sub)),
              const SizedBox(height: 2),
              Text(value, style: AppType.label(c.ink)),
            ],
          ),
        ),
      );
}

// ── Pure-Flutter CustomPaint Daily Income Bar Chart ──────────────────────────

class _DailyIncomeBarChart extends StatelessWidget {
  final List<ErpDailyIncomePoint> points;
  final Color barColor;
  final Color labelColor;
  final Color gridColor;
  final Color valueColor;

  const _DailyIncomeBarChart({
    required this.points,
    required this.barColor,
    required this.labelColor,
    required this.gridColor,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final visible = points.length > 10 ? points.sublist(points.length - 10) : points;
    var maxPaise = 100;
    for (final pt in visible) {
      final v = pt.billedPaise > pt.collectedPaise ? pt.billedPaise : pt.collectedPaise;
      if (v > maxPaise) maxPaise = v;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 150,
          child: CustomPaint(
            painter: _BarChartPainter(
              points: visible,
              maxPaise: maxPaise,
              barColor: barColor,
              gridColor: gridColor,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final pt in visible)
              Expanded(
                child: Column(
                  children: [
                    Text(
                      formatInr(pt.billedPaise, compactWhole: true),
                      style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: valueColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      pt.dayKey.length >= 10 ? pt.dayKey.substring(5) : pt.dayKey,
                      style: TextStyle(fontSize: 9.5, color: labelColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _BarChartPainter extends CustomPainter {
  final List<ErpDailyIncomePoint> points;
  final int maxPaise;
  final Color barColor;
  final Color gridColor;

  const _BarChartPainter({
    required this.points,
    required this.maxPaise,
    required this.barColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8;
    for (var i = 0; i <= 3; i++) {
      final y = size.height * (i / 3.0);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (points.isEmpty) return;
    final slotW = size.width / points.length;
    final barW = (slotW * 0.48).clamp(8.0, 28.0).toDouble();
    final fillPaint = Paint()..color = barColor;

    for (var i = 0; i < points.length; i++) {
      final pt = points[i];
      final val = pt.billedPaise > 0 ? pt.billedPaise : pt.collectedPaise;
      final frac = (val / maxPaise).clamp(0.0, 1.0).toDouble();
      final barH = (size.height - 8) * frac;
      final left = i * slotW + (slotW - barW) / 2;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, size.height - barH, barW, barH),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      );
      canvas.drawRRect(rect, fillPaint);
    }
  }

  @override
  bool shouldRepaint(_BarChartPainter old) =>
      old.points != points || old.maxPaise != maxPaise || old.barColor != barColor;
}
