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

enum _ErpTab { dashboard, history, reports, more }

enum _MorePage { menu, profile, services, customers, settings, data, tokens }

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
  _MorePage _morePage = _MorePage.menu;
  final _historySearchCtrl = TextEditingController();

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
  }

  @override
  void dispose() {
    _historySearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openPos({ErpCustomer? customer, ErpInvoice? editing}) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BillingPosScreen(
          appState: widget.appState,
          onOpenViewer: widget.onOpenViewer,
          initialCustomer: customer,
          editingInvoice: editing,
        ),
      ),
    );
  }

  void _openMoreSubPage(_MorePage page) {
    setState(() {
      _tab = _ErpTab.more;
      _morePage = page;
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
      final label =
          '${erpDayKey(rep.startMs)}_to_${erpDayKey(rep.endMs)}';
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

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            // Persistent Branded Header Card (Dark Red Native)
            GlowSurface(
              colors: c.hero,
              radius: AppRadii.card,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: const MdiIcon(Mdi.storefrontOutline, size: 22, color: Colors.white),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.shopName.trim().isEmpty
                                    ? 'CSC Billing System'
                                    : profile.shopName,
                                style: AppType.hero(Colors.white).copyWith(fontSize: 19),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                'Complete billing solution with QR code payments',
                                style: AppType.caption(Colors.white.withValues(alpha: 0.85)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => widget.appState.setTheme(
                            c.dark ? ThemePref.light : ThemePref.dark,
                          ),
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              c.dark ? 'Light' : 'Dark',
                              style: AppType.caption(Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TapBounce(
                            onTap: () => _openPos(),
                            borderRadius: BorderRadius.circular(AppRadii.control),
                            child: Container(
                              height: 42,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(AppRadii.control),
                              ),
                              alignment: Alignment.center,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  MdiIcon(Mdi.receiptTextOutline, size: 18, color: c.accent),
                                  const SizedBox(width: 7),
                                  Text('+ New Bill (${erp.peekNextBillNumber()})', style: AppType.label(c.accent)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TapBounce(
                          onTap: () => _openMoreSubPage(_MorePage.data),
                          borderRadius: BorderRadius.circular(AppRadii.control),
                          child: Container(
                            height: 42,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(AppRadii.control),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                            ),
                            alignment: Alignment.center,
                            child: Row(
                              children: [
                                MdiIcon(
                                  Mdi.cloudSyncOutline,
                                  size: 17,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  erp.sheetConfig.isConnected ? 'Synced' : 'Sync',
                                  style: AppType.label(Colors.white),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Mobile-First 5-Item Navigation Bar
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  FilterChipPill(
                    'Dashboard',
                    _tab == _ErpTab.dashboard,
                    onTap: () => setState(() => _tab = _ErpTab.dashboard),
                  ),
                  const SizedBox(width: 8),
                  FilterChipPill(
                    'Billing POS',
                    false,
                    onTap: () => _openPos(),
                  ),
                  const SizedBox(width: 8),
                  FilterChipPill(
                    'History (${erp.invoices.length})',
                    _tab == _ErpTab.history,
                    onTap: () => setState(() => _tab = _ErpTab.history),
                  ),
                  const SizedBox(width: 8),
                  FilterChipPill(
                    'Reports',
                    _tab == _ErpTab.reports,
                    onTap: () => setState(() => _tab = _ErpTab.reports),
                  ),
                  const SizedBox(width: 8),
                  FilterChipPill(
                    'More',
                    _tab == _ErpTab.more,
                    onTap: () => setState(() => _tab = _ErpTab.more),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            if (_tab == _ErpTab.dashboard)
              _buildDashboard(c, erp, todayReport, monthReport),
            if (_tab == _ErpTab.history) _buildHistory(c, erp),
            if (_tab == _ErpTab.reports) _buildReports(c, erp),
            if (_tab == _ErpTab.more) _buildMore(c, erp),
          ],
        ),
      ),
    );
  }

  // ── 1. Dashboard ───────────────────────────────────────────────────────────

  Widget _buildDashboard(
    AppPalette c,
    ErpStore erp,
    ErpPeriodReport todayReport,
    ErpPeriodReport monthReport,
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
        // 5-Card KPI Horizontal Strip
        SizedBox(
          height: 88,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _kpiCard(
                c,
                label: "Today's Income",
                value: formatInr(todayReport.totalCollectedPaise, compactWhole: true),
                badge: 'CASH+UPI',
              ),
              _kpiCard(
                c,
                label: "Today's Bills",
                value: '${todayReport.billsCount}',
                badge: 'COUNT',
              ),
              _kpiCard(
                c,
                label: 'Customers',
                value: '${erp.customers.length}',
                badge: 'CRM',
              ),
              _kpiCard(
                c,
                label: 'Services',
                value: '${erp.services.length}',
                badge: 'RATES',
              ),
              _kpiCard(
                c,
                label: 'Monthly Income',
                value: formatInr(monthReport.totalCollectedPaise, compactWhole: true),
                badge: 'MONTH',
              ),
            ],
          ),
        ),

        // Quick Actions 2x2 Grid
        const GroupLabel('Quick Actions', first: true),
        Row(
          children: [
            _quickTile(
              c,
              icon: Mdi.receiptTextOutline,
              title: 'New Bill',
              subtitle: 'Open Billing POS',
              onTap: () => _openPos(),
            ),
            const SizedBox(width: 10),
            _quickTile(
              c,
              icon: Mdi.accountPlusOutline,
              title: 'Add Customer',
              subtitle: '${erp.customers.length} saved',
              onTap: () => showAddCustomerSheet(context, widget.appState),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _quickTile(
              c,
              icon: Mdi.clipboardListOutline,
              title: 'Manage Services',
              subtitle: 'Rate Card (${erp.services.length})',
              onTap: () => _openMoreSubPage(_MorePage.services),
            ),
            const SizedBox(width: 10),
            _quickTile(
              c,
              icon: Mdi.tuneVariant,
              title: 'Invoice Settings',
              subtitle: '4 Templates & Border',
              onTap: () => _openMoreSubPage(_MorePage.settings),
            ),
          ],
        ),

        // Today's Summary Dark Red Card
        const GroupLabel("Today's Summary"),
        GlowSurface(
          colors: c.hero,
          radius: AppRadii.group,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                _modeBox('Cash', formatInr(todayReport.cashPaise, compactWhole: true)),
                const SizedBox(width: 8),
                _modeBox('UPI', formatInr(todayReport.upiPaise, compactWhole: true)),
                const SizedBox(width: 8),
                _modeBox('Card', formatInr(todayReport.cardPaise + todayReport.bankPaise, compactWhole: true)),
              ],
            ),
          ),
        ),

        // Recent Bills (Last 5)
        GroupLabel(
          'Recent Bills',
          actionLabel: erp.invoices.isNotEmpty ? 'All History' : null,
          onAction: () => setState(() => _tab = _ErpTab.history),
        ),
        if (recentBills.isEmpty)
          GroupCard(
            children: [
              ListRow(
                title: 'No bills generated yet',
                subtitle: 'Tap "New Bill" above to create your first GST & UPI QR bill.',
                leading: MdiIcon(Mdi.receiptOutline, size: 22, color: c.accent),
                onTap: () => _openPos(),
                chevron: true,
              ),
            ],
          )
        else
          GroupCard(
            children: [
              for (final inv in recentBills)
                ListRow(
                  title: '${inv.receiptNo} • ${inv.customerName}',
                  subtitle: '${erpShortDateTime(inv.issuedAt)} • ${paymentModeLabel(inv.paymentMode)}',
                  value: formatInr(inv.totalPaise, compactWhole: true),
                  leading: MdiIcon(Mdi.filePdfBox, size: 21, color: c.accent),
                  chevron: true,
                  onTap: () => showBillInvoiceModal(
                    context,
                    appState: widget.appState,
                    invoice: inv,
                    onOpenViewer: widget.onOpenViewer,
                    onNewBill: () => _openPos(),
                  ),
                ),
            ],
          ),

        // Top Services (by Total Quantity Sold)
        if (topByQty.isNotEmpty) ...[
          const GroupLabel('Top Services (by Quantity Sold)'),
          GroupCard(
            children: [
              for (final s in topByQty.take(5))
                ListRow(
                  title: s.label,
                  subtitle: '${s.count} sold',
                  value: formatInr(s.revenuePaise, compactWhole: true),
                  leading: MdiIcon(Mdi.chartBar, size: 19, color: c.accent),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _kpiCard(
    AppPalette c, {
    required String label,
    required String value,
    required String badge,
  }) =>
      Container(
        width: 148,
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadii.group),
          border: Border.all(color: c.lineStrong, width: 0.7),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: c.accentSoft,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(badge, style: AppType.caption(c.accentInk).copyWith(fontSize: 10)),
            ),
            Text(
              value,
              style: AppType.title(c.ink).copyWith(fontSize: 18),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(label, style: AppType.caption(c.sub), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      );

  Widget _modeBox(String label, String val) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppType.caption(Colors.white.withValues(alpha: 0.8))),
              Text(
                val,
                style: AppType.label(Colors.white),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      );

  Widget _quickTile(
    AppPalette c, {
    required int icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      Expanded(
        child: TapBounce(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.group),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(AppRadii.group),
              border: Border.all(color: c.lineStrong, width: 0.7),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: c.accentSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: MdiIcon(icon, size: 20, color: c.accent),
                ),
                const SizedBox(height: 8),
                Text(title, style: AppType.label(c.ink)),
                Text(subtitle, style: AppType.caption(c.sub)),
              ],
            ),
          ),
        ),
      );

  // ── 2. History ─────────────────────────────────────────────────────────────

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
          hint: 'Search Bill No (CSC-0001), name, mobile...',
          onChanged: (_) => setState(() {}),
        ),
        GroupLabel(
          'Bills History (${bills.length})',
          actionLabel: '+ New Bill',
          onAction: () => _openPos(),
        ),
        if (bills.isEmpty)
          EmptyState(
            graphic: const DocGlyph(),
            title: 'No matching bills',
            subtitle: 'Generated bills appear here sorted newest first.',
            actions: [
              AppBtn(
                '+ New Bill POS',
                icon: Mdi.receiptTextOutline,
                kind: BtnKind.accent,
                onTap: () => _openPos(),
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
                            'View / Edit',
                            false,
                            onTap: () => _openPos(editing: inv),
                          ),
                          FilterChipPill(
                            'Print / Modal',
                            true,
                            onTap: () => showBillInvoiceModal(
                              context,
                              appState: widget.appState,
                              invoice: inv,
                              onOpenViewer: widget.onOpenViewer,
                              onNewBill: () => _openPos(),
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
                                message: 'This removes the bill from History and reconciles Customer Khata.',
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

  // ── 3. Reports (Start/End Pickers + Daily Income Bar Chart + Top Services) ─

  Widget _buildReports(AppPalette c, ErpStore erp) {
    final rep = _generatedReport ?? _computeActiveReport(erp);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupLabel(
          'Date Range',
          first: true,
          actionLabel: _exportingPdf ? 'Exporting...' : 'Export Report PDF',
          onAction: () => _exportReportPdf(erp, rep),
        ),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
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
                      const SizedBox(width: 10),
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
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilterChipPill(
                        'Last 7 Days',
                        false,
                        onTap: () => setState(() {
                          final now = DateTime.now();
                          _reportEnd = DateTime(now.year, now.month, now.day);
                          _reportStart = _reportEnd.subtract(const Duration(days: 6));
                          _generatedReport = _computeActiveReport(erp);
                        }),
                      ),
                      FilterChipPill(
                        'This Month',
                        false,
                        onTap: () => setState(() {
                          final now = DateTime.now();
                          _reportStart = DateTime(now.year, now.month, 1);
                          _reportEnd = DateTime(now.year, now.month, now.day);
                          _generatedReport = _computeActiveReport(erp);
                        }),
                      ),
                      FilterChipPill(
                        'Generate Report',
                        true,
                        onTap: () => setState(() => _generatedReport = _computeActiveReport(erp)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),

        const GroupLabel('Daily Income Bar Chart'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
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
          ],
        ),

        const GroupLabel('Payment Modes Breakdown'),
        GroupCard(
          children: [
            ListRow(
              title: 'Cash Total',
              value: formatInr(rep.cashPaise, compactWhole: true),
              leading: MdiIcon(Mdi.cashMultiple, size: 19, color: c.accent),
            ),
            ListRow(
              title: 'UPI Total',
              value: formatInr(rep.upiPaise, compactWhole: true),
              leading: MdiIcon(Mdi.qrcode, size: 19, color: c.accent),
            ),
            ListRow(
              title: 'Card / Bank Total',
              value: formatInr(rep.cardPaise + rep.bankPaise, compactWhole: true),
              leading: MdiIcon(Mdi.walletOutline, size: 19, color: c.accent),
            ),
            ListRow(
              title: 'Period Total (${rep.billsCount} bills)',
              value: formatInr(rep.totalBilledPaise, compactWhole: true),
              leading: MdiIcon(Mdi.chartBar, size: 19, color: c.accent),
            ),
          ],
        ),

        const GroupLabel('Top Services (by Revenue)'),
        GroupCard(
          children: [
            if (rep.topServices.isEmpty)
              const ListRow(title: 'No services sold in selected range')
            else
              for (final s in rep.topServices)
                ListRow(
                  title: s.label,
                  subtitle: '${s.count} sold',
                  value: formatInr(s.revenuePaise, compactWhole: true),
                  leading: MdiIcon(Mdi.receiptTextOutline, size: 19, color: c.accent),
                ),
          ],
        ),
      ],
    );
  }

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

  // ── 4. More Modules (Profile, Services, Customers, Settings, Data & Sync, Work Tokens)

  Widget _buildMore(AppPalette c, ErpStore erp) {
    if (_morePage != _MorePage.menu) {
      final pageTitle = switch (_morePage) {
        _MorePage.profile => 'Center Profile & QR',
        _MorePage.services => 'Services Rate Card',
        _MorePage.customers => 'Customers CRM',
        _MorePage.settings => 'Invoice Settings',
        _MorePage.data => 'Data & Google Sheets Sync',
        _MorePage.tokens => 'Work Tokens & Cashbook',
        _MorePage.menu => 'More',
      };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BackHeader(
                pageTitle,
                onBack: () => setState(() => _morePage = _MorePage.menu),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_morePage == _MorePage.profile) ErpProfileView(appState: widget.appState),
          if (_morePage == _MorePage.services) ErpServicesView(appState: widget.appState),
          if (_morePage == _MorePage.customers)
            ErpCustomersView(
              appState: widget.appState,
              onUseForBill: (cust) => _openPos(customer: cust),
            ),
          if (_morePage == _MorePage.settings) ErpInvoiceSettingsView(appState: widget.appState),
          if (_morePage == _MorePage.data) ErpDataSyncView(appState: widget.appState),
          if (_morePage == _MorePage.tokens)
            ErpWorkTokensView(appState: widget.appState, onOpenViewer: widget.onOpenViewer),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupLabel('CSC Billing & Center Setup', first: true),
        GroupCard(
          children: [
            ListRow(
              title: 'Profile (Center Logo & UPI QR)',
              subtitle: erp.profile.cscId.isNotEmpty
                  ? '${erp.profile.shopName} • CSC: ${erp.profile.cscId}'
                  : 'Set Center Name, VLE, CSC ID, Mobile, Logo & QR',
              leading: MdiIcon(Mdi.storeOutline, size: 21, color: c.accent),
              chevron: true,
              onTap: () => setState(() => _morePage = _MorePage.profile),
            ),
            ListRow(
              title: 'Services (${erp.services.length})',
              subtitle: 'Government, Banking, Insurance, Recharge & Other rates',
              leading: MdiIcon(Mdi.receiptTextOutline, size: 21, color: c.accent),
              chevron: true,
              onTap: () => setState(() => _morePage = _MorePage.services),
            ),
            ListRow(
              title: 'Customers (${erp.customers.length})',
              subtitle: 'Search customers, "Use for Bill" & Udhar Khata',
              leading: MdiIcon(Mdi.accountGroupOutline, size: 21, color: c.accent),
              chevron: true,
              onTap: () => setState(() => _morePage = _MorePage.customers),
            ),
            ListRow(
              title: 'Invoice Settings & Templates',
              subtitle: '4 Templates, Primary Colors, Borders & Live Preview',
              leading: MdiIcon(Mdi.tuneVariant, size: 21, color: c.accent),
              chevron: true,
              onTap: () => setState(() => _morePage = _MorePage.settings),
            ),
            ListRow(
              title: 'Data & Google Sheets Master Sync',
              subtitle: 'JSON Backup/Restore & 4-in-1 Google Sheets live sync',
              leading: MdiIcon(Mdi.cloudSyncOutline, size: 21, color: c.accent),
              chevron: true,
              onTap: () => setState(() => _morePage = _MorePage.data),
            ),
          ],
        ),
        const GroupLabel('Counter Operations'),
        GroupCard(
          children: [
            ListRow(
              title: 'Work Tokens, Cashbook & Portals',
              subtitle: '+ Naya Kaam tokens (${erp.workOrders.length}), expenses & govt links',
              leading: MdiIcon(Mdi.clipboardListOutline, size: 21, color: c.accent),
              chevron: true,
              onTap: () => setState(() => _morePage = _MorePage.tokens),
            ),
          ],
        ),
      ],
    );
  }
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
