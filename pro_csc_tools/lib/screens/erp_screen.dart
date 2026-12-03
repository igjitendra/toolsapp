import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';
import 'billing_pos_screen.dart';
import 'erp_sheets.dart';

enum _ErpSection { overview, bills, tokens, khata, setup }

enum _ReportRange { today, week, month, all }

enum _BillFilter { all, paid, due }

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
  _ErpSection _section = _ErpSection.overview;
  final _searchCtrl = TextEditingController();

  WorkOrderStatus? _statusFilter;
  bool _khataOnlyDue = false;
  _BillFilter _billFilter = _BillFilter.all;
  _ReportRange _reportRange = _ReportRange.today;
  String _serviceCatFilter = 'All';
  ReceiptFormat _receiptFmt = ReceiptFormat.a4;
  bool _exporting = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  (int startMs, int endMs, String label) _rangeBounds(_ReportRange r) {
    final now = DateTime.now();
    final endMs = DateTime(now.year, now.month, now.day, 23, 59, 59, 999).millisecondsSinceEpoch;
    switch (r) {
      case _ReportRange.today:
        final start = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
        return (start, endMs, 'Today');
      case _ReportRange.week:
        final weekAgo = now.subtract(const Duration(days: 6));
        final start = DateTime(weekAgo.year, weekAgo.month, weekAgo.day).millisecondsSinceEpoch;
        return (start, endMs, 'Last 7 Days');
      case _ReportRange.month:
        final start = DateTime(now.year, now.month, 1).millisecondsSinceEpoch;
        return (start, endMs, 'This Month');
      case _ReportRange.all:
        return (0, endMs, 'All Time');
    }
  }

  Future<void> _openPos({ErpCustomer? customer}) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BillingPosScreen(
          appState: widget.appState,
          onOpenViewer: widget.onOpenViewer,
          initialCustomer: customer,
        ),
      ),
    );
  }

  (Color bg, Color fg) _statusColors(AppPalette c, WorkOrderStatus s) => switch (s) {
        WorkOrderStatus.readyForPickup || WorkOrderStatus.delivered => (
            const Color(0xFFDCFCE7),
            const Color(0xFF15803D),
          ),
        WorkOrderStatus.portalHold => (c.accentSoft, c.accentInk),
        WorkOrderStatus.cancelled => (c.sunken, c.faint),
        WorkOrderStatus.queued ||
        WorkOrderStatus.inProgress ||
        WorkOrderStatus.submitted =>
          (c.sunken, c.ink),
      };

  Future<void> _exportPeriodReportPdf(_ReportRange range) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final (startMs, endMs, label) = _rangeBounds(range);
      final erp = widget.appState.erp;
      final rep = erp.periodReport(startMs: startMs, endMs: endMs);
      final periodBills = erp.invoices
          .where((i) => i.issuedAt >= startMs && i.issuedAt <= endMs)
          .toList();
      final bytes = await buildErpReportPdf(
        report: rep,
        profile: erp.profile,
        periodLabel: label,
        invoices: periodBills,
      );
      final stamp = erpDayKey(DateTime.now().millisecondsSinceEpoch).replaceAll('-', '');
      final name = 'CSC_Report_${label.replaceAll(' ', '_')}_$stamp.pdf';
      final file = File(p.join(erp.receiptsFolder.path, name));
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      widget.onOpenViewer(file.path, name);
    } catch (e) {
      if (mounted) showErpToast(context, 'Report export failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportJsonBackup() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final erp = widget.appState.erp;
      final jsonStr = erp.exportBackupJson();
      final stamp = erpDayKey(DateTime.now().millisecondsSinceEpoch).replaceAll('-', '');
      final fileName = 'ProCscTools_ERP_Backup_$stamp.json';
      final outFile = File(p.join(erp.receiptsFolder.path, fileName));
      await outFile.writeAsString(jsonStr, flush: true);
      await PlatformFiles.shareFile(outFile.path, title: fileName);
      if (mounted) showErpToast(context, 'Backup exported: $fileName');
    } catch (e) {
      if (mounted) showErpToast(context, 'Backup failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _importJsonBackup() async {
    try {
      final picked = await FilePicker.pickFile(type: FileType.any);
      if (picked == null) return;
      final String raw;
      final bytes = await picked.xFile.readAsBytes();
      if (bytes.isNotEmpty) {
        raw = utf8.decode(bytes);
      } else if (picked.path != null && picked.path!.isNotEmpty) {
        raw = await File(picked.path!).readAsString();
      } else {
        if (mounted) showErpToast(context, 'Could not read selected file.', isError: true);
        return;
      }
      if (!mounted) return;
      final ok = await showConfirmDialog(
        context,
        title: 'Restore ERP Backup?',
        message: 'Current bills, customers, khata and work orders will be replaced by ${picked.name}.',
        confirmLabel: 'Restore Now',
      );
      if (!ok || !mounted) return;
      widget.appState.erp.importBackupJson(raw);
      showErpToast(context, 'Backup restored cleanly');
    } catch (e) {
      if (mounted) showErpToast(context, 'Restore failed: $e', isError: true);
    }
  }

  Future<void> _resetErpData() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Clear All ERP Transactions?',
      message: 'Deletes all bills, customers, khata entries, work orders, and cashbook records. Your Shop Profile will be kept.',
      confirmLabel: 'Clear Data',
      danger: true,
    );
    if (!ok || !mounted) return;
    widget.appState.erp.resetAllData(keepProfile: true);
    showErpToast(context, 'All ERP transaction data cleared');
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final erp = widget.appState.erp;
    final profile = erp.profile;
    final summary = erp.dailySummary();
    final (monthStart, monthEnd, _) = _rangeBounds(_ReportRange.month);
    final monthReport = erp.periodReport(startMs: monthStart, endMs: monthEnd);

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            // Header
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.shopName,
                        style: AppType.hero(c.ink).copyWith(fontSize: 22),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (profile.cscId.trim().isNotEmpty) 'CSC: ${profile.cscId}',
                          erpDayKey(DateTime.now().millisecondsSinceEpoch),
                        ].join(' • '),
                        style: AppType.small(c.sub),
                      ),
                    ],
                  ),
                ),
                TapBounce(
                  onTap: () => showShopProfileSheet(context, widget.appState),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: c.lineStrong, width: 0.7),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MdiIcon(Mdi.storeOutline, size: 16, color: c.accent),
                        const SizedBox(width: 6),
                        Text('Shop', style: AppType.label(c.ink)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Dark Red Hero Summary
            GlowSurface(
              colors: c.hero,
              radius: AppRadii.card,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TODAY NET COUNTER CASH',
                              style: AppType.caption(Colors.white.withValues(alpha: 0.85)),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              formatInr(summary.netCashPaise, compactWhole: true),
                              style: AppType.hero(Colors.white).copyWith(fontSize: 28),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'Collected ${formatInr(summary.collectedPaise, compactWhole: true)}',
                            style: AppType.caption(Colors.white),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _heroStat('Month Sales', formatInr(monthReport.totalBilledPaise, compactWhole: true)),
                        const SizedBox(width: 8),
                        _heroStat('Pending Udhar', formatInr(summary.totalOutstandingUdharPaise, compactWhole: true)),
                        const SizedBox(width: 8),
                        _heroStat('Active Kaam', '${summary.activeQueueCount}'),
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
                              height: 44,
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
                                  Text('+ New Bill POS', style: AppType.label(c.accent)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TapBounce(
                            onTap: () => showNewWorkOrderSheet(context, widget.appState),
                            borderRadius: BorderRadius.circular(AppRadii.control),
                            child: Container(
                              height: 44,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(AppRadii.control),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                              ),
                              alignment: Alignment.center,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const MdiIcon(Mdi.plus, size: 17, color: Colors.white),
                                  const SizedBox(width: 5),
                                  Text('Naya Kaam', style: AppType.label(Colors.white)),
                                ],
                              ),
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

            // Clear 5-section navigation pill bar
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  FilterChipPill(
                    'Overview',
                    _section == _ErpSection.overview,
                    onTap: () => setState(() => _section = _ErpSection.overview),
                  ),
                  const SizedBox(width: 8),
                  FilterChipPill(
                    'Bills & Reports',
                    _section == _ErpSection.bills,
                    onTap: () => setState(() => _section = _ErpSection.bills),
                  ),
                  const SizedBox(width: 8),
                  FilterChipPill(
                    'Work Tokens (${summary.activeQueueCount})',
                    _section == _ErpSection.tokens,
                    onTap: () => setState(() => _section = _ErpSection.tokens),
                  ),
                  const SizedBox(width: 8),
                  FilterChipPill(
                    'Customer Khata',
                    _section == _ErpSection.khata,
                    onTap: () => setState(() => _section = _ErpSection.khata),
                  ),
                  const SizedBox(width: 8),
                  FilterChipPill(
                    'Setup & Backup',
                    _section == _ErpSection.setup,
                    onTap: () => setState(() => _section = _ErpSection.setup),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            if (_section == _ErpSection.overview) _buildOverviewSection(c, erp, summary, monthReport),
            if (_section == _ErpSection.bills) _buildBillsAndReportsSection(c, erp),
            if (_section == _ErpSection.tokens) _buildTokensSection(c, erp),
            if (_section == _ErpSection.khata) _buildKhataSection(c, erp, summary),
            if (_section == _ErpSection.setup) _buildSetupSection(c, erp, summary),
          ],
        ),
      ),
    );
  }

  Widget _heroStat(String label, String value) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppType.caption(Colors.white.withValues(alpha: 0.8))),
              const SizedBox(height: 1),
              Text(
                value,
                style: AppType.label(Colors.white),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      );

  // ── 1. Overview Dashboard ──────────────────────────────────────────────────

  Widget _buildOverviewSection(
    AppPalette c,
    ErpStore erp,
    ErpDailySummary summary,
    ErpPeriodReport monthReport,
  ) {
    final (tStart, tEnd, _) = _rangeBounds(_ReportRange.today);
    final todayReport = erp.periodReport(startMs: tStart, endMs: tEnd);
    final recentBills = erp.invoices.take(5).toList();
    final pendingReminders = erp.reminders.where((r) => !r.isDone).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupLabel('Quick Actions', first: true),
        Row(
          children: [
            _quickTile(
              c,
              icon: Mdi.receiptTextOutline,
              title: 'New Bill POS',
              subtitle: 'Cart, GST, PDF & UPI QR',
              onTap: () => _openPos(),
            ),
            const SizedBox(width: 10),
            _quickTile(
              c,
              icon: Mdi.clipboardListOutline,
              title: 'Naya Kaam',
              subtitle: 'Token ${erp.nextTokenNumber(summary.dayKey)}',
              onTap: () => showNewWorkOrderSheet(context, widget.appState),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _quickTile(
              c,
              icon: Mdi.accountPlusOutline,
              title: 'Add Customer',
              subtitle: '${erp.customers.length} saved',
              onTap: () => showAddCustomerSheet(context, widget.appState),
            ),
            const SizedBox(width: 10),
            _quickTile(
              c,
              icon: Mdi.chartBar,
              title: 'Sales Reports',
              subtitle: 'Daily & monthly split',
              onTap: () => setState(() => _section = _ErpSection.bills),
            ),
          ],
        ),

        const GroupLabel('Today Payment Breakdown'),
        GroupCard(
          children: [
            ListRow(
              title: 'Cash Collected',
              leading: MdiIcon(Mdi.cashMultiple, size: 20, color: c.accent),
              value: formatInr(todayReport.cashPaise, compactWhole: true),
            ),
            ListRow(
              title: 'UPI / QR Collected',
              leading: MdiIcon(Mdi.qrcode, size: 20, color: c.accent),
              value: formatInr(todayReport.upiPaise, compactWhole: true),
            ),
            ListRow(
              title: 'Bank / Card',
              leading: MdiIcon(Mdi.walletOutline, size: 20, color: c.accent),
              value: formatInr(todayReport.bankPaise, compactWhole: true),
            ),
            ListRow(
              title: 'Shop Expenses / Wallet Out',
              leading: MdiIcon(Mdi.currencyInr, size: 20, color: c.sub),
              value: '-${formatInr(summary.expensePaise + summary.walletTopupPaise, compactWhole: true)}',
              onTap: () => setState(() => _section = _ErpSection.setup),
              chevron: true,
            ),
          ],
        ),

        GroupLabel(
          'Recent Bills',
          actionLabel: erp.invoices.isNotEmpty ? 'All Bills' : null,
          onAction: () => setState(() => _section = _ErpSection.bills),
        ),
        if (recentBills.isEmpty)
          GroupCard(
            children: [
              ListRow(
                title: 'No bills generated yet',
                subtitle: 'Tap "+ New Bill POS" above to create your first bill with A4/Thermal PDF.',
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
                  value: inv.duePaise > 0
                      ? 'Due ${formatInr(inv.duePaise, compactWhole: true)}'
                      : formatInr(inv.totalPaise, compactWhole: true),
                  leading: MdiIcon(Mdi.filePdfBox, size: 22, color: c.accent),
                  onTap: () => generateAndOpenReceiptPdf(
                    context,
                    appState: widget.appState,
                    invoice: inv,
                    format: _receiptFmt,
                    onOpenViewer: widget.onOpenViewer,
                  ),
                ),
            ],
          ),

        if (monthReport.topServices.isNotEmpty) ...[
          const GroupLabel('Top Services This Month'),
          GroupCard(
            children: [
              for (final s in monthReport.topServices.take(5))
                ListRow(
                  title: s.label,
                  subtitle: '${s.count} billed',
                  value: formatInr(s.revenuePaise, compactWhole: true),
                  leading: MdiIcon(Mdi.chartBar, size: 19, color: c.accent),
                ),
            ],
          ),
        ],

        if (pendingReminders.isNotEmpty) ...[
          GroupLabel(
            'Upcoming Reminders (${pendingReminders.length})',
            actionLabel: '+ Add',
            onAction: () => showAddReminderSheet(context, widget.appState),
          ),
          GroupCard(
            children: [
              for (final r in pendingReminders.take(3))
                ListRow(
                  title: r.title,
                  subtitle: 'Due ${erpDayKey(r.remindAt)}',
                  leading: MdiIcon(Mdi.bellOutline, size: 20, color: c.accent),
                  trailing: IconButton(
                    icon: MdiIcon(Mdi.check, size: 18, color: c.accent),
                    onPressed: () => erp.toggleReminderDone(r.id),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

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
                const SizedBox(height: 10),
                Text(title, style: AppType.label(c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(subtitle, style: AppType.caption(c.sub), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ),
      );

  // ── 2. Bills & Sales Reports ───────────────────────────────────────────────

  Widget _buildBillsAndReportsSection(AppPalette c, ErpStore erp) {
    final (startMs, endMs, rangeLabel) = _rangeBounds(_reportRange);
    final rep = erp.periodReport(startMs: startMs, endMs: endMs);
    final q = _searchCtrl.text.trim().toLowerCase();

    final filteredBills = erp.invoices.where((inv) {
      if (_billFilter == _BillFilter.paid && inv.duePaise > 0) return false;
      if (_billFilter == _BillFilter.due && inv.duePaise <= 0) return false;
      if (q.isEmpty) return true;
      return inv.receiptNo.toLowerCase().contains(q) ||
          inv.customerName.toLowerCase().contains(q) ||
          inv.customerPhone.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupLabel(
          'Sales & Profit Report ($rangeLabel)',
          first: true,
          actionLabel: _exporting ? 'Exporting...' : 'Export PDF',
          onAction: () => _exportPeriodReportPdf(_reportRange),
        ),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              FilterChipPill('Today', _reportRange == _ReportRange.today, onTap: () => setState(() => _reportRange = _ReportRange.today)),
              const SizedBox(width: 8),
              FilterChipPill('7 Days', _reportRange == _ReportRange.week, onTap: () => setState(() => _reportRange = _ReportRange.week)),
              const SizedBox(width: 8),
              FilterChipPill('Month', _reportRange == _ReportRange.month, onTap: () => setState(() => _reportRange = _ReportRange.month)),
              const SizedBox(width: 8),
              FilterChipPill('All Time', _reportRange == _ReportRange.all, onTap: () => setState(() => _reportRange = _ReportRange.all)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        GroupCard(
          children: [
            ListRow(
              title: 'Total Billed (${rep.billsCount} bills)',
              value: formatInr(rep.totalBilledPaise, compactWhole: true),
              leading: MdiIcon(Mdi.receiptTextOutline, size: 19, color: c.accent),
            ),
            ListRow(
              title: 'Total Collected',
              value: formatInr(rep.totalCollectedPaise, compactWhole: true),
              leading: MdiIcon(Mdi.cashPlus, size: 19, color: c.accent),
            ),
            ListRow(
              title: 'Pending Udhar / Due',
              value: formatInr(rep.totalDuePaise, compactWhole: true),
              leading: MdiIcon(Mdi.walletOutline, size: 19, color: rep.totalDuePaise > 0 ? c.accent : c.sub),
            ),
            if (rep.taxPaise > 0 || rep.discountPaise > 0)
              ListRow(
                title: 'GST & Discounts',
                subtitle: 'Discount -${formatInr(rep.discountPaise, compactWhole: true)}',
                value: 'GST ${formatInr(rep.taxPaise, compactWhole: true)}',
              ),
            ListRow(
              title: 'Mode Split (Cash / UPI / Bank)',
              subtitle: 'Cash ${formatInr(rep.cashPaise, compactWhole: true)} • UPI ${formatInr(rep.upiPaise, compactWhole: true)} • Bank ${formatInr(rep.bankPaise, compactWhole: true)}',
            ),
          ],
        ),

        GroupLabel(
          'Bill History (${filteredBills.length})',
          actionLabel: '+ New Bill POS',
          onAction: () => _openPos(),
        ),
        SearchBox(
          controller: _searchCtrl,
          hint: 'Search receipt no, name, mobile...',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: SegmentedPill<_BillFilter>(
                items: const [
                  (_BillFilter.all, 'All'),
                  (_BillFilter.paid, 'Paid'),
                  (_BillFilter.due, 'Due'),
                ],
                value: _billFilter,
                onChanged: (v) => setState(() => _billFilter = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            FilterChipPill('A4 PDF', _receiptFmt == ReceiptFormat.a4, onTap: () => setState(() => _receiptFmt = ReceiptFormat.a4)),
            FilterChipPill('80mm', _receiptFmt == ReceiptFormat.thermal80, onTap: () => setState(() => _receiptFmt = ReceiptFormat.thermal80)),
            FilterChipPill('58mm', _receiptFmt == ReceiptFormat.thermal58, onTap: () => setState(() => _receiptFmt = ReceiptFormat.thermal58)),
          ],
        ),
        const SizedBox(height: 10),

        if (filteredBills.isEmpty)
          EmptyState(
            graphic: const DocGlyph(),
            title: 'No matching bills',
            subtitle: 'Generate a bill in New Bill POS to see full history and reprint receipts anytime.',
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
              for (final inv in filteredBills)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${inv.receiptNo} • ${inv.customerName}',
                              style: AppType.item(c.ink),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            formatInr(inv.totalPaise, compactWhole: true),
                            style: AppType.label(c.ink),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${erpShortDateTime(inv.issuedAt)} • ${inv.items.length} item(s) • ${paymentModeLabel(inv.paymentMode)}'
                        '${inv.customerPhone.isNotEmpty ? ' • ${inv.customerPhone}' : ''}',
                        style: AppType.small(c.sub),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (inv.duePaise > 0) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: c.accentSoft,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Due ${formatInr(inv.duePaise, compactWhole: true)}',
                                style: AppType.caption(c.accentInk),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilterChipPill(
                              'Collect Due',
                              true,
                              onTap: () => showCollectBillDueSheet(context, widget.appState, inv),
                            ),
                          ] else
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDCFCE7),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'PAID',
                                style: AppType.caption(const Color(0xFF15803D)),
                              ),
                            ),
                          const Spacer(),
                          IconButton(
                            tooltip: 'Reprint PDF',
                            icon: MdiIcon(Mdi.printerOutline, size: 19, color: c.accent),
                            onPressed: () => generateAndOpenReceiptPdf(
                              context,
                              appState: widget.appState,
                              invoice: inv,
                              format: _receiptFmt,
                              onOpenViewer: widget.onOpenViewer,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Share WhatsApp',
                            icon: MdiIcon(Mdi.whatsapp, size: 19, color: c.accent),
                            onPressed: () {
                              final msg = StringBuffer()
                                ..writeln('*${erp.profile.shopName}*')
                                ..writeln('Receipt: ${inv.receiptNo}')
                                ..writeln('Customer: ${inv.customerName}')
                                ..writeln('Total: ${formatInr(inv.totalPaise, compactWhole: true)}')
                                ..writeln('Paid: ${formatInr(inv.paidPaise, compactWhole: true)}');
                              if (inv.duePaise > 0) {
                                msg.writeln('Balance Due: ${formatInr(inv.duePaise, compactWhole: true)}');
                              }
                              shareWhatsAppOrText(
                                context,
                                phone: inv.customerPhone,
                                message: msg.toString(),
                              );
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

  // ── 3. Work Order Tokens ───────────────────────────────────────────────────

  Widget _buildTokensSection(AppPalette c, ErpStore erp) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = erp.workOrders.where((o) {
      if (_statusFilter != null && o.status != _statusFilter) return false;
      if (q.isEmpty) return true;
      return o.title.toLowerCase().contains(q) ||
          o.customerName.toLowerCase().contains(q) ||
          o.customerPhone.toLowerCase().contains(q) ||
          o.tokenNumber.toLowerCase().contains(q) ||
          o.portalRefNo.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchBox(
          controller: _searchCtrl,
          hint: 'Search token, customer, application ref...',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              FilterChipPill('All', _statusFilter == null, onTap: () => setState(() => _statusFilter = null)),
              const SizedBox(width: 8),
              for (final s in const [
                WorkOrderStatus.queued,
                WorkOrderStatus.inProgress,
                WorkOrderStatus.submitted,
                WorkOrderStatus.portalHold,
                WorkOrderStatus.readyForPickup,
                WorkOrderStatus.delivered,
              ]) ...[
                FilterChipPill(
                  workOrderStatusLabel(s),
                  _statusFilter == s,
                  onTap: () => setState(() => _statusFilter = _statusFilter == s ? null : s),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        GroupLabel(
          'Token Queue (${filtered.length})',
          actionLabel: '+ Naya Kaam',
          onAction: () => showNewWorkOrderSheet(context, widget.appState),
        ),
        if (filtered.isEmpty)
          EmptyState(
            graphic: const DocGlyph(),
            title: erp.workOrders.isEmpty ? 'No tokens yet' : 'No matching tokens',
            subtitle: 'Track Caste/Income/Domicile, PAN, Ayushman or Ration jobs with token numbers.',
            actions: [
              AppBtn(
                '+ Naya Kaam',
                icon: Mdi.plus,
                kind: BtnKind.accent,
                onTap: () => showNewWorkOrderSheet(context, widget.appState),
              ),
            ],
          )
        else
          GroupCard(
            children: [
              for (final o in filtered) _workOrderRow(c, erp, o),
            ],
          ),
      ],
    );
  }

  Widget _workOrderRow(AppPalette c, ErpStore erp, ErpWorkOrder o) {
    final (sBg, sFg) = _statusColors(c, o.status);
    return ListRow(
      title: '${o.tokenNumber} • ${o.title}',
      subtitle: '${o.customerName}${o.portalRefNo.isNotEmpty ? ' • Ref ${o.portalRefNo}' : ''}',
      value: o.duePaise > 0
          ? 'Due ${formatInr(o.duePaise, compactWhole: true)}'
          : formatInr(o.totalBillPaise, compactWhole: true),
      leading: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: sBg, borderRadius: BorderRadius.circular(8)),
        child: Text(workOrderStatusLabel(o.status), style: AppType.caption(sFg)),
      ),
      chevron: true,
      onTap: () => showWorkOrderDetailSheet(
        context,
        appState: widget.appState,
        orderId: o.id,
        onOpenViewer: widget.onOpenViewer,
      ),
    );
  }

  // ── 4. Customer Khata ──────────────────────────────────────────────────────

  Widget _buildKhataSection(AppPalette c, ErpStore erp, ErpDailySummary summary) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final custs = erp.customers.where((cust) {
      if (cust.isArchived) return false;
      if (_khataOnlyDue && cust.balancePaise <= 0) return false;
      if (q.isEmpty) return true;
      return cust.name.toLowerCase().contains(q) ||
          cust.phone.toLowerCase().contains(q) ||
          cust.villageWard.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupCard(
          children: [
            ListRow(
              title: 'Total Market Udhar Receivable',
              subtitle: '${erp.customers.where((e) => e.balancePaise > 0).length} customers with pending balance',
              value: formatInr(summary.totalOutstandingUdharPaise, compactWhole: true),
              leading: MdiIcon(Mdi.walletOutline, size: 22, color: c.accent),
              trailing: IconButton(
                icon: MdiIcon(Mdi.accountPlusOutline, size: 21, color: c.accent),
                onPressed: () => showAddCustomerSheet(context, widget.appState),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SearchBox(
          controller: _searchCtrl,
          hint: 'Search customer name, mobile, village...',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            FilterChipPill('All Customers', !_khataOnlyDue, onTap: () => setState(() => _khataOnlyDue = false)),
            const SizedBox(width: 8),
            FilterChipPill('Udhar Only', _khataOnlyDue, onTap: () => setState(() => _khataOnlyDue = true)),
          ],
        ),
        GroupLabel(
          'Customer Ledger (${custs.length})',
          actionLabel: '+ Add Customer',
          onAction: () => showAddCustomerSheet(context, widget.appState),
        ),
        if (custs.isEmpty)
          EmptyState(
            graphic: MdiIcon(Mdi.accountGroupOutline, size: 54, color: c.accent),
            title: 'No matching customers',
            subtitle: 'Add CSC customers to manage Udhar/Jama khata and quick 10-digit billing lookup.',
            actions: [
              AppBtn(
                '+ Add Customer',
                icon: Mdi.accountPlusOutline,
                kind: BtnKind.accent,
                onTap: () => showAddCustomerSheet(context, widget.appState),
              ),
            ],
          )
        else
          GroupCard(
            children: [
              for (final cust in custs)
                ListRow(
                  title: cust.name,
                  subtitle: [
                    if (cust.phone.isNotEmpty) cust.phone,
                    if (cust.villageWard.isNotEmpty) cust.villageWard,
                  ].join(' • '),
                  value: cust.balancePaise > 0
                      ? 'Udhar ${formatInr(cust.balancePaise, compactWhole: true)}'
                      : cust.balancePaise < 0
                          ? 'Adv ${formatInr(cust.balancePaise.abs(), compactWhole: true)}'
                          : 'Clear',
                  leading: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: c.accentSoft,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      cust.name.isNotEmpty ? cust.name[0].toUpperCase() : 'C',
                      style: AppType.label(c.accentInk),
                    ),
                  ),
                  trailing: IconButton(
                    tooltip: 'Create Bill',
                    icon: MdiIcon(Mdi.receiptOutline, size: 19, color: c.accent),
                    onPressed: () => _openPos(customer: cust),
                  ),
                  onTap: () => showCustomerKhataSheet(
                    context,
                    appState: widget.appState,
                    customerId: cust.id,
                  ),
                ),
            ],
          ),
      ],
    );
  }

  // ── 5. Setup, Rate Card, Cashbook & Backup ─────────────────────────────────

  Widget _buildSetupSection(
    AppPalette c,
    ErpStore erp,
    ErpDailySummary summary,
  ) {
    final allServices = erp.services;
    final filteredServices = _serviceCatFilter == 'All'
        ? allServices
        : allServices.where((s) => s.category == _serviceCatFilter).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupLabel('Shop Profile & Invoice Setup', first: true),
        GroupCard(
          children: [
            ListRow(
              title: erp.profile.shopName,
              subtitle: erp.profile.upiId.isNotEmpty
                  ? 'UPI QR active: ${erp.profile.upiId}'
                  : 'Tap to add Shop Name, CSC ID, UPI ID & GSTIN',
              leading: MdiIcon(Mdi.storefrontOutline, size: 22, color: c.accent),
              chevron: true,
              onTap: () => showShopProfileSheet(context, widget.appState),
            ),
          ],
        ),

        GroupLabel(
          'Service Rate Card (${filteredServices.length})',
          actionLabel: '+ Add Service',
          onAction: () => showServiceRateSheet(context, widget.appState),
        ),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final cat in ['All', ...kErpServiceCategories]) ...[
                FilterChipPill(
                  cat,
                  _serviceCatFilter == cat,
                  onTap: () => setState(() => _serviceCatFilter = cat),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        GroupCard(
          children: [
            for (final s in filteredServices)
              ListRow(
                title: s.nameEn,
                subtitle: '${s.category} • Fee ${formatInr(s.defaultFeePaise, compactWhole: true)}'
                    '${s.govtChallanPaise > 0 ? ' + Govt ${formatInr(s.govtChallanPaise, compactWhole: true)}' : ''}',
                value: formatInr(s.totalChargePaise, compactWhole: true),
                trailing: IconButton(
                  icon: MdiIcon(Mdi.trashCanOutline, size: 18, color: c.sub),
                  onPressed: () => erp.deleteService(s.id),
                ),
                onTap: () => showServiceRateSheet(context, widget.appState, existing: s),
              ),
          ],
        ),

        GroupLabel(
          'Daily Cashbook & Shop Expenses',
          actionLabel: '+ Add Entry',
          onAction: () => showAddCashEntrySheet(context, widget.appState),
        ),
        GroupCard(
          children: [
            ListRow(
              title: 'Today Net Cash',
              subtitle: 'Expenses ${formatInr(summary.expensePaise, compactWhole: true)} • Wallet ${formatInr(summary.walletTopupPaise, compactWhole: true)}',
              value: formatInr(summary.netCashPaise, compactWhole: true),
              leading: MdiIcon(Mdi.cashMultiple, size: 20, color: c.accent),
            ),
            for (final ce in erp.cashEntries.take(8))
              ListRow(
                title: ce.title,
                subtitle: '${ce.category} • ${erpShortDateTime(ce.entryAt)}',
                value: formatInr(ce.amountPaise, compactWhole: true),
                trailing: IconButton(
                  icon: MdiIcon(Mdi.close, size: 17, color: c.sub),
                  onPressed: () => erp.deleteCashEntry(ce.id),
                ),
              ),
          ],
        ),

        GroupLabel(
          'Govt Portals',
          actionLabel: '+ Add Portal',
          onAction: () => showAddBookmarkSheet(context, widget.appState),
        ),
        GroupCard(
          children: [
            for (final bm in erp.bookmarks.take(8))
              ListRow(
                title: bm.name,
                subtitle: bm.category,
                leading: MdiIcon(Mdi.web, size: 20, color: c.accent),
                trailing: IconButton(
                  icon: MdiIcon(bm.isPinned ? Mdi.pin : Mdi.pinOutline, size: 18, color: bm.isPinned ? c.accent : c.sub),
                  onPressed: () => erp.toggleBookmarkPin(bm.id),
                ),
                onTap: () => PlatformFiles.openUrl(bm.url),
              ),
          ],
        ),

        const GroupLabel('Offline JSON Backup & Recovery'),
        GroupCard(
          children: [
            ListRow(
              title: 'Export JSON Backup',
              subtitle: 'Save & share all bills, customers, khata and rates as .json',
              leading: MdiIcon(Mdi.downloadOutline, size: 21, color: c.accent),
              chevron: true,
              onTap: _exportJsonBackup,
            ),
            ListRow(
              title: 'Restore from JSON Backup',
              subtitle: 'Import an exported ProCscTools ERP .json file',
              leading: MdiIcon(Mdi.restore, size: 21, color: c.accent),
              chevron: true,
              onTap: _importJsonBackup,
            ),
            ListRow(
              title: 'Clear Transactional Data',
              subtitle: 'Erase bills, khata and tokens while keeping Shop Profile',
              leading: MdiIcon(Mdi.deleteOutline, size: 21, color: c.accent),
              danger: true,
              chevron: true,
              onTap: _resetErpData,
            ),
          ],
        ),
      ],
    );
  }
}
