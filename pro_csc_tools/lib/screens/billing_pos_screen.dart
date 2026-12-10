import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  ErpInvoiceItem toInvoiceItem() => ErpInvoiceItem(
        id: id,
        label: label,
        qty: qty,
        unitPricePaise: unitPricePaise,
        govtChallanPaise: govtChallanPaise,
      );

  int get lineSubtotalPaise => qty * (unitPricePaise + govtChallanPaise);
}

/// Inline embeddable POS Billing workspace matching Pro CSC Tools web structure
/// inside ProCscTools' native Dark Red card system (1-column on phones, 2-column on tablets).
class ErpBillingWorkspace extends StatefulWidget {
  final AppState appState;
  final void Function(String path, String name) onOpenViewer;
  final ErpCustomer? initialCustomer;
  final ErpInvoice? editingInvoice;
  final VoidCallback? onDone;

  const ErpBillingWorkspace({
    super.key,
    required this.appState,
    required this.onOpenViewer,
    this.initialCustomer,
    this.editingInvoice,
    this.onDone,
  });

  @override
  State<ErpBillingWorkspace> createState() => _ErpBillingWorkspaceState();
}

class _ErpBillingWorkspaceState extends State<ErpBillingWorkspace> {
  final _phoneCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _adderPriceCtrl = TextEditingController();
  final _adderQtyCtrl = TextEditingController(text: '1');
  final _discountPctCtrl = TextEditingController(text: '0');
  final _paidCtrl = TextEditingController(text: '0');

  ErpCustomer? _selectedCust;
  ErpServiceItem? _pickedService;
  final List<_CartLine> _cart = [];
  int _gstBps = 0;
  PaymentMode _payMode = PaymentMode.cash;
  bool _paidManuallyEdited = false;
  bool _busy = false;
  String? _matchedStatus;

  @override
  void initState() {
    super.initState();
    _loadFromWidgetArgs();
  }

  @override
  void didUpdateWidget(ErpBillingWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editingInvoice?.id != widget.editingInvoice?.id ||
        oldWidget.initialCustomer?.id != widget.initialCustomer?.id) {
      _loadFromWidgetArgs();
    }
  }

  void _loadFromWidgetArgs() {
    _cart.clear();
    _selectedCust = null;
    _matchedStatus = null;
    _phoneCtrl.clear();
    _nameCtrl.clear();
    _discountPctCtrl.text = '0';
    _gstBps = 0;
    _payMode = PaymentMode.cash;
    _paidManuallyEdited = false;
    _paidCtrl.text = '0';

    final edit = widget.editingInvoice;
    if (edit != null) {
      if (edit.customerId != null) {
        _selectedCust = widget.appState.erp.customerById(edit.customerId);
      }
      _nameCtrl.text = edit.customerName;
      _phoneCtrl.text = edit.customerPhone;
      if (_selectedCust != null) {
        _matchedStatus = 'Customer loaded: ${_selectedCust!.name}';
      }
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
        _discountPctCtrl.text =
            (edit.discountBps / 100.0).toString().replaceAll(RegExp(r'\.0$'), '');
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
      _matchedStatus = 'Customer loaded: ${cust.name}';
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
              ? '${matched.name} (${matched.phone}) • Old Due ${formatInr(matched.balancePaise, compactWhole: true)}'
              : '${matched.name} (${matched.phone})';
        });
        return;
      }
    }
    setState(() {
      _selectedCust = null;
      _matchedStatus = null;
    });
  }

  void _selectService(ErpServiceItem s) {
    setState(() {
      _pickedService = s;
      _adderPriceCtrl.text =
          paiseToDecimalString(s.totalChargePaise).replaceAll('.00', '');
    });
  }

  void _addSelectedServiceToCart({ErpServiceItem? directService}) {
    final s = directService ?? _pickedService;
    if (s == null) {
      showErpToast(context, 'Select a service first', isError: true);
      return;
    }
    final int qty = directService != null
        ? 1
        : (int.tryParse(_adderQtyCtrl.text.trim()) ?? 1).clamp(1, 999).toInt();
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
    });
  }

  ErpInvoice _buildPreviewInvoice() {
    final b = _breakdown;
    final erp = widget.appState.erp;
    return ErpInvoice(
      id: widget.editingInvoice?.id ?? 'preview',
      receiptNo: widget.editingInvoice?.receiptNo ?? erp.peekNextBillNumber(),
      customerId: _selectedCust?.id,
      customerName: _nameCtrl.text.trim().isEmpty ? 'Customer' : _nameCtrl.text.trim(),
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
      showErpToast(context, 'Enter Customer Name.', isError: true);
      return;
    }
    if (_cart.isEmpty) {
      showErpToast(context, 'Add at least one service to generate bill.', isError: true);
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
      if (mounted) {
        _resetDraft();
        widget.onDone?.call();
      }
    } catch (e) {
      if (mounted) showErpToast(context, '$e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _sectionCard(AppPalette c, {required String title, required Widget child}) =>
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadii.group),
          border: Border.all(color: c.lineStrong, width: 0.7),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: AppType.bold(c.ink).copyWith(fontSize: 16)),
            const SizedBox(height: 12),
            child,
          ],
        ),
      );

  Widget _input(
    AppPalette c, {
    required TextEditingController controller,
    required String label,
    String? hint,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
  }) =>
      Padding(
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
            hintStyle: AppType.small(c.faint),
            filled: true,
            fillColor: c.sunken,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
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
              borderSide: BorderSide(color: c.accent, width: 1.4),
            ),
          ),
        ),
      );

  Widget _buildLeftControls(AppPalette c, ErpStore erp) {
    final b = _breakdown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Card 1: Customer Details
        _sectionCard(
          c,
          title: 'Customer Details',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _input(
                c,
                controller: _phoneCtrl,
                label: 'Mobile Number (10 digits)',
                hint: 'Enter mobile number',
                keyboardType: TextInputType.phone,
                onChanged: _onPhoneChanged,
              ),
              if (_matchedStatus != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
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
                _input(
                  c,
                  controller: _nameCtrl,
                  label: 'Customer Name *',
                  hint: 'Customer Name',
                ),
            ],
          ),
        ),

        // Card 2: Add Services
        _sectionCard(
          c,
          title: 'Add Services',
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
                children: [
                  Expanded(
                    child: _input(
                      c,
                      controller: _adderQtyCtrl,
                      label: 'Qty',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _input(
                      c,
                      controller: _adderPriceCtrl,
                      label: 'Custom Price (₹)',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                ],
              ),
              AppBtn(
                'Add to Bill',
                icon: Mdi.plus,
                kind: BtnKind.accent,
                height: 46,
                onTap: () => _addSelectedServiceToCart(),
              ),
              if (erp.services.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in erp.services.take(6))
                      FilterChipPill(
                        '+ ${s.nameEn}',
                        false,
                        onTap: () => _addSelectedServiceToCart(directService: s),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),

        // Card 3: Bill Options & Generate
        _sectionCard(
          c,
          title: 'Bill Options',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _input(
                      c,
                      controller: _discountPctCtrl,
                      label: 'Discount (%)',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(_syncPaidIfAuto),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _gstBps,
                      decoration: InputDecoration(
                        labelText: 'GST (%)',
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
                        DropdownMenuItem(value: 0, child: Text('No GST (0%)')),
                        DropdownMenuItem(value: 500, child: Text('GST 5%')),
                        DropdownMenuItem(value: 1200, child: Text('GST 12%')),
                        DropdownMenuItem(value: 1800, child: Text('GST 18%')),
                        DropdownMenuItem(value: 2800, child: Text('GST 28%')),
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
              _input(
                c,
                controller: _paidCtrl,
                label: 'Paid Now (₹)',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() => _paidManuallyEdited = true),
              ),
              Row(
                children: [
                  AppBtn(
                    'Reset Form',
                    kind: BtnKind.secondary,
                    height: 46,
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
                      height: 46,
                      busy: _busy,
                      enabled: _cart.isNotEmpty && !_busy,
                      onTap: _generateBill,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRightPreview(AppPalette c) {
    final previewInv = _buildPreviewInvoice();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionCard(
          c,
          title: 'Bill Preview (${_cart.length} items)',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_cart.isNotEmpty) ...[
                for (var i = 0; i < _cart.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${_cart[i].label} × ${_cart[i].qty}',
                            style: AppType.small(c.ink).copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          formatInr(_cart[i].lineSubtotalPaise, compactWhole: true),
                          style: AppType.small(c.ink),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => setState(() {
                            _cart.removeAt(i);
                            _syncPaidIfAuto();
                          }),
                          child: MdiIcon(Mdi.close, size: 16, color: c.accent),
                        ),
                      ],
                    ),
                  ),
                Divider(color: c.line),
              ],
              ErpInvoicePreviewCard(
                invoice: previewInv,
                profile: widget.appState.erp.profile,
                settings: widget.appState.erp.invoiceSettings,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: AppBtn(
                      'Copy',
                      icon: Mdi.clipboardListOutline,
                      kind: BtnKind.secondary,
                      height: 42,
                      onTap: () async {
                        await Clipboard.setData(
                          ClipboardData(text: formatErpBillText(previewInv, widget.appState.erp.profile)),
                        );
                        if (mounted) showErpToast(context, 'Bill text copied');
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppBtn(
                      'WhatsApp',
                      icon: Mdi.whatsapp,
                      kind: BtnKind.secondary,
                      height: 42,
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
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final erp = widget.appState.erp;
    final isWide = MediaQuery.sizeOf(context).width >= 820;

    if (isWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _buildLeftControls(c, erp)),
          const SizedBox(width: 14),
          Expanded(child: _buildRightPreview(c)),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildLeftControls(c, erp),
        _buildRightPreview(c),
      ],
    );
  }
}

/// Optional standalone full-screen wrapper around [ErpBillingWorkspace].
class BillingPosScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 16, 4),
              child: BackHeader(
                editingInvoice != null
                    ? 'Edit ${editingInvoice!.receiptNo}'
                    : 'Billing (${appState.erp.peekNextBillNumber()})',
                onBack: () => Navigator.of(context).pop(),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  ErpBillingWorkspace(
                    appState: appState,
                    onOpenViewer: onOpenViewer,
                    initialCustomer: initialCustomer,
                    editingInvoice: editingInvoice,
                    onDone: () {
                      if (editingInvoice != null && Navigator.canPop(context)) {
                        Navigator.of(context).pop(true);
                      }
                    },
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
