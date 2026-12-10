import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import 'erp_sheets.dart';

enum _PosPhoneTab { create, preview }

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

  ErpInvoiceItem toInvoiceItem() => ErpInvoiceItem(
        id: id,
        label: label,
        qty: qty,
        unitPricePaise: unitPricePaise,
        govtChallanPaise: govtChallanPaise,
      );

  int get lineSubtotalPaise => qty * (unitPricePaise + govtChallanPaise);
}

class BillingPosScreen extends StatefulWidget {
  final AppState appState;
  final void Function(String path, String name) onOpenViewer;
  final ErpCustomer? initialCustomer;
  final ErpInvoice? editingInvoice;

  const BillingPosScreen({
    super.key,
    required this.appState,
    required this.onOpenViewer,
    this.initialCustomer,
    this.editingInvoice,
  });

  @override
  State<BillingPosScreen> createState() => _BillingPosScreenState();
}

class _BillingPosScreenState extends State<BillingPosScreen> {
  final _phoneCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _serviceSearchCtrl = TextEditingController();
  final _adderPriceCtrl = TextEditingController();
  final _adderQtyCtrl = TextEditingController(text: '1');
  final _discountPctCtrl = TextEditingController(text: '0');
  final _paidCtrl = TextEditingController(text: '0');

  _PosPhoneTab _phoneTab = _PosPhoneTab.create;
  ErpCustomer? _selectedCust;
  ErpServiceItem? _pickedService;
  String _selectedCat = 'All';
  final List<_CartLine> _cart = [];
  int _gstBps = 0;
  PaymentMode _payMode = PaymentMode.cash;
  bool _paidManuallyEdited = false;
  bool _busy = false;
  String? _matchedStatus;

  @override
  void initState() {
    super.initState();
    final edit = widget.editingInvoice;
    if (edit != null) {
      if (edit.customerId != null) {
        _selectedCust = widget.appState.erp.customerById(edit.customerId);
      }
      _nameCtrl.text = edit.customerName;
      _phoneCtrl.text = edit.customerPhone;
      for (final it in edit.items) {
        _cart.add(
          _CartLine(
            id: it.id,
            label: it.label,
            qty: it.qty,
            unitPricePaise: it.unitPricePaise,
            govtChallanPaise: it.govtChallanPaise,
          ),
        );
      }
      if (edit.discountBps > 0) {
        _discountPctCtrl.text = (edit.discountBps / 100.0).toString().replaceAll(RegExp(r'\.0$'), '');
      }
      _gstBps = edit.gstBps;
      _payMode = edit.paymentMode == PaymentMode.udhar ? PaymentMode.cash : edit.paymentMode;
      _paidCtrl.text = paiseToDecimalString(edit.paidPaise).replaceAll('.00', '');
      _paidManuallyEdited = edit.duePaise > 0;
    } else if (widget.initialCustomer != null) {
      final cust = widget.initialCustomer!;
      _selectedCust = cust;
      _nameCtrl.text = cust.name;
      _phoneCtrl.text = cust.phone;
      _matchedStatus = 'Loaded saved customer: ${cust.name}';
    }
    if (widget.appState.erp.services.isNotEmpty) {
      final first = widget.appState.erp.services.first;
      _pickedService = first;
      _adderPriceCtrl.text =
          paiseToDecimalString(first.totalChargePaise).replaceAll('.00', '');
    }
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _nameCtrl.dispose();
    _serviceSearchCtrl.dispose();
    _adderPriceCtrl.dispose();
    _adderQtyCtrl.dispose();
    _discountPctCtrl.dispose();
    _paidCtrl.dispose();
    super.dispose();
  }

  int get _discountBps {
    final pct = double.tryParse(_discountPctCtrl.text.trim()) ?? 0;
    return (pct.clamp(0, 100).toDouble() * 100).round();
  }

  ErpBillBreakdown get _breakdown => computeCscBillBreakdown(
        items: [for (final l in _cart) l.toInvoiceItem()],
        discountBps: _discountBps,
        gstBps: _gstBps,
      );

  int get _paidPaise {
    final tot = _breakdown.totalPaise;
    if (!_paidManuallyEdited) {
      return _payMode == PaymentMode.udhar ? 0 : tot;
    }
    return parseRupeesToPaise(_paidCtrl.text).clamp(0, tot).toInt();
  }

  int get _duePaise => (_breakdown.totalPaise - _paidPaise).clamp(0, _breakdown.totalPaise).toInt();

  void _syncPaidIfAuto() {
    if (_paidManuallyEdited) return;
    _paidCtrl.text = _payMode == PaymentMode.udhar
        ? '0'
        : paiseToDecimalString(_breakdown.totalPaise).replaceAll('.00', '');
  }

  void _onPhoneChanged(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 10) {
      final matched = widget.appState.erp.customerByPhone(raw);
      if (matched != null) {
        setState(() {
          _selectedCust = matched;
          _nameCtrl.text = matched.name;
          _matchedStatus = matched.balancePaise > 0
              ? 'Customer loaded: ${matched.name} • Old Due ${formatInr(matched.balancePaise, compactWhole: true)}'
              : 'Customer loaded: ${matched.name}';
        });
        return;
      }
    }
    setState(() {
      if (_selectedCust != null) {
        _selectedCust = null;
      }
      _matchedStatus = null;
    });
  }

  void _selectService(ErpServiceItem s) {
    setState(() {
      _pickedService = s;
      _adderPriceCtrl.text = paiseToDecimalString(s.totalChargePaise).replaceAll('.00', '');
    });
  }

  void _addSelectedServiceToCart({ErpServiceItem? directService}) {
    final s = directService ?? _pickedService;
    if (s == null) return;
    final int qty = directService != null
        ? 1
        : (int.tryParse(_adderQtyCtrl.text.trim()) ?? 1).clamp(1, 999).toInt();
    // Respect explicit ₹0 custom price when entered via service adder
    final rawPriceText = _adderPriceCtrl.text.trim();
    final int unitPaise = directService != null
        ? s.defaultFeePaise
        : (rawPriceText.isEmpty ? s.totalChargePaise : parseRupeesToPaise(rawPriceText));
    final int govtPaise = directService != null ? s.govtChallanPaise : 0;

    setState(() {
      final existingIdx = _cart.indexWhere(
        (e) => e.serviceId == s.id && e.unitPricePaise == unitPaise && e.govtChallanPaise == govtPaise,
      );
      if (existingIdx >= 0) {
        final cur = _cart[existingIdx];
        _cart[existingIdx] = cur.copyWith(qty: cur.qty + qty);
      } else {
        _cart.add(
          _CartLine(
            id: 'cl_${DateTime.now().microsecondsSinceEpoch}',
            serviceId: s.id,
            label: s.nameEn,
            qty: qty,
            unitPricePaise: unitPaise,
            govtChallanPaise: govtPaise,
          ),
        );
      }
      _syncPaidIfAuto();
    });
  }

  Future<void> _showCustomItemDialog() async {
    final c = PaletteScope.of(context);
    final labelCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '50');
    final qtyCtrl = TextEditingController(text: '1');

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
              Text('Add Custom Service / Item', style: AppType.title(c.ink).copyWith(fontSize: 20)),
              const SizedBox(height: 12),
              _posField(c, controller: labelCtrl, label: 'Service / Item Name *', hint: 'Lamination, Printout, Form Fill...'),
              Row(
                children: [
                  Expanded(
                    child: _posField(
                      c,
                      controller: priceCtrl,
                      label: 'Price (₹)',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 84,
                    child: _posField(
                      c,
                      controller: qtyCtrl,
                      label: 'Qty',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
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
                        unitPricePaise: parseRupeesToPaise(priceCtrl.text),
                      ),
                    );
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

  void _resetDraft() {
    setState(() {
      _selectedCust = null;
      _matchedStatus = null;
      _phoneCtrl.clear();
      _nameCtrl.clear();
      _cart.clear();
      _discountPctCtrl.text = '0';
      _gstBps = 0;
      _payMode = PaymentMode.cash;
      _paidManuallyEdited = false;
      _paidCtrl.text = '0';
      _phoneTab = _PosPhoneTab.create;
    });
  }

  ErpInvoice _buildDraftInvoiceForPreview() {
    final b = _breakdown;
    final erp = widget.appState.erp;
    return ErpInvoice(
      id: widget.editingInvoice?.id ?? 'preview',
      receiptNo: widget.editingInvoice?.receiptNo ?? erp.peekNextBillNumber(),
      customerId: _selectedCust?.id,
      customerName: _nameCtrl.text.trim().isEmpty ? 'Walk-in Customer' : _nameCtrl.text.trim(),
      customerPhone: _phoneCtrl.text.trim(),
      items: [for (final l in _cart) l.toInvoiceItem()],
      subtotalPaise: b.subtotalPaise,
      discountBps: _discountBps,
      discountPaise: b.discountPaise,
      gstBps: _gstBps,
      taxPaise: b.gstPaise,
      totalPaise: b.totalPaise,
      paidPaise: _paidPaise,
      duePaise: _duePaise,
      paymentMode: _payMode,
      issuedAt: widget.editingInvoice?.issuedAt ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<void> _generateBill() async {
    final cleanName = _nameCtrl.text.trim();
    if (cleanName.isEmpty) {
      showErpToast(context, 'Customer name is required.', isError: true);
      return;
    }
    if (_cart.isEmpty) {
      showErpToast(context, 'Add at least one service to generate a bill.', isError: true);
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final erp = widget.appState.erp;
      var custId = _selectedCust?.id;
      final cleanDigits = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
      if (custId == null && (cleanDigits.length >= 10 || _duePaise > 0)) {
        final created = erp.addCustomer(
          name: cleanName,
          phone: cleanDigits.length >= 10 ? cleanDigits : _phoneCtrl.text.trim(),
        );
        custId = created.id;
      }

      final items = [for (final l in _cart) l.toInvoiceItem()];
      final ErpInvoice savedInv;
      if (widget.editingInvoice != null) {
        savedInv = erp.updateInvoice(
          invoiceId: widget.editingInvoice!.id,
          customerId: custId,
          customerName: cleanName,
          customerPhone: _phoneCtrl.text.trim(),
          items: items,
          discountBps: _discountBps,
          gstBps: _gstBps,
          paidPaise: _paidPaise,
          paymentMode: _payMode,
        );
      } else {
        savedInv = erp.createInvoice(
          customerId: custId,
          customerName: cleanName,
          customerPhone: _phoneCtrl.text.trim(),
          items: items,
          discountBps: _discountBps,
          gstBps: _gstBps,
          paidPaise: _paidPaise,
          paymentMode: _payMode,
          useCscBillNumber: true,
        );
      }

      // Non-blocking Google Sheets auto-sync
      if (erp.sheetConfig.autoSync && erp.sheetConfig.webAppUrl.trim().isNotEmpty) {
        unawaited(ErpSheetsSyncService.pushSingleBill(erp.sheetConfig.webAppUrl, savedInv));
      }

      if (!mounted) return;
      await showBillInvoiceModal(
        context,
        appState: widget.appState,
        invoice: savedInv,
        onOpenViewer: widget.onOpenViewer,
        onNewBill: _resetDraft,
      );
      if (widget.editingInvoice != null && mounted) {
        Navigator.of(context).pop(true);
      } else if (mounted) {
        _resetDraft();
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
    bool readOnly = false,
    ValueChanged<String>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        readOnly: readOnly,
        onChanged: onChanged,
        style: AppType.body(c.ink),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          labelStyle: AppType.small(c.sub),
          hintStyle: AppType.small(c.faint),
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

  Widget _buildCreateBillPane(AppPalette c, ErpStore erp) {
    final q = _serviceSearchCtrl.text.trim().toLowerCase();
    final services = erp.services.where((s) {
      if (_selectedCat != 'All' && s.category != _selectedCat) return false;
      if (q.isEmpty) return true;
      return s.nameEn.toLowerCase().contains(q) || s.category.toLowerCase().contains(q);
    }).toList();
    final savedCusts = erp.customers.where((e) => !e.isArchived).toList();
    final b = _breakdown;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        // 1. Customer & 10-digit Lookup
        const GroupLabel('Customer Lookup & Details', first: true),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _posField(
                    c,
                    controller: _phoneCtrl,
                    label: '10-Digit Mobile No. (Auto-Load)',
                    hint: 'Type 10-digit mobile...',
                    keyboardType: TextInputType.phone,
                    onChanged: _onPhoneChanged,
                  ),
                  if (_matchedStatus != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(AppRadii.control),
                      ),
                      child: Row(
                        children: [
                          const MdiIcon(Mdi.check, size: 17, color: Color(0xFF15803D)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _matchedStatus!,
                              style: AppType.small(const Color(0xFF15803D)).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          InkWell(
                            onTap: () => setState(() {
                              _selectedCust = null;
                              _matchedStatus = null;
                              _nameCtrl.clear();
                            }),
                            child: const MdiIcon(Mdi.close, size: 16, color: Color(0xFF15803D)),
                          ),
                        ],
                      ),
                    )
                  else
                    _posField(
                      c,
                      controller: _nameCtrl,
                      label: 'Customer Name *',
                      hint: 'e.g. Ramesh Kumar / Walk-in',
                    ),
                  if (savedCusts.isNotEmpty) ...[
                    SizedBox(
                      height: 34,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final cust in savedCusts.take(10)) ...[
                            FilterChipPill(
                              cust.name,
                              _selectedCust?.id == cust.id,
                              onTap: () => setState(() {
                                _selectedCust = cust;
                                _nameCtrl.text = cust.name;
                                _phoneCtrl.text = cust.phone;
                                _matchedStatus = 'Loaded saved customer: ${cust.name}';
                              }),
                            ),
                            const SizedBox(width: 8),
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

        // 2. Service Picker with Editable Price & Qty + Custom Item
        GroupLabel(
          'Add Service to Bill',
          actionLabel: '+ Custom Item',
          onAction: _showCustomItemDialog,
        ),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: (_pickedService != null &&
                            erp.services.any((s) => s.id == _pickedService!.id))
                        ? _pickedService!.id
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Select Service',
                      labelStyle: AppType.small(c.sub),
                      filled: true,
                      fillColor: c.sunken,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadii.control),
                        borderSide: BorderSide(color: c.line),
                      ),
                    ),
                    dropdownColor: c.surface,
                    items: [
                      for (final s in erp.services)
                        DropdownMenuItem(
                          value: s.id,
                          child: Text(
                            '${s.nameEn} (${formatInr(s.totalChargePaise, compactWhole: true)})',
                            style: AppType.body(c.ink),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (id) {
                      if (id == null) return;
                      final match = erp.services.firstWhere((e) => e.id == id);
                      _selectService(match);
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _posField(
                          c,
                          controller: _adderPriceCtrl,
                          label: 'Custom Price (₹)',
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 78,
                        child: _posField(
                          c,
                          controller: _adderQtyCtrl,
                          label: 'Qty',
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: AppBtn(
                          'Add',
                          icon: Mdi.plus,
                          kind: BtnKind.accent,
                          height: 46,
                          onTap: () => _addSelectedServiceToCart(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 34,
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
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in services.take(8))
                        FilterChipPill(
                          '+ ${s.nameEn} (${formatInr(s.totalChargePaise, compactWhole: true)})',
                          false,
                          onTap: () => _addSelectedServiceToCart(directService: s),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),

        // 3. Cart Lines
        GroupLabel(
          'Bill Items (${_cart.length})',
          actionLabel: _cart.isNotEmpty ? 'Clear' : null,
          onAction: _cart.isEmpty
              ? null
              : () => setState(() {
                    _cart.clear();
                    _syncPaidIfAuto();
                  }),
        ),
        if (_cart.isEmpty)
          GroupCard(
            children: [
              ListRow(
                title: 'No items in bill yet',
                subtitle: 'Select a service above or tap a quick service chip to add.',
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
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _cart[i].label,
                              style: AppType.body(c.ink).copyWith(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              'Rate: ${formatInr(_cart[i].unitPricePaise + _cart[i].govtChallanPaise, compactWhole: true)}',
                              style: AppType.small(c.sub),
                            ),
                          ],
                        ),
                      ),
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
                                if (_cart[i].qty <= 1) {
                                  _cart.removeAt(i);
                                } else {
                                  _cart[i] = _cart[i].copyWith(qty: _cart[i].qty - 1);
                                }
                                _syncPaidIfAuto();
                              }),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                child: Text('−', style: AppType.label(c.ink).copyWith(fontSize: 16)),
                              ),
                            ),
                            Text('${_cart[i].qty}', style: AppType.label(c.ink)),
                            InkWell(
                              onTap: () => setState(() {
                                _cart[i] = _cart[i].copyWith(qty: _cart[i].qty + 1);
                                _syncPaidIfAuto();
                              }),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                child: MdiIcon(Mdi.plus, size: 15, color: c.accent),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 64,
                        child: Text(
                          formatInr(_cart[i].lineSubtotalPaise, compactWhole: true),
                          textAlign: TextAlign.right,
                          style: AppType.label(c.ink),
                        ),
                      ),
                      IconButton(
                        icon: MdiIcon(Mdi.close, size: 17, color: c.sub),
                        onPressed: () => setState(() {
                          _cart.removeAt(i);
                          _syncPaidIfAuto();
                        }),
                      ),
                    ],
                  ),
                ),
            ],
          ),

        // 4. Discount %, GST %, Payment Mode & Totals
        const GroupLabel('Discount, GST & Payment'),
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
                        child: _posField(
                          c,
                          controller: _discountPctCtrl,
                          label: 'Discount (%) 0–100',
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setState(_syncPaidIfAuto),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _gstBps,
                          decoration: InputDecoration(
                            labelText: 'GST %',
                            labelStyle: AppType.small(c.sub),
                            filled: true,
                            fillColor: c.sunken,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(AppRadii.control),
                              borderSide: BorderSide(color: c.line),
                            ),
                          ),
                          dropdownColor: c.surface,
                          items: const [
                            DropdownMenuItem(value: 0, child: Text('0% GST')),
                            DropdownMenuItem(value: 500, child: Text('5% GST')),
                            DropdownMenuItem(value: 1200, child: Text('12% GST')),
                            DropdownMenuItem(value: 1800, child: Text('18% GST')),
                            DropdownMenuItem(value: 2800, child: Text('28% GST')),
                          ],
                          onChanged: (v) => setState(() {
                            _gstBps = v ?? 0;
                            _syncPaidIfAuto();
                          }),
                        ),
                      ),
                    ],
                  ),
                  Text('Payment Mode', style: AppType.caption(c.sub)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in const [PaymentMode.cash, PaymentMode.upi, PaymentMode.card, PaymentMode.udhar])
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
                      const SizedBox(width: 10),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: FilterChipPill(
                          'Full Paid',
                          _duePaise == 0 && b.totalPaise > 0,
                          onTap: () => setState(() {
                            if (_payMode == PaymentMode.udhar) _payMode = PaymentMode.cash;
                            _paidManuallyEdited = false;
                            _syncPaidIfAuto();
                          }),
                        ),
                      ),
                    ],
                  ),
                  Divider(color: c.line),
                  _mathRow(c, 'Subtotal', formatInr(b.subtotalPaise, compactWhole: true)),
                  if (b.discountPaise > 0)
                    _mathRow(c, 'Discount', '-${formatInr(b.discountPaise, compactWhole: true)}'),
                  if (b.gstPaise > 0)
                    _mathRow(c, 'GST (${_gstBps ~/ 100}%)', '+${formatInr(b.gstPaise, compactWhole: true)}'),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Grand Total', style: AppType.label(c.ink)),
                      Text(
                        formatInr(b.totalPaise, compactWhole: true),
                        style: AppType.title(c.accent).copyWith(fontSize: 22),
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

  Widget _buildPreviewPane(AppPalette c) {
    final previewInv = _buildDraftInvoiceForPreview();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        const GroupLabel('Live Invoice Preview', first: true),
        ErpInvoicePreviewCard(
          invoice: previewInv,
          profile: widget.appState.erp.profile,
          settings: widget.appState.erp.invoiceSettings,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: AppBtn(
                'Copy Text',
                icon: Mdi.clipboardListOutline,
                kind: BtnKind.secondary,
                height: 44,
                onTap: () async {
                  await Clipboard.setData(
                    ClipboardData(text: formatErpBillText(previewInv, widget.appState.erp.profile)),
                  );
                  if (mounted) showErpToast(context, 'Bill preview copied');
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppBtn(
                'WhatsApp',
                icon: Mdi.whatsapp,
                kind: BtnKind.secondary,
                height: 44,
                onTap: () => shareWhatsAppOrText(
                  context,
                  phone: previewInv.customerPhone,
                  message: formatErpBillText(previewInv, widget.appState.erp.profile),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _mathRow(AppPalette c, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: AppType.small(c.sub)),
            Text(v, style: AppType.small(c.ink).copyWith(fontWeight: FontWeight.w600)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final erp = widget.appState.erp;
    final b = _breakdown;
    final isWide = MediaQuery.sizeOf(context).width >= 820;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: BackHeader(
                      widget.editingInvoice != null
                          ? 'Edit ${widget.editingInvoice!.receiptNo}'
                          : 'POS Billing (${erp.peekNextBillNumber()})',
                      onBack: () => Navigator.of(context).pop(),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: c.accentSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      formatInr(b.totalPaise, compactWhole: true),
                      style: AppType.label(c.accentInk),
                    ),
                  ),
                ],
              ),
            ),

            if (!isWide)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: SegmentedPill<_PosPhoneTab>(
                  items: const [
                    (_PosPhoneTab.create, 'Create Bill'),
                    (_PosPhoneTab.preview, 'Live Preview'),
                  ],
                  value: _phoneTab,
                  onChanged: (v) => setState(() => _phoneTab = v),
                ),
              ),

            Expanded(
              child: isWide
                  ? Row(
                      children: [
                        Expanded(flex: 6, child: _buildCreateBillPane(c, erp)),
                        Expanded(flex: 5, child: _buildPreviewPane(c)),
                      ],
                    )
                  : (_phoneTab == _PosPhoneTab.create
                      ? _buildCreateBillPane(c, erp)
                      : _buildPreviewPane(c)),
            ),

            // Sticky Bottom CTA Bar
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: c.surface,
                border: Border(top: BorderSide(color: c.line)),
              ),
              child: Row(
                children: [
                  AppBtn(
                    'Reset',
                    kind: BtnKind.secondary,
                    height: 48,
                    onTap: _resetDraft,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppBtn(
                      widget.editingInvoice != null
                          ? 'Update Bill (${formatInr(b.totalPaise, compactWhole: true)})'
                          : 'Generate Bill (${formatInr(b.totalPaise, compactWhole: true)})',
                      icon: Mdi.filePdfBox,
                      kind: BtnKind.accent,
                      height: 48,
                      busy: _busy,
                      enabled: _cart.isNotEmpty && !_busy,
                      onTap: _generateBill,
                    ),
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
