import 'package:flutter/material.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import 'erp_sheets.dart';

class _CartLine {
  final String id;
  final String? serviceId;
  final String label;
  final int qty;
  final int unitPricePaise;
  final int govtChallanPaise;

  const _CartLine({
    required this.id,
    this.serviceId,
    required this.label,
    required this.qty,
    required this.unitPricePaise,
    this.govtChallanPaise = 0,
  });

  _CartLine copyWith({
    String? label,
    int? qty,
    int? unitPricePaise,
    int? govtChallanPaise,
  }) =>
      _CartLine(
        id: id,
        serviceId: serviceId,
        label: label ?? this.label,
        qty: qty ?? this.qty,
        unitPricePaise: unitPricePaise ?? this.unitPricePaise,
        govtChallanPaise: govtChallanPaise ?? this.govtChallanPaise,
      );

  int get lineSubtotalPaise => qty * (unitPricePaise + govtChallanPaise);
  int get lineServicePaise => qty * unitPricePaise;
}

class BillingPosScreen extends StatefulWidget {
  final AppState appState;
  final void Function(String path, String name) onOpenViewer;
  final ErpCustomer? initialCustomer;

  const BillingPosScreen({
    super.key,
    required this.appState,
    required this.onOpenViewer,
    this.initialCustomer,
  });

  @override
  State<BillingPosScreen> createState() => _BillingPosScreenState();
}

class _BillingPosScreenState extends State<BillingPosScreen> {
  final _phoneCtrl = TextEditingController();
  final _nameCtrl = TextEditingController(text: 'Walk-in Customer');
  final _serviceSearchCtrl = TextEditingController();
  final _discountCtrl = TextEditingController(text: '0');
  final _paidCtrl = TextEditingController(text: '0');

  ErpCustomer? _selectedCust;
  String _selectedCat = 'All';
  final List<_CartLine> _cart = [];
  bool _discountPercent = false;
  int _gstBps = 0;
  PaymentMode _payMode = PaymentMode.cash;
  ReceiptFormat _receiptFmt = ReceiptFormat.a4;
  bool _paidManuallyEdited = false;
  bool _showPreview = true;
  bool _busy = false;
  String? _lookupHint;

  @override
  void initState() {
    super.initState();
    final initCust = widget.initialCustomer;
    if (initCust != null) {
      _selectedCust = initCust;
      _nameCtrl.text = initCust.name;
      _phoneCtrl.text = initCust.phone;
      _lookupHint = 'Customer matched: ${initCust.name}';
    }
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _nameCtrl.dispose();
    _serviceSearchCtrl.dispose();
    _discountCtrl.dispose();
    _paidCtrl.dispose();
    super.dispose();
  }

  int get _subtotalPaise {
    var sum = 0;
    for (final line in _cart) {
      sum += line.lineSubtotalPaise;
    }
    return sum;
  }

  int get _discountPaise {
    final sub = _subtotalPaise;
    if (sub <= 0) return 0;
    if (_discountPercent) {
      final rawPct = _discountCtrl.text.trim();
      final pct = double.tryParse(rawPct) ?? 0;
      final bps = (pct.clamp(0, 100).toDouble() * 100).round();
      return ((sub * bps + 5000) ~/ 10000).clamp(0, sub).toInt();
    }
    return parseRupeesToPaise(_discountCtrl.text).clamp(0, sub).toInt();
  }

  int get _taxPaise {
    if (_gstBps <= 0) return 0;
    var serviceSum = 0;
    for (final line in _cart) {
      serviceSum += line.lineServicePaise;
    }
    final taxable = (serviceSum - _discountPaise).clamp(0, serviceSum).toInt();
    return computeTaxPaise(taxable, _gstBps);
  }

  int get _totalPaise => _subtotalPaise - _discountPaise + _taxPaise;

  int get _paidPaise => parseRupeesToPaise(_paidCtrl.text).clamp(0, _totalPaise).toInt();

  int get _duePaise => _totalPaise - _paidPaise;

  void _syncPaidIfAuto() {
    if (_paidManuallyEdited) return;
    _paidCtrl.text = _payMode == PaymentMode.udhar
        ? '0'
        : paiseToDecimalString(_totalPaise).replaceAll('.00', '');
  }

  void _onPhoneChanged(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 10) {
      final matched = widget.appState.erp.customerByPhone(raw);
      if (matched != null) {
        setState(() {
          _selectedCust = matched;
          _nameCtrl.text = matched.name;
          _lookupHint = matched.balancePaise > 0
              ? 'Matched: ${matched.name} • Old Khata ${formatInr(matched.balancePaise, compactWhole: true)}'
              : 'Matched saved customer: ${matched.name}';
        });
        return;
      }
    }
    setState(() {
      if (_selectedCust != null) {
        _selectedCust = null;
      }
      _lookupHint = digits.length >= 10 ? 'New customer mobile number' : null;
    });
  }

  void _addServiceToCart(ErpServiceItem s) {
    setState(() {
      final idx = _cart.indexWhere((e) => e.serviceId == s.id);
      if (idx >= 0) {
        final cur = _cart[idx];
        _cart[idx] = cur.copyWith(qty: cur.qty + 1);
      } else {
        _cart.add(
          _CartLine(
            id: 'cl_${DateTime.now().microsecondsSinceEpoch}',
            serviceId: s.id,
            label: s.nameEn,
            qty: 1,
            unitPricePaise: s.defaultFeePaise,
            govtChallanPaise: s.govtChallanPaise,
          ),
        );
      }
      _paidManuallyEdited = false;
      _syncPaidIfAuto();
    });
  }

  Future<void> _showCustomItemDialog() async {
    final c = PaletteScope.of(context);
    final labelCtrl = TextEditingController();
    final feeCtrl = TextEditingController(text: '50');
    final govtCtrl = TextEditingController(text: '0');
    final qtyCtrl = TextEditingController(text: '1');

    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AnimatedPadding(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: c.lineStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text('Add Custom Bill Item', style: AppType.title(c.ink).copyWith(fontSize: 20)),
              const SizedBox(height: 12),
              _posField(c, controller: labelCtrl, label: 'Service / Item Name *', hint: 'Lamination, Printout, Form Fill...'),
              Row(
                children: [
                  Expanded(
                    child: _posField(
                      c,
                      controller: feeCtrl,
                      label: 'Fee (₹)',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _posField(
                      c,
                      controller: govtCtrl,
                      label: 'Govt Fee (₹)',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 72,
                    child: _posField(
                      c,
                      controller: qtyCtrl,
                      label: 'Qty',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              AppBtn(
                'Add to Bill',
                icon: Mdi.plus,
                kind: BtnKind.accent,
                onTap: () {
                  if (labelCtrl.text.trim().isEmpty) {
                    showErpToast(ctx, 'Enter item name', isError: true);
                    return;
                  }
                  final qty = (int.tryParse(qtyCtrl.text.trim()) ?? 1).clamp(1, 999).toInt();
                  setState(() {
                    _cart.add(
                      _CartLine(
                        id: 'cl_${DateTime.now().microsecondsSinceEpoch}',
                        label: labelCtrl.text.trim(),
                        qty: qty,
                        unitPricePaise: parseRupeesToPaise(feeCtrl.text),
                        govtChallanPaise: parseRupeesToPaise(govtCtrl.text),
                      ),
                    );
                    _paidManuallyEdited = false;
                    _syncPaidIfAuto();
                  });
                  Navigator.pop(ctx, true);
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (added == true && mounted) {
      FocusScope.of(context).unfocus();
    }
  }

  Future<void> _editCartLine(int index) async {
    final c = PaletteScope.of(context);
    final line = _cart[index];
    final labelCtrl = TextEditingController(text: line.label);
    final feeCtrl = TextEditingController(
      text: paiseToDecimalString(line.unitPricePaise).replaceAll('.00', ''),
    );
    final govtCtrl = TextEditingController(
      text: paiseToDecimalString(line.govtChallanPaise).replaceAll('.00', ''),
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AnimatedPadding(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: c.lineStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text('Edit Line Price', style: AppType.title(c.ink).copyWith(fontSize: 20)),
              const SizedBox(height: 12),
              _posField(c, controller: labelCtrl, label: 'Item Name *'),
              Row(
                children: [
                  Expanded(
                    child: _posField(
                      c,
                      controller: feeCtrl,
                      label: 'Unit Fee (₹)',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _posField(
                      c,
                      controller: govtCtrl,
                      label: 'Govt Challan (₹)',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              AppBtn(
                'Update Item',
                icon: Mdi.check,
                kind: BtnKind.accent,
                onTap: () {
                  if (labelCtrl.text.trim().isEmpty) return;
                  setState(() {
                    _cart[index] = line.copyWith(
                      label: labelCtrl.text.trim(),
                      unitPricePaise: parseRupeesToPaise(feeCtrl.text),
                      govtChallanPaise: parseRupeesToPaise(govtCtrl.text),
                    );
                    _paidManuallyEdited = false;
                    _syncPaidIfAuto();
                  });
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<ErpInvoiceItem> _buildInvoiceItems() {
    // Distribute tax rate proportionally onto each service item so subtotal & tax
    // stored inside ErpInvoice match our POS summary cleanly.
    return [
      for (final line in _cart)
        ErpInvoiceItem(
          id: line.id,
          label: line.label,
          qty: line.qty,
          unitPricePaise: line.unitPricePaise,
          govtChallanPaise: line.govtChallanPaise,
          gstBps: _gstBps,
        ),
    ];
  }

  String _resolveCustomerIdIfNeeded() {
    if (_selectedCust != null) return _selectedCust!.id;
    final cleanName = _nameCtrl.text.trim().isEmpty ? 'Customer' : _nameCtrl.text.trim();
    final created = widget.appState.erp.addCustomer(
      name: cleanName,
      phone: _phoneCtrl.text.trim(),
    );
    _selectedCust = created;
    return created.id;
  }

  Future<void> _saveBill({required bool generatePdf, required bool shareWhatsApp}) async {
    if (_cart.isEmpty) {
      showErpToast(context, 'Add at least one service to the bill cart.', isError: true);
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      String? custId = _selectedCust?.id;
      final paid = _paidPaise;
      final due = _totalPaise - paid;

      if (due > 0 && custId == null) {
        if (_nameCtrl.text.trim().isEmpty || _nameCtrl.text.trim() == 'Walk-in Customer') {
          showErpToast(
            context,
            'Enter Customer Name (or select a saved customer) for Udhar / Due bill.',
            isError: true,
          );
          return;
        }
        custId = _resolveCustomerIdIfNeeded();
      } else if (custId == null &&
          _phoneCtrl.text.replaceAll(RegExp(r'\D'), '').length >= 10 &&
          _nameCtrl.text.trim().isNotEmpty &&
          _nameCtrl.text.trim() != 'Walk-in Customer') {
        // Save customer automatically for future 10-digit lookup convenience
        custId = _resolveCustomerIdIfNeeded();
      }

      final inv = widget.appState.erp.createInvoice(
        customerId: custId,
        customerName: _selectedCust?.name ?? _nameCtrl.text.trim(),
        customerPhone: _selectedCust?.phone ?? _phoneCtrl.text.trim(),
        items: _buildInvoiceItems(),
        discountPaise: _discountPaise,
        paidPaise: paid,
        paymentMode: _payMode,
      );

      if (generatePdf) {
        final outFile = await generateAndOpenReceiptPdf(
          context,
          widget.appState,
          invoice: inv,
          format: _receiptFmt,
          onOpenViewer: widget.onOpenViewer,
        );
        if (mounted && outFile != null) {
          Navigator.of(context).pop(true);
        }
      } else if (shareWhatsApp) {
        final msg = StringBuffer()
          ..writeln('*${widget.appState.erp.profile.shopName}*')
          ..writeln('Receipt: ${inv.receiptNo}')
          ..writeln('Customer: ${inv.customerName}')
          ..writeln('---');
        for (final it in inv.items) {
          msg.writeln('• ${it.label} x${it.qty}: ${formatInr(it.lineTotalPaise, compactWhole: true)}');
        }
        msg.writeln('---');
        if (inv.discountPaise > 0) {
          msg.writeln('Discount: -${formatInr(inv.discountPaise, compactWhole: true)}');
        }
        if (inv.taxPaise > 0) {
          msg.writeln('GST: ${formatInr(inv.taxPaise, compactWhole: true)}');
        }
        msg.writeln('Total: *${formatInr(inv.totalPaise, compactWhole: true)}*');
        msg.writeln('Paid (${paymentModeLabel(inv.paymentMode)}): ${formatInr(inv.paidPaise, compactWhole: true)}');
        if (inv.duePaise > 0) {
          msg.writeln('Balance Due: *${formatInr(inv.duePaise, compactWhole: true)}*');
        }
        await shareWhatsAppOrText(
          phone: inv.customerPhone,
          message: msg.toString(),
        );
        if (mounted) {
          showErpToast(context, 'Bill ${inv.receiptNo} saved');
          Navigator.of(context).pop(true);
        }
      } else {
        if (mounted) {
          showErpToast(context, 'Bill ${inv.receiptNo} saved');
          Navigator.of(context).pop(true);
        }
      }
    } catch (e) {
      if (mounted) showErpToast(context, '$e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _posField(
    AppPalette c, {
    required TextEditingController controller,
    required String label,
    String? hint,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        onChanged: onChanged,
        style: AppType.body(c.ink),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          labelStyle: AppType.small(c.sub),
          hintStyle: AppType.small(c.sub.withValues(alpha: 0.65)),
          filled: true,
          fillColor: c.sunken,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
            borderSide: BorderSide(color: c.lineStrong),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
            borderSide: BorderSide(color: c.line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
            borderSide: BorderSide(color: c.accent, width: 1.4),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final erp = widget.appState.erp;
    final services = erp.services;
    final query = _serviceSearchCtrl.text.trim().toLowerCase();
    final filteredServices = services.where((s) {
      if (_selectedCat != 'All' && s.category != _selectedCat) return false;
      if (query.isEmpty) return true;
      return s.nameEn.toLowerCase().contains(query) ||
          s.code.toLowerCase().contains(query) ||
          s.category.toLowerCase().contains(query);
    }).toList();
    final savedCusts = erp.customers.where((e) => !e.isArchived).toList();
    final (cgst, sgst) = splitCgstSgst(_taxPaise);
    final profile = erp.profile;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: BackHeader(
                      'New Bill POS',
                      onBack: () => Navigator.of(context).pop(),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: c.accentSoft,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      border: Border.all(color: c.accent.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      '${_cart.fold<int>(0, (sum, e) => sum + e.qty)} items • ${formatInr(_totalPaise, compactWhole: true)}',
                      style: AppType.label(c.accentInk),
                    ),
                  ),
                ],
              ),
            ),

            // Body
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                children: [
                  // 1. Customer & 10-digit Lookup
                  const GroupLabel('Customer & Mobile Auto-Lookup', first: true),
                  GroupCard(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _posField(
                                    c,
                                    controller: _phoneCtrl,
                                    label: 'Mobile No. (Auto-Lookup)',
                                    hint: '10-digit mobile...',
                                    keyboardType: TextInputType.phone,
                                    onChanged: _onPhoneChanged,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _posField(
                                    c,
                                    controller: _nameCtrl,
                                    label: 'Customer Name',
                                    hint: 'Walk-in',
                                    onChanged: (_) {
                                      if (_selectedCust != null) {
                                        setState(() {
                                          _selectedCust = null;
                                          _lookupHint = null;
                                        });
                                      }
                                    },
                                  ),
                                ),
                              ],
                            ),
                            if (_lookupHint != null) ...[
                              Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                decoration: BoxDecoration(
                                  color: c.accentSoft,
                                  borderRadius: BorderRadius.circular(AppRadii.control),
                                ),
                                child: Text(_lookupHint!, style: AppType.small(c.accentInk)),
                              ),
                            ],
                            if (savedCusts.isNotEmpty) ...[
                              SizedBox(
                                height: 34,
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  children: [
                                    FilterChipPill(
                                      'Walk-in',
                                      _selectedCust == null,
                                      onTap: () => setState(() {
                                        _selectedCust = null;
                                        _nameCtrl.text = 'Walk-in Customer';
                                        _phoneCtrl.clear();
                                        _lookupHint = null;
                                      }),
                                    ),
                                    for (final cust in savedCusts.take(12)) ...[
                                      const SizedBox(width: 8),
                                      FilterChipPill(
                                        cust.name,
                                        _selectedCust?.id == cust.id,
                                        onTap: () => setState(() {
                                          _selectedCust = cust;
                                          _nameCtrl.text = cust.name;
                                          _phoneCtrl.text = cust.phone;
                                          _lookupHint = cust.balancePaise > 0
                                              ? 'Old Khata Due: ${formatInr(cust.balancePaise, compactWhole: true)}'
                                              : null;
                                        }),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),

                  // 2. Service Picker
                  GroupLabel(
                    'Tap Services to Add',
                    actionLabel: '+ Custom Item',
                    onAction: _showCustomItemDialog,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextField(
                      controller: _serviceSearchCtrl,
                      onChanged: (_) => setState(() {}),
                      style: AppType.body(c.ink),
                      decoration: InputDecoration(
                        hintText: 'Search services (PAN, Caste, AEPS, Photo...)',
                        hintStyle: AppType.small(c.sub),
                        prefixIcon: Padding(
                          padding: const EdgeInsets.all(12),
                          child: MdiIcon(Mdi.magnify, size: 18, color: c.sub),
                        ),
                        suffixIcon: _serviceSearchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: MdiIcon(Mdi.close, size: 18, color: c.sub),
                                onPressed: () => setState(() => _serviceSearchCtrl.clear()),
                              )
                            : null,
                        filled: true,
                        fillColor: c.surface,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadii.control),
                          borderSide: BorderSide(color: c.line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadii.control),
                          borderSide: BorderSide(color: c.line),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadii.control),
                          borderSide: BorderSide(color: c.accent),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final cat in ['All', ...kErpServiceCategories]) ...[
                          FilterChipPill(
                            cat,
                            _selectedCat == cat,
                            onTap: () => setState(() => _selectedCat = cat),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  GroupCard(
                    children: [
                      if (filteredServices.isEmpty)
                        ListRow(
                          title: 'No matching services',
                          subtitle: 'Tap "+ Custom Item" above to add any custom service.',
                          leading: MdiIcon(Mdi.receiptTextOutline, size: 22, color: c.sub),
                        )
                      else
                        for (final s in filteredServices)
                          ListRow(
                            title: s.nameEn,
                            subtitle: s.govtChallanPaise > 0
                                ? '${s.category} • Fee ${formatInr(s.defaultFeePaise, compactWhole: true)} + Govt ${formatInr(s.govtChallanPaise, compactWhole: true)}'
                                : '${s.category} • Rate Card',
                            value: formatInr(s.totalChargePaise, compactWhole: true),
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: c.accentSoft,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              alignment: Alignment.center,
                              child: MdiIcon(Mdi.plus, size: 20, color: c.accent),
                            ),
                            onTap: () => _addServiceToCart(s),
                          ),
                    ],
                  ),

                  // 3. Bill Cart
                  GroupLabel(
                    'Bill Cart (${_cart.length} lines)',
                    actionLabel: _cart.isNotEmpty ? 'Clear Cart' : null,
                    onAction: _cart.isEmpty
                        ? null
                        : () => setState(() {
                              _cart.clear();
                              _paidManuallyEdited = false;
                              _syncPaidIfAuto();
                            }),
                  ),
                  if (_cart.isEmpty)
                    GroupCard(
                      children: [
                        ListRow(
                          title: 'Cart is empty',
                          subtitle: 'Tap any service above or "+ Custom Item" to build the bill.',
                          leading: MdiIcon(Mdi.receiptOutline, size: 22, color: c.sub),
                        ),
                      ],
                    )
                  else
                    GroupCard(
                      children: [
                        for (var i = 0; i < _cart.length; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: () => _editCartLine(i),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                _cart[i].label,
                                                style: AppType.body(c.ink).copyWith(fontWeight: FontWeight.w600),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            MdiIcon(Mdi.pencilOutline, size: 14, color: c.sub),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _cart[i].govtChallanPaise > 0
                                              ? 'Fee ${formatInr(_cart[i].unitPricePaise, compactWhole: true)} + Govt ${formatInr(_cart[i].govtChallanPaise, compactWhole: true)}'
                                              : 'Unit ${formatInr(_cart[i].unitPricePaise, compactWhole: true)}',
                                          style: AppType.small(c.sub),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                // Stepper - Qty +
                                Container(
                                  decoration: BoxDecoration(
                                    color: c.sunken,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: c.line),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      InkWell(
                                        onTap: () => setState(() {
                                          final cur = _cart[i];
                                          if (cur.qty <= 1) {
                                            _cart.removeAt(i);
                                          } else {
                                            _cart[i] = cur.copyWith(qty: cur.qty - 1);
                                          }
                                          _paidManuallyEdited = false;
                                          _syncPaidIfAuto();
                                        }),
                                        borderRadius: BorderRadius.circular(8),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          child: Text(
                                            '−',
                                            style: AppType.label(c.ink).copyWith(fontSize: 16),
                                          ),
                                        ),
                                      ),
                                      Text('${_cart[i].qty}', style: AppType.label(c.ink)),
                                      InkWell(
                                        onTap: () => setState(() {
                                          final cur = _cart[i];
                                          _cart[i] = cur.copyWith(qty: cur.qty + 1);
                                          _paidManuallyEdited = false;
                                          _syncPaidIfAuto();
                                        }),
                                        borderRadius: BorderRadius.circular(8),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          child: MdiIcon(Mdi.plus, size: 15, color: c.accent),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                SizedBox(
                                  width: 68,
                                  child: Text(
                                    formatInr(_cart[i].lineSubtotalPaise, compactWhole: true),
                                    textAlign: TextAlign.right,
                                    style: AppType.label(c.ink),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),

                  // 4. Discount, GST & Payment
                  const GroupLabel('Discount, GST & Payment'),
                  GroupCard(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Discount Type + Input
                            Row(
                              children: [
                                FilterChipPill(
                                  '₹ Flat',
                                  !_discountPercent,
                                  onTap: () => setState(() {
                                    _discountPercent = false;
                                    _discountCtrl.text = '0';
                                    _syncPaidIfAuto();
                                  }),
                                ),
                                const SizedBox(width: 6),
                                FilterChipPill(
                                  '% Pct',
                                  _discountPercent,
                                  onTap: () => setState(() {
                                    _discountPercent = true;
                                    _discountCtrl.text = '0';
                                    _syncPaidIfAuto();
                                  }),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _posField(
                                    c,
                                    controller: _discountCtrl,
                                    label: _discountPercent ? 'Discount (%)' : 'Discount (₹)',
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    onChanged: (_) => setState(_syncPaidIfAuto),
                                  ),
                                ),
                              ],
                            ),

                            Text('GST on Service Fee', style: AppType.caption(c.sub)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final bps in const [0, 500, 1200, 1800, 2800])
                                  FilterChipPill(
                                    '${bps ~/ 100}%',
                                    _gstBps == bps,
                                    onTap: () => setState(() {
                                      _gstBps = bps;
                                      _syncPaidIfAuto();
                                    }),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            Text('Payment Mode', style: AppType.caption(c.sub)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final m in PaymentMode.values)
                                  FilterChipPill(
                                    paymentModeLabel(m),
                                    _payMode == m,
                                    onTap: () => setState(() {
                                      _payMode = m;
                                      _paidManuallyEdited = false;
                                      _syncPaidIfAuto();
                                    }),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _posField(
                                    c,
                                    controller: _paidCtrl,
                                    label: 'Paid Now (₹)',
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    onChanged: (_) => setState(() => _paidManuallyEdited = true),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: FilterChipPill(
                                    'Full',
                                    _duePaise == 0 && _totalPaise > 0,
                                    onTap: () => setState(() {
                                      if (_payMode == PaymentMode.udhar) {
                                        _payMode = PaymentMode.cash;
                                      }
                                      _paidManuallyEdited = false;
                                      _syncPaidIfAuto();
                                    }),
                                  ),
                                ),
                              ],
                            ),

                            if (_duePaise > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: c.accentSoft,
                                  borderRadius: BorderRadius.circular(AppRadii.control),
                                ),
                                child: Text(
                                  'Udhar / Due ${formatInr(_duePaise, compactWhole: true)} will be added to Customer Khata.',
                                  style: AppType.small(c.accentInk),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // 5. Live Bill Preview & Receipt Size
                  GroupLabel(
                    'Live Invoice Preview',
                    actionLabel: _showPreview ? 'Hide' : 'Show',
                    onAction: () => setState(() => _showPreview = !_showPreview),
                  ),
                  if (_showPreview)
                    GlowSurface(
                      colors: [c.surface, c.surface],
                      radius: AppRadii.card,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          border: Border.all(color: c.accent.withValues(alpha: 0.4)),
                          borderRadius: BorderRadius.circular(AppRadii.card),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(profile.shopName, style: AppType.title(c.accent).copyWith(fontSize: 16)),
                                      if (profile.cscId.trim().isNotEmpty || profile.phone.trim().isNotEmpty)
                                        Text(
                                          [
                                            if (profile.cscId.trim().isNotEmpty) 'CSC: ${profile.cscId}',
                                            if (profile.phone.trim().isNotEmpty) 'Ph: ${profile.phone}',
                                          ].join(' • '),
                                          style: AppType.caption(c.sub),
                                        ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: c.accentSoft,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(paymentModeLabel(_payMode), style: AppType.caption(c.accentInk)),
                                ),
                              ],
                            ),
                            Divider(color: c.line, height: 18),
                            for (final item in _cart)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text('${item.label} × ${item.qty}', style: AppType.small(c.ink)),
                                    ),
                                    Text(
                                      formatInr(item.lineSubtotalPaise, compactWhole: true),
                                      style: AppType.small(c.ink).copyWith(fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ),
                            Divider(color: c.line, height: 18),
                            _previewKv(c, 'Subtotal', formatInr(_subtotalPaise, compactWhole: true)),
                            if (_discountPaise > 0)
                              _previewKv(c, 'Discount', '-${formatInr(_discountPaise, compactWhole: true)}'),
                            if (_taxPaise > 0) ...[
                              _previewKv(c, 'CGST (${_gstBps ~/ 200.0}%)', formatInr(cgst, compactWhole: true)),
                              _previewKv(c, 'SGST (${_gstBps ~/ 200.0}%)', formatInr(sgst, compactWhole: true)),
                            ],
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('TOTAL PAYABLE', style: AppType.label(c.ink)),
                                Text(
                                  formatInr(_totalPaise, compactWhole: true),
                                  style: AppType.title(c.accent).copyWith(fontSize: 20),
                                ),
                              ],
                            ),
                            _previewKv(c, 'Paid', formatInr(_paidPaise, compactWhole: true)),
                            if (_duePaise > 0)
                              _previewKv(c, 'Balance Due', formatInr(_duePaise, compactWhole: true), accent: true),
                            if (profile.upiId.trim().isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  MdiIcon(Mdi.qrcode, size: 16, color: c.accent),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'UPI Pay QR (${profile.upiId}) will embed in PDF',
                                      style: AppType.caption(c.sub),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChipPill(
                        'A4 PDF',
                        _receiptFmt == ReceiptFormat.a4,
                        onTap: () => setState(() => _receiptFmt = ReceiptFormat.a4),
                      ),
                      FilterChipPill(
                        '80mm Thermal',
                        _receiptFmt == ReceiptFormat.thermal80,
                        onTap: () => setState(() => _receiptFmt = ReceiptFormat.thermal80),
                      ),
                      FilterChipPill(
                        '58mm Thermal',
                        _receiptFmt == ReceiptFormat.thermal58,
                        onTap: () => setState(() => _receiptFmt = ReceiptFormat.thermal58),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Sticky POS Bottom Actions
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: c.surface,
                border: Border(top: BorderSide(color: c.line)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppBtn(
                    'Generate Bill & Open PDF (${formatInr(_totalPaise, compactWhole: true)})',
                    icon: Mdi.filePdfBox,
                    kind: BtnKind.accent,
                    busy: _busy,
                    enabled: _cart.isNotEmpty && !_busy,
                    onTap: () => _saveBill(generatePdf: true, shareWhatsApp: false),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: AppBtn(
                          'WhatsApp Bill',
                          icon: Mdi.whatsapp,
                          kind: BtnKind.secondary,
                          height: 44,
                          enabled: _cart.isNotEmpty && !_busy,
                          onTap: () => _saveBill(generatePdf: false, shareWhatsApp: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppBtn(
                          'Save Only',
                          icon: Mdi.contentSaveOutline,
                          kind: BtnKind.secondary,
                          height: 44,
                          enabled: _cart.isNotEmpty && !_busy,
                          onTap: () => _saveBill(generatePdf: false, shareWhatsApp: false),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _previewKv(AppPalette c, String k, String v, {bool accent = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: AppType.small(accent ? c.accent : c.sub)),
            Text(v, style: AppType.small(accent ? c.accent : c.ink).copyWith(fontWeight: FontWeight.w600)),
          ],
        ),
      );
}
