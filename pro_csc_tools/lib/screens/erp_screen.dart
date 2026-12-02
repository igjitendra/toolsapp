import 'package:flutter/material.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';
import 'erp_sheets.dart';

enum _ErpSection { desk, khata, cashBill, shop }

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
  _ErpSection _section = _ErpSection.desk;
  final _searchCtrl = TextEditingController();
  WorkOrderStatus? _statusFilter;
  ReceiptFormat _receiptFmt = ReceiptFormat.a4;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  (Color bg, Color fg) _statusColors(AppPalette c, WorkOrderStatus s) => switch (s) {
        WorkOrderStatus.readyForPickup || WorkOrderStatus.delivered => (
            const Color(0xFFDCFCE7),
            const Color(0xFF15803D),
          ),
        WorkOrderStatus.portalHold => (
            const Color(0xFFFEF3C7),
            const Color(0xFFB45309),
          ),
        WorkOrderStatus.cancelled => (c.sunken, c.sub),
        _ => (c.accentSoft, c.accentInk),
      };

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final erp = widget.appState.erp;
    final summary = erp.dailySummary();
    final q = _searchCtrl.text.trim().toLowerCase();

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 140),
      children: [
        // Top Header + Shop Profile + Scanner shortcut
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('CSC Shop ERP', style: AppType.largeTitle(c.ink).copyWith(fontSize: 28)),
                  GestureDetector(
                    onTap: () => showShopProfileSheet(context, widget.appState),
                    child: Row(
                      children: [
                        MdiIcon(Mdi.storefrontOutline, size: 15, color: c.accent),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            erp.profile.shopName,
                            style: AppType.small(c.sub),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 4),
                        MdiIcon(Mdi.pencilOutline, size: 13, color: c.faint),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            TapBounce(
              scaleTo: 0.94,
              borderRadius: BorderRadius.circular(999),
              onTap: () => showNewWorkOrderSheet(context, widget.appState),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: c.accent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MdiIcon(Mdi.plus, size: 18, color: Colors.white),
                    const SizedBox(width: 4),
                    Text('Naya Kaam', style: AppType.label(Colors.white)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Today Shop Summary Hero Card
        GlowSurface(
          colors: c.hero,
          radius: AppRadii.card,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TODAY NET CASH (${summary.dayKey})',
                            style: AppType.caption(Colors.white.withValues(alpha: 0.78)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            formatInr(summary.netCashPaise, compactWhole: true),
                            style: AppType.title(Colors.white).copyWith(fontSize: 24),
                          ),
                        ],
                      ),
                    ),
                    TapBounce(
                      scaleTo: 0.94,
                      borderRadius: BorderRadius.circular(999),
                      onTap: widget.onOpenScanner,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            MdiIcon(Mdi.cameraPlusOutline, size: 17, color: Colors.white),
                            const SizedBox(width: 5),
                            Text('Scan', style: AppType.label(Colors.white)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _heroStat('Queue', '${summary.activeQueueCount}'),
                    _heroStat('Ready', '${summary.readyCount}'),
                    _heroStat(
                      'Udhar Due',
                      formatInr(summary.totalOutstandingUdharPaise, compactWhole: true),
                    ),
                    _heroStat('Alerts', '${summary.pendingRemindersCount}'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // ERP 4-Module Switcher Pills
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _sectionTab(c, _ErpSection.desk, Mdi.clipboardListOutline, 'Desk & Kaam'),
              const SizedBox(width: 8),
              _sectionTab(c, _ErpSection.khata, Mdi.accountGroupOutline, 'Khata (${erp.customers.length})'),
              const SizedBox(width: 8),
              _sectionTab(c, _ErpSection.cashBill, Mdi.cashMultiple, 'Cash & Bills'),
              const SizedBox(width: 8),
              _sectionTab(c, _ErpSection.shop, Mdi.storeOutline, 'Rates & Portals'),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Shared Live Search Bar
        if (_section != _ErpSection.cashBill) ...[
          TextField(
            controller: _searchCtrl,
            onChanged: (_) => setState(() {}),
            style: AppType.body(c.ink),
            decoration: InputDecoration(
              hintText: switch (_section) {
                _ErpSection.desk => 'Search token (T-001), name, phone, ref no...',
                _ErpSection.khata => 'Search customer name, phone, village...',
                _ErpSection.shop => 'Search service rate or govt portal...',
                _ErpSection.cashBill => 'Search...',
              },
              hintStyle: AppType.small(c.faint),
              prefixIcon: Padding(
                padding: const EdgeInsets.all(12),
                child: MdiIcon(Mdi.magnify, size: 20, color: c.sub),
              ),
              suffixIcon: q.isEmpty
                  ? null
                  : IconButton(
                      icon: MdiIcon(Mdi.closeCircle, size: 18, color: c.faint),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {});
                      },
                    ),
              filled: true,
              fillColor: c.surface,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadii.group),
                borderSide: BorderSide(color: c.lineStrong, width: 0.7),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadii.group),
                borderSide: BorderSide(color: c.lineStrong, width: 0.7),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadii.group),
                borderSide: BorderSide(color: c.accent, width: 1.2),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: KeyedSubtree(
            key: ValueKey(_section),
            child: switch (_section) {
              _ErpSection.desk => _buildDeskSection(context, c, erp, q),
              _ErpSection.khata => _buildKhataSection(context, c, erp, q, summary),
              _ErpSection.cashBill => _buildCashBillSection(context, c, erp, summary),
              _ErpSection.shop => _buildShopSection(context, c, erp, q),
            },
          ),
        ),
      ],
    );
  }

  Widget _heroStat(String label, String value) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: AppType.bold(Colors.white).copyWith(fontSize: 15),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              label,
              style: AppType.caption(Colors.white.withValues(alpha: 0.78))
                  .copyWith(fontSize: 10.5),
            ),
          ],
        ),
      );

  Widget _sectionTab(
    AppPalette c,
    _ErpSection sec,
    int icon,
    String label,
  ) {
    final active = _section == sec;
    return TapBounce(
      scaleTo: 0.94,
      borderRadius: BorderRadius.circular(999),
      onTap: () {
        if (_section == sec) return;
        _searchCtrl.clear();
        setState(() => _section = sec);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? c.accent : c.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? c.accent : c.lineStrong,
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MdiIcon(icon, size: 17, color: active ? Colors.white : c.accent),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppType.label(active ? Colors.white : c.ink),
            ),
          ],
        ),
      ),
    );
  }

  // ── 1. Today Desk & Token Queue ────────────────────────────────────────────

  Widget _buildDeskSection(
    BuildContext context,
    AppPalette c,
    ErpStore erp,
    String q,
  ) {
    final orders = erp.workOrders.where((o) {
      if (_statusFilter != null && o.status != _statusFilter) return false;
      if (q.isEmpty) return true;
      return '${o.tokenNumber} ${o.title} ${o.customerName} ${o.customerPhone} ${o.portalRefNo}'
          .toLowerCase()
          .contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _filterChip(c, 'All (${erp.workOrders.length})', _statusFilter == null,
                  () => setState(() => _statusFilter = null)),
              for (final st in [
                WorkOrderStatus.queued,
                WorkOrderStatus.submitted,
                WorkOrderStatus.portalHold,
                WorkOrderStatus.readyForPickup,
                WorkOrderStatus.delivered,
              ]) ...[
                const SizedBox(width: 6),
                _filterChip(
                  c,
                  workOrderStatusLabel(st),
                  _statusFilter == st,
                  () => setState(() => _statusFilter = st),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (orders.isEmpty)
          EmptyState(
            graphic: MdiIcon(Mdi.clipboardListOutline, size: 46, color: c.accent),
            title: 'No kaam / tokens yet',
            subtitle:
                'Tap "+ Naya Kaam" above to issue today\'s first counter token, track portal status, or print a receipt.',
            actions: [
              AppBtn(
                '+ Add First Kaam',
                icon: Mdi.plus,
                kind: BtnKind.accent,
                onTap: () => showNewWorkOrderSheet(context, widget.appState),
              ),
            ],
          )
        else
          GroupCard(
            children: [
              for (final o in orders) _orderTile(context, c, erp, o),
            ],
          ),
      ],
    );
  }

  Widget _orderTile(
    BuildContext context,
    AppPalette c,
    ErpStore erp,
    ErpWorkOrder o,
  ) {
    final (stBg, stFg) = _statusColors(c, o.status);
    return TapBounce(
      onTap: () => showWorkOrderDetailSheet(
        context,
        appState: widget.appState,
        orderId: o.id,
        onOpenViewer: widget.onOpenViewer,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: c.accentSoft,
                borderRadius: BorderRadius.circular(AppRadii.tile),
              ),
              child: Text(
                o.tokenNumber,
                style: AppType.label(c.accentInk).copyWith(fontSize: 12),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    o.title,
                    style: AppType.item(c.ink),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${o.customerName}${o.customerPhone.isEmpty ? '' : ' • ${o.customerPhone}'}${o.portalRefNo.isEmpty ? '' : ' • Ref: ${o.portalRefNo}'}',
                    style: AppType.small(c.sub),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: stBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          workOrderStatusLabel(o.status),
                          style: AppType.caption(stFg).copyWith(fontSize: 10.5),
                        ),
                      ),
                      if (o.duePaise > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: c.accentSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'Due ${formatInr(o.duePaise, compactWhole: true)}',
                            style: AppType.caption(c.accentInk).copyWith(fontSize: 10.5),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: c.sunken,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'Paid ${formatInr(o.paidPaise, compactWhole: true)}',
                            style: AppType.caption(c.sub).copyWith(fontSize: 10.5),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            MdiIcon(Mdi.chevronRight, size: 18, color: c.faint),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(
    AppPalette c,
    String label,
    bool selected,
    VoidCallback onTap,
  ) =>
      TapBounce(
        scaleTo: 0.94,
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? c.accent : c.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? c.accent : c.lineStrong,
              width: 0.8,
            ),
          ),
          child: Text(
            label,
            style: AppType.label(selected ? Colors.white : c.ink).copyWith(fontSize: 11.5),
          ),
        ),
      );

  // ── 2. Customers & Khata / Udhar Ledger ────────────────────────────────────

  Widget _buildKhataSection(
    BuildContext context,
    AppPalette c,
    ErpStore erp,
    String q,
    ErpDailySummary summary,
  ) {
    final custs = erp.customers.where((cust) {
      if (q.isEmpty) return true;
      return '${cust.name} ${cust.phone} ${cust.villageWard} ${cust.maskedIdRef}'
          .toLowerCase()
          .contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(AppRadii.group),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total Market Udhar (बकाया)', style: AppType.caption(c.accentInk)),
                    Text(
                      formatInr(summary.totalOutstandingUdharPaise),
                      style: AppType.title(c.accentInk).copyWith(fontSize: 18),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            TapBounce(
              scaleTo: 0.94,
              borderRadius: BorderRadius.circular(AppRadii.group),
              onTap: () => showAddCustomerSheet(context, widget.appState),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                decoration: BoxDecoration(
                  color: c.accent,
                  borderRadius: BorderRadius.circular(AppRadii.group),
                ),
                child: Row(
                  children: [
                    MdiIcon(Mdi.accountPlusOutline, size: 19, color: Colors.white),
                    const SizedBox(width: 6),
                    Text('Add', style: AppType.label(Colors.white)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (custs.isEmpty)
          EmptyState(
            graphic: MdiIcon(Mdi.accountGroupOutline, size: 46, color: c.accent),
            title: 'No customers yet',
            subtitle:
                'Add regular CSC customers to manage Udhar/Jama Khata and send WhatsApp balance reminders.',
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
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: c.accentSoft,
                    child: Text(
                      cust.name.isEmpty ? '?' : cust.name[0].toUpperCase(),
                      style: AppType.bold(c.accentInk),
                    ),
                  ),
                  title: cust.name,
                  subtitle: [
                    if (cust.phone.isNotEmpty) cust.phone,
                    if (cust.villageWard.isNotEmpty) cust.villageWard,
                    if (cust.maskedIdRef.isNotEmpty) cust.maskedIdRef,
                  ].join(' • '),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: cust.balancePaise > 0
                          ? c.accentSoft
                          : const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      cust.balancePaise > 0
                          ? 'Due ${formatInr(cust.balancePaise, compactWhole: true)}'
                          : cust.balancePaise < 0
                              ? 'Adv ${formatInr(cust.balancePaise.abs(), compactWhole: true)}'
                              : 'Settled',
                      style: AppType.label(
                        cust.balancePaise > 0
                            ? c.accentInk
                            : const Color(0xFF15803D),
                      ).copyWith(fontSize: 11.5),
                    ),
                  ),
                  chevron: true,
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

  // ── 3. Billing, Daily Cashbook & PDF Receipts ──────────────────────────────

  Widget _buildCashBillSection(
    BuildContext context,
    AppPalette c,
    ErpStore erp,
    ErpDailySummary summary,
  ) {
    final invs = erp.invoices.take(25).toList();
    final entries = erp.cashEntries.take(25).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: AppBtn(
                '+ New Bill / PDF',
                icon: Mdi.receiptTextOutline,
                kind: BtnKind.accent,
                onTap: () => showQuickBillSheet(
                  context,
                  widget.appState,
                  onOpenViewer: widget.onOpenViewer,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppBtn(
                '+ Cash / Expense',
                icon: Mdi.walletOutline,
                kind: BtnKind.secondary,
                onTap: () => showAddCashEntrySheet(context, widget.appState),
              ),
            ),
          ],
        ),

        GroupLabel('Today Financial Breakdown', first: false),
        GroupCard(
          children: [
            ListRow(
              title: 'Service Fee Revenue',
              value: formatInr(summary.serviceRevenuePaise),
            ),
            ListRow(
              title: 'Govt Challan (Cost)',
              value: formatInr(summary.govtChallanPaise),
            ),
            ListRow(
              title: 'Collected Today (Bills + Khata Jama)',
              titleColor: const Color(0xFF15803D),
              value: formatInr(summary.collectedPaise),
            ),
            ListRow(
              title: 'Other Income',
              value: formatInr(summary.manualIncomePaise),
            ),
            ListRow(
              title: 'Shop Expenses',
              titleColor: c.accent,
              value: '-${formatInr(summary.expensePaise)}',
            ),
            ListRow(
              title: 'Portal Wallet Top-ups',
              value: '-${formatInr(summary.walletTopupPaise)}',
            ),
            ListRow(
              title: 'Net Drawer Cash',
              titleColor: c.ink,
              value: formatInr(summary.netCashPaise),
            ),
          ],
        ),

        GroupLabel('Receipt Print Format'),
        Wrap(
          spacing: 8,
          children: [
            _filterChip(c, 'A4 Receipt', _receiptFmt == ReceiptFormat.a4,
                () => setState(() => _receiptFmt = ReceiptFormat.a4)),
            _filterChip(c, '80mm Thermal', _receiptFmt == ReceiptFormat.thermal80,
                () => setState(() => _receiptFmt = ReceiptFormat.thermal80)),
            _filterChip(c, '58mm Thermal', _receiptFmt == ReceiptFormat.thermal58,
                () => setState(() => _receiptFmt = ReceiptFormat.thermal58)),
          ],
        ),

        GroupLabel('Recent Bills & PDF Receipts (${invs.length})'),
        if (invs.isEmpty)
          GroupCard(
            children: [
              ListRow(
                title: 'No bills generated yet',
                subtitle: 'Tap "+ New Bill / PDF" to create GST/non-GST receipts with UPI QR.',
              ),
            ],
          )
        else
          GroupCard(
            children: [
              for (final inv in invs)
                ListRow(
                  leading: MdiIcon(Mdi.receiptOutline, color: c.accent),
                  title: '${inv.receiptNo} • ${inv.customerName}',
                  subtitle:
                      '${erpShortDateTime(inv.issuedAt)} • Total ${formatInr(inv.totalPaise, compactWhole: true)}${inv.duePaise > 0 ? ' • Due ${formatInr(inv.duePaise, compactWhole: true)}' : ''}',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Open PDF',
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
                        tooltip: 'Share PDF',
                        icon: MdiIcon(Mdi.shareVariantOutline, size: 19, color: c.sub),
                        onPressed: () => generateAndOpenReceiptPdf(
                          context,
                          appState: widget.appState,
                          invoice: inv,
                          format: _receiptFmt,
                          onOpenViewer: widget.onOpenViewer,
                          shareDirectly: true,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),

        GroupLabel('Cashbook Ledger (${entries.length})'),
        if (entries.isEmpty)
          GroupCard(
            children: [
              ListRow(
                title: 'No expenses or wallet top-ups logged yet',
                subtitle: 'Track paper, toner, rent, or CSC wallet recharges here.',
              ),
            ],
          )
        else
          GroupCard(
            children: [
              for (final ce in entries)
                ListRow(
                  leading: MdiIcon(
                    ce.entryType == CashEntryType.manualIncome
                        ? Mdi.cashPlus
                        : Mdi.cashMultiple,
                    color: ce.entryType == CashEntryType.manualIncome
                        ? const Color(0xFF15803D)
                        : c.accent,
                  ),
                  title: ce.title,
                  subtitle: '${ce.category} • ${erpShortDateTime(ce.entryAt)}',
                  value:
                      '${ce.entryType == CashEntryType.manualIncome ? '+' : '-'}${formatInr(ce.amountPaise, compactWhole: true)}',
                  onLongPress: () => erp.deleteCashEntry(ce.id),
                ),
            ],
          ),
      ],
    );
  }

  // ── 4. Service Rate Card, Reminders & Govt Portals ─────────────────────────

  Widget _buildShopSection(
    BuildContext context,
    AppPalette c,
    ErpStore erp,
    String q,
  ) {
    final rates = erp.services.where((s) {
      if (q.isEmpty) return true;
      return '${s.code} ${s.nameEn} ${s.nameHi}'.toLowerCase().contains(q);
    }).toList();

    final rems = erp.reminders.where((r) {
      if (q.isEmpty) return true;
      return '${r.title} ${r.note}'.toLowerCase().contains(q);
    }).toList();

    final portals = erp.bookmarks.where((b) {
      if (q.isEmpty) return true;
      return '${b.name} ${b.category} ${b.url}'.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupLabel(
          'Service Rate Card (${rates.length})',
          first: true,
          actionLabel: '+ Add Rate',
          onAction: () => showServiceRateSheet(context, widget.appState),
        ),
        GroupCard(
          children: [
            for (final s in rates)
              ListRow(
                title: s.nameEn,
                subtitle: [
                  if (s.nameHi.isNotEmpty) s.nameHi,
                  'Fee ${formatInr(s.defaultFeePaise, compactWhole: true)}${s.govtChallanPaise > 0 ? ' + Govt ${formatInr(s.govtChallanPaise, compactWhole: true)}' : ''}',
                ].join(' • '),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TapBounce(
                      scaleTo: 0.92,
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => showNewWorkOrderSheet(
                        context,
                        widget.appState,
                        presetService: s,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: c.accentSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '+ Kaam',
                          style: AppType.label(c.accentInk).copyWith(fontSize: 11.5),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: MdiIcon(Mdi.pencilOutline, size: 17, color: c.sub),
                      onPressed: () => showServiceRateSheet(
                        context,
                        widget.appState,
                        existing: s,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),

        GroupLabel(
          'Shop & Follow-up Reminders (${rems.length})',
          actionLabel: '+ Reminder',
          onAction: () => showAddReminderSheet(context, widget.appState),
        ),
        if (rems.isEmpty)
          GroupCard(
            children: [
              ListRow(
                leading: MdiIcon(Mdi.bellOutline, color: c.accent),
                title: 'No reminders yet',
                subtitle: 'Track certificate expiry, renewal calls, or pending pickup checks.',
                onTap: () => showAddReminderSheet(context, widget.appState),
              ),
            ],
          )
        else
          GroupCard(
            children: [
              for (final r in rems)
                ListRow(
                  leading: GestureDetector(
                    onTap: () => erp.toggleReminderDone(r.id),
                    child: MdiIcon(
                      r.isDone ? Mdi.check : Mdi.bellOutline,
                      color: r.isDone ? const Color(0xFF15803D) : c.accent,
                    ),
                  ),
                  title: r.title,
                  titleColor: r.isDone ? c.sub : c.ink,
                  subtitle:
                      'Due ${erpShortDate(r.remindAt)}${r.note.isEmpty ? '' : ' • ${r.note}'}',
                  trailing: IconButton(
                    icon: MdiIcon(Mdi.trashCanOutline, size: 17, color: c.faint),
                    onPressed: () => erp.deleteReminder(r.id),
                  ),
                  onTap: () => erp.toggleReminderDone(r.id),
                ),
            ],
          ),

        GroupLabel(
          'CSC & Govt Portals (${portals.length})',
          actionLabel: '+ Portal',
          onAction: () => showAddBookmarkSheet(context, widget.appState),
        ),
        GroupCard(
          children: [
            for (final b in portals)
              ListRow(
                leading: MdiIcon(Mdi.web, color: c.accent),
                title: b.name,
                subtitle: '${b.category} • ${b.url}',
                trailing: IconButton(
                  icon: MdiIcon(
                    b.isPinned ? Mdi.pin : Mdi.pinOutline,
                    size: 18,
                    color: b.isPinned ? c.accent : c.faint,
                  ),
                  onPressed: () => erp.toggleBookmarkPin(b.id),
                ),
                chevron: true,
                onTap: () => PlatformFiles.openUrl(b.url),
              ),
          ],
        ),
      ],
    );
  }
}
