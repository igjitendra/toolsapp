import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pro_csc_core/pro_csc_core.dart';
import 'package:qr/qr.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

void showErpToast(BuildContext context, String message, {bool isError = false}) {
  final c = PaletteScope.of(context);
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: AppType.small(Colors.white)),
        backgroundColor: isError ? c.accent : c.ink,
        behavior: SnackBarBehavior.floating,
      ),
    );
}

Future<T?> _showErpSheet<T>(
  BuildContext context, {
  required Widget Function(BuildContext sheetCtx, AppPalette c) builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) {
      final c = PaletteScope.of(sheetCtx);
      return AnimatedPadding(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheetCtx).bottom),
        child: Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadii.card),
            ),
            border: Border(top: BorderSide(color: c.lineStrong, width: 0.7)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
              child: builder(sheetCtx, c),
            ),
          ),
        ),
      );
    },
  );
}

Widget _sheetHandle(AppPalette c) => Center(
      child: Container(
        width: 40,
        height: 4,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: c.lineStrong,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );

Widget _erpInput(
  AppPalette c, {
  required TextEditingController controller,
  required String label,
  String? hint,
  TextInputType keyboardType = TextInputType.text,
  int maxLines = 1,
  bool autofocus = false,
  ValueChanged<String>? onChanged,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: keyboardType,
      maxLines: maxLines,
      onChanged: onChanged,
      style: AppType.body(c.ink),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: AppType.small(c.sub),
        hintStyle: AppType.small(c.faint),
        filled: true,
        fillColor: c.sunken,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: c.lineStrong, width: 0.8),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: c.lineStrong, width: 0.8),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: c.accent, width: 1.4),
        ),
      ),
    ),
  );
}

Widget _choiceChip(
  AppPalette c, {
  required String label,
  required bool selected,
  required VoidCallback onTap,
}) {
  return TapBounce(
    scaleTo: 0.94,
    borderRadius: BorderRadius.circular(999),
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: selected ? c.accent : c.sunken,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: selected ? c.accent : c.lineStrong,
          width: 0.8,
        ),
      ),
      child: Text(
        label,
        style: AppType.label(selected ? Colors.white : c.ink).copyWith(fontSize: 12),
      ),
    ),
  );
}

Future<void> shareWhatsAppOrText(
  BuildContext context, {
  required String phone,
  required String message,
}) async {
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length >= 10) {
    final normalized = digits.length == 10 ? '91$digits' : digits;
    final waUrl =
        'https://wa.me/$normalized?text=${Uri.encodeComponent(message)}';
    try {
      await PlatformFiles.openUrl(waUrl);
      return;
    } catch (_) {}
  }
  await PlatformFiles.shareText(message);
}

Future<void> generateAndOpenReceiptPdf(
  BuildContext context, {
  required AppState appState,
  required ErpInvoice invoice,
  required ReceiptFormat format,
  required void Function(String path, String name) onOpenViewer,
  String? tokenNumber,
  bool shareDirectly = false,
  bool downloadToDevice = false,
}) async {
  try {
    final bytes = await buildErpReceiptPdf(
      invoice: invoice,
      profile: appState.erp.profile,
      invoiceSettings: appState.erp.invoiceSettings,
      format: format,
      tokenNumber: tokenNumber,
    );
    final fmtTag = switch (format) {
      ReceiptFormat.a4 => 'A4',
      ReceiptFormat.thermal80 => '80mm',
      ReceiptFormat.thermal58 => '58mm',
    };
    final stem = format == ReceiptFormat.a4
        ? 'bill_${invoice.receiptNo}'
        : '${invoice.receiptNo}_$fmtTag';
    final outFile = appState.storage.freeFile(
      stem,
      'pdf',
      appState.erp.receiptsFolder,
    );
    await outFile.writeAsBytes(bytes, flush: true);
    appState.erp.attachInvoicePdfPath(invoice.id, outFile.path);
    if (!context.mounted) return;
    final name = outFile.path.split(Platform.pathSeparator).last;
    if (downloadToDevice) {
      final saved = SavedFile(
        id: 'bill_${invoice.id}',
        name: name,
        path: outFile.path,
        size: bytes.length,
        modifiedAt: DateTime.now().millisecondsSinceEpoch,
      );
      final folder = await PlatformFiles.saveToDevice(saved);
      if (context.mounted) {
        showErpToast(
          context,
          folder.isNotEmpty ? 'Saved $name to $folder' : 'Saved $name in CSC Receipts',
        );
      }
    } else if (shareDirectly) {
      await PlatformFiles.shareFile(outFile.path, title: invoice.receiptNo);
    } else {
      onOpenViewer(outFile.path, name);
    }
  } catch (e) {
    if (context.mounted) {
      showErpToast(context, 'Receipt error: $e', isError: true);
    }
  }
}

/// 1. Shop Profile Sheet (Shop Name, Operator, CSC ID, UPI QR, GSTIN)
Future<void> showShopProfileSheet(BuildContext context, AppState appState) {
  final p = appState.erp.profile;
  final shopCtrl = TextEditingController(text: p.shopName);
  final opCtrl = TextEditingController(text: p.operatorName);
  final cscCtrl = TextEditingController(text: p.cscId);
  final phoneCtrl = TextEditingController(text: p.phone);
  final emailCtrl = TextEditingController(text: p.email);
  final addrCtrl = TextEditingController(text: p.address);
  final gstCtrl = TextEditingController(text: p.gstin);
  final upiCtrl = TextEditingController(text: p.upiId);
  final footerCtrl = TextEditingController(text: p.receiptFooter);

  return _showErpSheet(
    context,
    builder: (ctx, c) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sheetHandle(c),
        Text('CSC Shop Profile & Receipt Setup',
            style: AppType.title(c.ink).copyWith(fontSize: 20)),
        const SizedBox(height: 4),
        Text(
          'Used on PDF Receipts & UPI Payment QR codes.',
          style: AppType.small(c.sub),
        ),
        const SizedBox(height: 14),
        _erpInput(c, controller: shopCtrl, label: 'Shop / Kendra Name *'),
        _erpInput(c, controller: opCtrl, label: 'VLE / Operator Name'),
        Row(
          children: [
            Expanded(child: _erpInput(c, controller: cscCtrl, label: 'CSC ID')),
            const SizedBox(width: 10),
            Expanded(
              child: _erpInput(
                c,
                controller: phoneCtrl,
                label: 'Shop Phone',
                keyboardType: TextInputType.phone,
              ),
            ),
          ],
        ),
        _erpInput(
          c,
          controller: emailCtrl,
          label: 'Email (optional)',
          keyboardType: TextInputType.emailAddress,
        ),
        _erpInput(c, controller: addrCtrl, label: 'Address / Village / Town', maxLines: 2),
        Row(
          children: [
            Expanded(
              child: _erpInput(
                c,
                controller: upiCtrl,
                label: 'UPI ID (for Pay QR)',
                hint: 'shop@okaxis',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: _erpInput(c, controller: gstCtrl, label: 'GSTIN (optional)')),
          ],
        ),
        _erpInput(c, controller: footerCtrl, label: 'Receipt Footer Note', maxLines: 2),
        const SizedBox(height: 6),
        AppBtn(
          'Save Shop Profile',
          icon: Mdi.contentSaveOutline,
          kind: BtnKind.accent,
          onTap: () {
            appState.erp.saveShopProfile(
              p.copyWith(
                shopName: shopCtrl.text.trim().isEmpty
                    ? 'Jan Seva Kendra / CSC'
                    : shopCtrl.text.trim(),
                operatorName: opCtrl.text.trim(),
                cscId: cscCtrl.text.trim(),
                phone: phoneCtrl.text.trim(),
                email: emailCtrl.text.trim(),
                address: addrCtrl.text.trim(),
                gstin: gstCtrl.text.trim(),
                upiId: upiCtrl.text.trim(),
                receiptFooter: footerCtrl.text.trim(),
              ),
            );
            Navigator.pop(ctx);
            showErpToast(context, 'Shop profile saved');
          },
        ),
      ],
    ),
  );
}

/// 2. New Work Order Sheet (+ Naya Kaam with Token, Rate Card pick, Customer pick, Payment/Udhar)
Future<void> showNewWorkOrderSheet(
  BuildContext context,
  AppState appState, {
  ErpServiceItem? presetService,
  ErpCustomer? presetCustomer,
}) {
  final titleCtrl = TextEditingController(text: presetService?.nameEn ?? '');
  final feeCtrl = TextEditingController(
    text: presetService != null
        ? paiseToDecimalString(presetService.defaultFeePaise).replaceAll('.00', '')
        : '50',
  );
  final govtCtrl = TextEditingController(
    text: presetService != null && presetService.govtChallanPaise > 0
        ? paiseToDecimalString(presetService.govtChallanPaise).replaceAll('.00', '')
        : '0',
  );
  final initialTotal =
      (presetService?.defaultFeePaise ?? 5000) + (presetService?.govtChallanPaise ?? 0);
  final paidCtrl = TextEditingController(
    text: paiseToDecimalString(initialTotal).replaceAll('.00', ''),
  );
  final custNameCtrl = TextEditingController(text: presetCustomer?.name ?? '');
  final custPhoneCtrl = TextEditingController(text: presetCustomer?.phone ?? '');
  final refCtrl = TextEditingController();
  final noteCtrl = TextEditingController();

  ErpCustomer? selectedCust = presetCustomer;
  String? selectedServiceId = presetService?.id;
  PaymentMode payMode = PaymentMode.cash;
  int? dueAt = DateTime.now().add(const Duration(days: 3)).millisecondsSinceEpoch;
  bool paidManuallyEdited = false;

  void syncPaidText() {
    if (paidManuallyEdited) return;
    final total = parseRupeesToPaise(feeCtrl.text) + parseRupeesToPaise(govtCtrl.text);
    paidCtrl.text = payMode == PaymentMode.udhar
        ? '0'
        : paiseToDecimalString(total).replaceAll('.00', '');
  }

  syncPaidText();

  return _showErpSheet(
    context,
    builder: (ctx, c) => StatefulBuilder(
      builder: (ctx, setS) {
        final feeP = parseRupeesToPaise(feeCtrl.text);
        final govtP = parseRupeesToPaise(govtCtrl.text);
        final totalP = feeP + govtP;
        final paidP = parseRupeesToPaise(paidCtrl.text).clamp(0, totalP).toInt();
        final dueP = totalP - paidP;
        final services = appState.erp.services;
        final activeCusts = appState.erp.customers.where((e) => !e.isArchived).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sheetHandle(c),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '+ Naya Kaam (${appState.erp.nextTokenNumber(erpDayKey(DateTime.now().millisecondsSinceEpoch))})',
                    style: AppType.title(c.ink).copyWith(fontSize: 20),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text('Total ${formatInr(totalP, compactWhole: true)}',
                      style: AppType.label(c.accentInk)),
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (services.isNotEmpty) ...[
              Text('Quick Pick CSC Service', style: AppType.caption(c.sub)),
              const SizedBox(height: 6),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: services.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final s = services[i];
                    return _choiceChip(
                      c,
                      label: '${s.nameEn} (${formatInr(s.totalChargePaise, compactWhole: true)})',
                      selected: selectedServiceId == s.id,
                      onTap: () => setS(() {
                        selectedServiceId = s.id;
                        titleCtrl.text = s.nameEn;
                        feeCtrl.text = paiseToDecimalString(s.defaultFeePaise).replaceAll('.00', '');
                        govtCtrl.text = paiseToDecimalString(s.govtChallanPaise).replaceAll('.00', '');
                        paidManuallyEdited = false;
                        syncPaidText();
                      }),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
            ],

            _erpInput(
              c,
              controller: titleCtrl,
              label: 'Service / Kaam Title *',
              hint: 'Caste Certificate, New PAN, e-KYC...',
            ),

            if (activeCusts.isNotEmpty) ...[
              Text('Select Saved Customer (or enter new below)', style: AppType.caption(c.sub)),
              const SizedBox(height: 6),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: activeCusts.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    if (i == 0) {
                      return _choiceChip(
                        c,
                        label: 'Walk-in / New',
                        selected: selectedCust == null,
                        onTap: () => setS(() => selectedCust = null),
                      );
                    }
                    final cust = activeCusts[i - 1];
                    return _choiceChip(
                      c,
                      label: cust.name,
                      selected: selectedCust?.id == cust.id,
                      onTap: () => setS(() {
                        selectedCust = cust;
                        custNameCtrl.text = cust.name;
                        custPhoneCtrl.text = cust.phone;
                      }),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
            ],

            Row(
              children: [
                Expanded(
                  child: _erpInput(
                    c,
                    controller: custNameCtrl,
                    label: 'Customer Name',
                    hint: 'Walk-in',
                    onChanged: (_) {
                      if (selectedCust != null) setS(() => selectedCust = null);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _erpInput(
                    c,
                    controller: custPhoneCtrl,
                    label: 'Mobile No.',
                    keyboardType: TextInputType.phone,
                    onChanged: (_) {
                      if (selectedCust != null) setS(() => selectedCust = null);
                    },
                  ),
                ),
              ],
            ),

            Row(
              children: [
                Expanded(
                  child: _erpInput(
                    c,
                    controller: feeCtrl,
                    label: 'Shop Fee (₹)',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setS(syncPaidText),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _erpInput(
                    c,
                    controller: govtCtrl,
                    label: 'Govt Challan (₹)',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setS(syncPaidText),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _erpInput(
                    c,
                    controller: paidCtrl,
                    label: 'Paid Now (₹)',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setS(() => paidManuallyEdited = true),
                  ),
                ),
              ],
            ),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final mode in PaymentMode.values)
                  _choiceChip(
                    c,
                    label: paymentModeLabel(mode),
                    selected: payMode == mode,
                    onTap: () => setS(() {
                      payMode = mode;
                      paidManuallyEdited = false;
                      if (mode == PaymentMode.udhar) {
                        paidCtrl.text = '0';
                      } else {
                        paidCtrl.text =
                            paiseToDecimalString(totalP).replaceAll('.00', '');
                      }
                    }),
                  ),
              ],
            ),
            if (dueP > 0) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(AppRadii.control),
                ),
                child: Text(
                  'Balance ${formatInr(dueP, compactWhole: true)} will be posted to Customer Khata (auto-creates customer if new).',
                  style: AppType.small(c.accentInk),
                ),
              ),
            ],
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: _erpInput(
                    c,
                    controller: refCtrl,
                    label: 'Portal Ref / Ack No.',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _erpInput(
                    c,
                    controller: noteCtrl,
                    label: 'Notes (Aadhaar auto-masked)',
                  ),
                ),
              ],
            ),

            Row(
              children: [
                Text('Promised:', style: AppType.small(c.sub)),
                const SizedBox(width: 8),
                for (final days in [0, 3, 7, 15]) ...[
                  _choiceChip(
                    c,
                    label: days == 0 ? 'Today' : '+${days}d',
                    selected: dueAt != null &&
                        erpDayKey(dueAt!) ==
                            erpDayKey(
                              DateTime.now().add(Duration(days: days)).millisecondsSinceEpoch,
                            ),
                    onTap: () => setS(() {
                      dueAt = DateTime.now().add(Duration(days: days)).millisecondsSinceEpoch;
                    }),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
            const SizedBox(height: 16),

            AppBtn(
              'Save Kaam & Generate Token',
              icon: Mdi.check,
              kind: BtnKind.accent,
              onTap: () {
                try {
                  var customerId = selectedCust?.id;
                  var cName = custNameCtrl.text.trim();
                  final cPhone = custPhoneCtrl.text.trim();
                  if (dueP > 0 && customerId == null) {
                    if (cName.isEmpty) cName = cPhone.isEmpty ? 'Khata Customer' : cPhone;
                    final created = appState.erp.addCustomer(name: cName, phone: cPhone);
                    customerId = created.id;
                  } else if (customerId == null && cPhone.isNotEmpty && cName.isNotEmpty) {
                    final created = appState.erp.addCustomer(name: cName, phone: cPhone);
                    customerId = created.id;
                  }
                  final order = appState.erp.createWorkOrder(
                    title: titleCtrl.text,
                    customerId: customerId,
                    customerName: cName.isEmpty ? 'Walk-in' : cName,
                    customerPhone: cPhone,
                    serviceId: selectedServiceId,
                    portalRefNo: refCtrl.text,
                    feePaise: feeP,
                    govtCostPaise: govtP,
                    paidPaise: paidP,
                    paymentMode: payMode,
                    dueAt: dueAt,
                    notes: noteCtrl.text,
                  );
                  Navigator.pop(ctx);
                  showErpToast(context, 'Token ${order.tokenNumber} created!');
                } catch (e) {
                  showErpToast(ctx, '$e', isError: true);
                }
              },
            ),
          ],
        );
      },
    ),
  );
}

/// 3. Work Order Detail Sheet (Status, Portal Ref, Attach Docs, Collect Due, Receipt PDF, WhatsApp)
Future<void> showWorkOrderDetailSheet(
  BuildContext context, {
  required AppState appState,
  required String orderId,
  required void Function(String path, String name) onOpenViewer,
}) {
  return _showErpSheet(
    context,
    builder: (ctx, c) => StatefulBuilder(
      builder: (ctx, setS) {
        final order = appState.erp.workOrders.cast<ErpWorkOrder?>().firstWhere(
              (o) => o?.id == orderId,
              orElse: () => null,
            );
        if (order == null) {
          return Column(
            children: [
              _sheetHandle(c),
              Text('Work order deleted', style: AppType.item(c.sub)),
            ],
          );
        }
        final inv = order.invoiceId == null
            ? null
            : appState.erp.invoices.cast<ErpInvoice?>().firstWhere(
                  (i) => i?.id == order.invoiceId,
                  orElse: () => null,
                );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sheetHandle(c),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: c.accent,
                    borderRadius: BorderRadius.circular(AppRadii.tile),
                  ),
                  child: Text(order.tokenNumber, style: AppType.label(Colors.white)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(order.title, style: AppType.title(c.ink).copyWith(fontSize: 18)),
                      Text(
                        '${order.customerName}${order.customerPhone.isEmpty ? '' : ' • ${order.customerPhone}'}',
                        style: AppType.small(c.sub),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            Text('Update Status', style: AppType.caption(c.sub)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in WorkOrderStatus.values)
                  _choiceChip(
                    c,
                    label: workOrderStatusLabel(s),
                    selected: order.status == s,
                    onTap: () {
                      try {
                        appState.erp.updateWorkOrderStatus(order.id, s);
                        setS(() {});
                      } catch (e) {
                        showErpToast(ctx, '$e', isError: true);
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: 14),

            GroupCard(
              children: [
                ListRow(
                  title: 'Total Bill',
                  subtitle:
                      'Fee ${formatInr(order.feePaise, compactWhole: true)} + Govt ${formatInr(order.govtCostPaise, compactWhole: true)}',
                  value: formatInr(order.totalBillPaise, compactWhole: true),
                ),
                ListRow(
                  title: 'Paid (${paymentModeLabel(order.paymentMode)})',
                  value: formatInr(order.paidPaise, compactWhole: true),
                ),
                ListRow(
                  title: 'Balance Due',
                  titleColor: order.duePaise > 0 ? c.accent : const Color(0xFF15803D),
                  value: order.duePaise > 0
                      ? formatInr(order.duePaise, compactWhole: true)
                      : 'Settled',
                ),
                ListRow(
                  leading: MdiIcon(Mdi.tagOutline, color: c.accent),
                  title: 'Portal Ref / Ack No.',
                  subtitle: order.portalRefNo.isEmpty ? 'Tap to add ack/reg no.' : order.portalRefNo,
                  chevron: true,
                  onTap: () async {
                    final ref = await showPromptDialog(
                      ctx,
                      title: 'Portal Reference Number',
                      initial: order.portalRefNo,
                      placeholder: 'e.g. EDIST-2026-99412',
                    );
                    if (ref != null) {
                      appState.erp.updateWorkOrderDetails(id: order.id, portalRefNo: ref);
                      setS(() {});
                    }
                  },
                ),
                if (order.notes.isNotEmpty)
                  ListRow(title: 'Notes', subtitle: order.notes),
              ],
            ),
            const SizedBox(height: 12),

            if (order.duePaise > 0) ...[
              AppBtn(
                'Collect Balance (${formatInr(order.duePaise, compactWhole: true)})',
                icon: Mdi.cashPlus,
                kind: BtnKind.accent,
                onTap: () async {
                  final raw = await showPromptDialog(
                    ctx,
                    title: 'Collect Order Balance',
                    subtitle: 'Pending: ${formatInr(order.duePaise)}',
                    initial: paiseToDecimalString(order.duePaise).replaceAll('.00', ''),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    submitLabel: 'Receive',
                  );
                  if (raw == null) return;
                  final amt = parseRupeesToPaise(raw);
                  try {
                    appState.erp.collectOrderBalance(
                      orderId: order.id,
                      addPaidPaise: amt,
                    );
                    setS(() {});
                  } catch (e) {
                    if (ctx.mounted) showErpToast(ctx, '$e', isError: true);
                  }
                },
              ),
              const SizedBox(height: 10),
            ],

            Row(
              children: [
                Expanded(
                  child: AppBtn(
                    'WhatsApp Status',
                    icon: Mdi.whatsapp,
                    kind: BtnKind.secondary,
                    onTap: () {
                      final refLine = order.portalRefNo.isEmpty
                          ? ''
                          : '\nRef No: ${order.portalRefNo}';
                      final dueLine = order.duePaise > 0
                          ? '\nBalance Due: ${formatInr(order.duePaise)}'
                          : '';
                      final statusMsg = order.status == WorkOrderStatus.readyForPickup
                          ? 'Aapka "${order.title}" (Token ${order.tokenNumber}) taiyar hai. Kripya ${appState.erp.profile.shopName} se prapt karein.$refLine$dueLine'
                          : '${appState.erp.profile.shopName}\nToken: ${order.tokenNumber}\nKaam: ${order.title}\nStatus: ${workOrderStatusLabel(order.status)}$refLine$dueLine';
                      shareWhatsAppOrText(
                        ctx,
                        phone: order.customerPhone,
                        message: statusMsg,
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                if (inv != null)
                  Expanded(
                    child: AppBtn(
                      'Receipt PDF',
                      icon: Mdi.receiptTextOutline,
                      kind: BtnKind.primary,
                      onTap: () {
                        Navigator.pop(ctx);
                        generateAndOpenReceiptPdf(
                          context,
                          appState: appState,
                          invoice: inv,
                          format: ReceiptFormat.a4,
                          tokenNumber: order.tokenNumber,
                          onOpenViewer: onOpenViewer,
                        );
                      },
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            Row(
              children: [
                Expanded(
                  child: AppBtn(
                    'Attach Saved File (${order.attachedFiles.length})',
                    icon: Mdi.paperclip,
                    kind: BtnKind.secondary,
                    onTap: () async {
                      final files = appState.storage.listAllFiles();
                      if (files.isEmpty) {
                        showErpToast(ctx, 'No saved PDFs/files yet.');
                        return;
                      }
                      final picked = await showModalBottomSheet<SavedFile>(
                        context: ctx,
                        backgroundColor: c.surface,
                        builder: (pCtx) => ListView.builder(
                          shrinkWrap: true,
                          itemCount: files.length,
                          itemBuilder: (_, i) => ListRow(
                            title: files[i].name,
                            subtitle: formatSize(files[i].size),
                            onTap: () => Navigator.pop(pCtx, files[i]),
                          ),
                        ),
                      );
                      if (picked != null && !order.attachedFiles.contains(picked.path)) {
                        appState.erp.updateWorkOrderDetails(
                          id: order.id,
                          attachedFiles: [...order.attachedFiles, picked.path],
                        );
                        setS(() {});
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                AppBtn(
                  'Delete',
                  icon: Mdi.trashCanOutline,
                  kind: BtnKind.danger,
                  onTap: () {
                    appState.erp.deleteWorkOrder(order.id);
                    Navigator.pop(ctx);
                    showErpToast(context, 'Work order removed');
                  },
                ),
              ],
            ),

            if (order.attachedFiles.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Attached Documents', style: AppType.caption(c.sub)),
              const SizedBox(height: 6),
              GroupCard(
                children: [
                  for (final path in order.attachedFiles)
                    ListRow(
                      leading: MdiIcon(Mdi.filePdfBox, color: c.accent),
                      title: path.split(Platform.pathSeparator).last,
                      chevron: true,
                      onTap: () {
                        Navigator.pop(ctx);
                        onOpenViewer(
                          path,
                          path.split(Platform.pathSeparator).last,
                        );
                      },
                    ),
                ],
              ),
            ],
          ],
        );
      },
    ),
  );
}

/// 4. Add / Edit Customer Sheet
Future<ErpCustomer?> showAddCustomerSheet(
  BuildContext context,
  AppState appState, {
  ErpCustomer? existing,
}) {
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
  final villageCtrl = TextEditingController(text: existing?.villageWard ?? '');
  final idRefCtrl = TextEditingController(text: existing?.maskedIdRef ?? '');

  return _showErpSheet<ErpCustomer>(
    context,
    builder: (ctx, c) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sheetHandle(c),
        Text(
          existing == null ? 'Add Customer' : 'Edit Customer',
          style: AppType.title(c.ink).copyWith(fontSize: 20),
        ),
        const SizedBox(height: 12),
        _erpInput(c, controller: nameCtrl, label: 'Customer Name *', autofocus: true),
        _erpInput(
          c,
          controller: phoneCtrl,
          label: 'Mobile Number',
          keyboardType: TextInputType.phone,
        ),
        _erpInput(c, controller: villageCtrl, label: 'Village / Ward / Address'),
        _erpInput(
          c,
          controller: idRefCtrl,
          label: 'ID Ref (Aadhaar auto-masked XXXX-XXXX-1234)',
        ),
        const SizedBox(height: 6),
        AppBtn(
          existing == null ? 'Save Customer' : 'Update Customer',
          icon: Mdi.check,
          kind: BtnKind.accent,
          onTap: () {
            try {
              if (existing == null) {
                final created = appState.erp.addCustomer(
                  name: nameCtrl.text,
                  phone: phoneCtrl.text,
                  villageWard: villageCtrl.text,
                  maskedIdRef: idRefCtrl.text,
                );
                Navigator.pop(ctx, created);
              } else {
                final updated = existing.copyWith(
                  name: nameCtrl.text.trim(),
                  phone: phoneCtrl.text.trim(),
                  villageWard: villageCtrl.text.trim(),
                  maskedIdRef: idRefCtrl.text.trim(),
                );
                appState.erp.updateCustomer(updated);
                Navigator.pop(ctx, updated);
              }
            } catch (e) {
              showErpToast(ctx, '$e', isError: true);
            }
          },
        ),
      ],
    ),
  );
}

/// 5. Customer Khata / Udhar-Jama Ledger Sheet
Future<void> showCustomerKhataSheet(
  BuildContext context, {
  required AppState appState,
  required String customerId,
}) {
  return _showErpSheet(
    context,
    builder: (ctx, c) => StatefulBuilder(
      builder: (ctx, setS) {
        final cust = appState.erp.customerById(customerId);
        if (cust == null) {
          return Column(
            children: [
              _sheetHandle(c),
              Text('Customer removed', style: AppType.item(c.sub)),
            ],
          );
        }
        final entries = appState.erp.khataForCustomer(customerId);
        final due = cust.balancePaise;

        Future<void> promptEntry(KhataEntryType type) async {
          final amtCtrl = TextEditingController(
            text: type == KhataEntryType.creditPaid && due > 0
                ? paiseToDecimalString(due).replaceAll('.00', '')
                : '',
          );
          final noteCtrl = TextEditingController();
          var mode = PaymentMode.cash;
          final ok = await showDialog<bool>(
            context: ctx,
            builder: (dCtx) => StatefulBuilder(
              builder: (dCtx, setD) => AlertDialog(
                backgroundColor: c.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadii.card),
                ),
                title: Text(
                  type == KhataEntryType.creditPaid
                      ? 'Jama / Receive Payment'
                      : 'Add Udhar / Balance Due',
                  style: AppType.title(c.ink).copyWith(fontSize: 18),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _erpInput(
                      c,
                      controller: amtCtrl,
                      label: 'Amount (₹) *',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      autofocus: true,
                    ),
                    _erpInput(c, controller: noteCtrl, label: 'Note / Kaam'),
                    if (type == KhataEntryType.creditPaid)
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final m in [PaymentMode.cash, PaymentMode.upi, PaymentMode.bank])
                            _choiceChip(
                              c,
                              label: paymentModeLabel(m),
                              selected: mode == m,
                              onTap: () => setD(() => mode = m),
                            ),
                        ],
                      ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dCtx, false),
                    child: Text('Cancel', style: AppType.label(c.sub)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(dCtx, true),
                    child: Text('Save', style: AppType.label(c.accent)),
                  ),
                ],
              ),
            ),
          );
          if (ok == true) {
            try {
              appState.erp.addKhataEntry(
                customerId: customerId,
                entryType: type,
                amountPaise: parseRupeesToPaise(amtCtrl.text),
                paymentMode: type == KhataEntryType.debitDue ? PaymentMode.udhar : mode,
                note: noteCtrl.text,
              );
              setS(() {});
            } catch (e) {
              if (ctx.mounted) showErpToast(ctx, '$e', isError: true);
            }
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sheetHandle(c),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(cust.name, style: AppType.title(c.ink).copyWith(fontSize: 20)),
                      Text(
                        [
                          if (cust.phone.isNotEmpty) cust.phone,
                          if (cust.villageWard.isNotEmpty) cust.villageWard,
                        ].join(' • '),
                        style: AppType.small(c.sub),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: MdiIcon(Mdi.pencilOutline, color: c.accent),
                  onPressed: () async {
                    await showAddCustomerSheet(ctx, appState, existing: cust);
                    setS(() {});
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),

            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: due > 0 ? c.accentSoft : const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(AppRadii.group),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    due > 0
                        ? 'Pending Udhar (बकाया)'
                        : due < 0
                            ? 'Advance Credit'
                            : 'Khata Settled',
                    style: AppType.bold(
                      due > 0 ? c.accentInk : const Color(0xFF15803D),
                    ),
                  ),
                  Text(
                    formatInr(due.abs()),
                    style: AppType.title(
                      due > 0 ? c.accentInk : const Color(0xFF15803D),
                    ).copyWith(fontSize: 20),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: AppBtn(
                    '+ Jama / Receive',
                    icon: Mdi.cashPlus,
                    kind: BtnKind.accent,
                    onTap: () => promptEntry(KhataEntryType.creditPaid),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppBtn(
                    '+ Udhar / Due',
                    icon: Mdi.plus,
                    kind: BtnKind.secondary,
                    onTap: () => promptEntry(KhataEntryType.debitDue),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            Row(
              children: [
                if (due > 0) ...[
                  Expanded(
                    child: AppBtn(
                      'WhatsApp Reminder',
                      icon: Mdi.whatsapp,
                      kind: BtnKind.primary,
                      onTap: () {
                        final upiLine = appState.erp.profile.upiId.isEmpty
                            ? ''
                            : '\nUPI ID: ${appState.erp.profile.upiId}';
                        shareWhatsAppOrText(
                          ctx,
                          phone: cust.phone,
                          message:
                              'Namaste ${cust.name} ji,\n${appState.erp.profile.shopName} par aapka kul bakiya (Udhar) ${formatInr(due)} hai. Kripya jaldi bhugtan karein.$upiLine',
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: AppBtn(
                    'Delete Customer',
                    icon: Mdi.trashCanOutline,
                    kind: BtnKind.secondary,
                    onTap: () {
                      try {
                        appState.erp.deleteCustomer(cust.id);
                        Navigator.pop(ctx);
                        showErpToast(context, 'Customer deleted');
                      } catch (e) {
                        showErpToast(ctx, '$e', isError: true);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            Text('Ledger History (${entries.length})', style: AppType.caption(c.sub)),
            const SizedBox(height: 6),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No Udhar/Jama entries yet.',
                  style: AppType.small(c.sub),
                  textAlign: TextAlign.center,
                ),
              )
            else
              GroupCard(
                children: [
                  for (final k in entries.take(30))
                    ListRow(
                      title: k.entryType == KhataEntryType.debitDue
                          ? 'Udhar Given (-)'
                          : 'Jama (${paymentModeLabel(k.paymentMode)})',
                      subtitle:
                          '${erpShortDateTime(k.entryAt)}${k.note.isEmpty ? '' : ' • ${k.note}'}',
                      titleColor: k.entryType == KhataEntryType.debitDue
                          ? c.accent
                          : const Color(0xFF15803D),
                      value:
                          '${k.entryType == KhataEntryType.debitDue ? '+' : '-'}${formatInr(k.amountPaise, compactWhole: true)}',
                      onLongPress: () {
                        appState.erp.softDeleteKhataEntry(k.id);
                        setS(() {});
                      },
                    ),
                ],
              ),
          ],
        );
      },
    ),
  );
}

/// 6. Quick POS Bill & PDF Receipt Generator Sheet
Future<void> showQuickBillSheet(
  BuildContext context,
  AppState appState, {
  required void Function(String path, String name) onOpenViewer,
}) {
  final custNameCtrl = TextEditingController(text: 'Walk-in Customer');
  final custPhoneCtrl = TextEditingController();
  final discountCtrl = TextEditingController(text: '0');
  final paidCtrl = TextEditingController();
  final items = <ErpInvoiceItem>[];
  ErpCustomer? selectedCust;
  PaymentMode payMode = PaymentMode.cash;
  ReceiptFormat receiptFormat = ReceiptFormat.a4;
  bool paidEdited = false;

  void syncQuickBillPaid() {
    if (paidEdited) return;
    var sub = 0;
    var tx = 0;
    for (final it in items) {
      sub += it.lineSubtotalPaise;
      tx += it.lineTaxPaise;
    }
    final d = parseRupeesToPaise(discountCtrl.text).clamp(0, sub).toInt();
    final tot = sub - d + tx;
    paidCtrl.text = payMode == PaymentMode.udhar
        ? '0'
        : paiseToDecimalString(tot).replaceAll('.00', '');
  }

  return _showErpSheet(
    context,
    builder: (ctx, c) => StatefulBuilder(
      builder: (ctx, setS) {
        var subtotal = 0;
        var tax = 0;
        for (final it in items) {
          subtotal += it.lineSubtotalPaise;
          tax += it.lineTaxPaise;
        }
        final disc = parseRupeesToPaise(discountCtrl.text).clamp(0, subtotal).toInt();
        final total = subtotal - disc + tax;
        final paid = parseRupeesToPaise(paidCtrl.text).clamp(0, total).toInt();
        final due = total - paid;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sheetHandle(c),
            Text('New Bill / PDF Receipt', style: AppType.title(c.ink).copyWith(fontSize: 20)),
            const SizedBox(height: 10),

            Text('Tap Services to Add to Bill', style: AppType.caption(c.sub)),
            const SizedBox(height: 6),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: appState.erp.services.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final s = appState.erp.services[i];
                  return _choiceChip(
                    c,
                    label: '+ ${s.nameEn} (${formatInr(s.totalChargePaise, compactWhole: true)})',
                    selected: false,
                    onTap: () => setS(() {
                      items.add(
                        ErpInvoiceItem(
                          id: 'it_${items.length}_${DateTime.now().microsecondsSinceEpoch}',
                          label: s.nameEn,
                          qty: 1,
                          unitPricePaise: s.defaultFeePaise,
                          govtChallanPaise: s.govtChallanPaise,
                          gstBps: s.gstBps,
                        ),
                      );
                      paidEdited = false;
                      syncQuickBillPaid();
                    }),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),

            if (items.isNotEmpty)
              GroupCard(
                children: [
                  for (var i = 0; i < items.length; i++)
                    ListRow(
                      title: items[i].label,
                      subtitle: items[i].govtChallanPaise > 0
                          ? 'Fee ${formatInr(items[i].unitPricePaise, compactWhole: true)} + Govt ${formatInr(items[i].govtChallanPaise, compactWhole: true)}'
                          : null,
                      value: formatInr(items[i].lineTotalPaise, compactWhole: true),
                      trailing: IconButton(
                        icon: MdiIcon(Mdi.close, size: 18, color: c.sub),
                        onPressed: () => setS(() {
                          items.removeAt(i);
                          paidEdited = false;
                          syncQuickBillPaid();
                        }),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 10),

            if (appState.erp.customers.isNotEmpty) ...[
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _choiceChip(
                      c,
                      label: 'Walk-in',
                      selected: selectedCust == null,
                      onTap: () => setS(() {
                        selectedCust = null;
                        custNameCtrl.text = 'Walk-in Customer';
                        custPhoneCtrl.clear();
                      }),
                    ),
                    for (final cust in appState.erp.customers.where((e) => !e.isArchived)) ...[
                      const SizedBox(width: 8),
                      _choiceChip(
                        c,
                        label: cust.name,
                        selected: selectedCust?.id == cust.id,
                        onTap: () => setS(() {
                          selectedCust = cust;
                          custNameCtrl.text = cust.name;
                          custPhoneCtrl.text = cust.phone;
                        }),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],

            Row(
              children: [
                Expanded(child: _erpInput(c, controller: custNameCtrl, label: 'Customer Name')),
                const SizedBox(width: 10),
                Expanded(
                  child: _erpInput(
                    c,
                    controller: custPhoneCtrl,
                    label: 'Mobile No.',
                    keyboardType: TextInputType.phone,
                  ),
                ),
              ],
            ),

            Row(
              children: [
                Expanded(
                  child: _erpInput(
                    c,
                    controller: discountCtrl,
                    label: 'Discount (₹)',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setS(syncQuickBillPaid),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _erpInput(
                    c,
                    controller: paidCtrl,
                    label: 'Paid (₹)',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setS(() => paidEdited = true),
                  ),
                ),
              ],
            ),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in PaymentMode.values)
                  _choiceChip(
                    c,
                    label: paymentModeLabel(m),
                    selected: payMode == m,
                    onTap: () => setS(() {
                      payMode = m;
                      paidEdited = false;
                      syncQuickBillPaid();
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                _choiceChip(
                  c,
                  label: 'A4 Receipt',
                  selected: receiptFormat == ReceiptFormat.a4,
                  onTap: () => setS(() => receiptFormat = ReceiptFormat.a4),
                ),
                _choiceChip(
                  c,
                  label: '80mm Thermal',
                  selected: receiptFormat == ReceiptFormat.thermal80,
                  onTap: () => setS(() => receiptFormat = ReceiptFormat.thermal80),
                ),
                _choiceChip(
                  c,
                  label: '58mm Thermal',
                  selected: receiptFormat == ReceiptFormat.thermal58,
                  onTap: () => setS(() => receiptFormat = ReceiptFormat.thermal58),
                ),
              ],
            ),
            const SizedBox(height: 12),

            AppBtn(
              due > 0
                  ? 'Save Bill (${formatInr(total, compactWhole: true)}, Udhar ${formatInr(due, compactWhole: true)})'
                  : 'Create Bill & Open PDF (${formatInr(total, compactWhole: true)})',
              icon: Mdi.receiptTextOutline,
              kind: BtnKind.accent,
              onTap: () async {
                try {
                  var cId = selectedCust?.id;
                  if (due > 0 && cId == null) {
                    final nm = custNameCtrl.text.trim().isEmpty
                        ? 'Khata Customer'
                        : custNameCtrl.text.trim();
                    cId = appState.erp
                        .addCustomer(name: nm, phone: custPhoneCtrl.text.trim())
                        .id;
                  }
                  final inv = appState.erp.createInvoice(
                    customerId: cId,
                    customerName: custNameCtrl.text.trim(),
                    customerPhone: custPhoneCtrl.text.trim(),
                    items: items,
                    discountPaise: disc,
                    paidPaise: paid,
                    paymentMode: payMode,
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  await generateAndOpenReceiptPdf(
                    context,
                    appState: appState,
                    invoice: inv,
                    format: receiptFormat,
                    onOpenViewer: onOpenViewer,
                  );
                } catch (e) {
                  showErpToast(ctx, '$e', isError: true);
                }
              },
            ),
          ],
        );
      },
    ),
  );
}

/// 7. Daily Cashbook Entry Sheet (Expense / Income / Portal Wallet Top-up)
Future<void> showAddCashEntrySheet(BuildContext context, AppState appState) {
  final titleCtrl = TextEditingController();
  final amtCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  var entryType = CashEntryType.expense;
  var category = 'Paper/Toner';
  var mode = PaymentMode.cash;

  return _showErpSheet(
    context,
    builder: (ctx, c) => StatefulBuilder(
      builder: (ctx, setS) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetHandle(c),
          Text('Daily Cashbook Entry', style: AppType.title(c.ink).copyWith(fontSize: 20)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              _choiceChip(
                c,
                label: 'Expense (खर्च)',
                selected: entryType == CashEntryType.expense,
                onTap: () => setS(() => entryType = CashEntryType.expense),
              ),
              _choiceChip(
                c,
                label: 'Wallet Top-up',
                selected: entryType == CashEntryType.walletTopup,
                onTap: () => setS(() {
                  entryType = CashEntryType.walletTopup;
                  category = 'CSC Wallet';
                }),
              ),
              _choiceChip(
                c,
                label: 'Other Income',
                selected: entryType == CashEntryType.manualIncome,
                onTap: () => setS(() => entryType = CashEntryType.manualIncome),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final cat in ['Paper/Toner', 'CSC Wallet', 'Rent/Light', 'Internet', 'Photocopy', 'Misc'])
                _choiceChip(
                  c,
                  label: cat,
                  selected: category == cat,
                  onTap: () => setS(() {
                    category = cat;
                    if (titleCtrl.text.trim().isEmpty) titleCtrl.text = cat;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _erpInput(c, controller: titleCtrl, label: 'Title *', hint: 'A4 Rim / CSC Wallet Recharge'),
          _erpInput(
            c,
            controller: amtCtrl,
            label: 'Amount (₹) *',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          _erpInput(c, controller: noteCtrl, label: 'Note (optional)'),
          Wrap(
            spacing: 8,
            children: [
              for (final m in [PaymentMode.cash, PaymentMode.upi, PaymentMode.bank])
                _choiceChip(
                  c,
                  label: paymentModeLabel(m),
                  selected: mode == m,
                  onTap: () => setS(() => mode = m),
                ),
            ],
          ),
          const SizedBox(height: 14),
          AppBtn(
            'Save Cashbook Entry',
            icon: Mdi.check,
            kind: BtnKind.accent,
            onTap: () {
              try {
                appState.erp.addCashEntry(
                  entryType: entryType,
                  category: category,
                  title: titleCtrl.text,
                  amountPaise: parseRupeesToPaise(amtCtrl.text),
                  paymentMode: mode,
                  note: noteCtrl.text,
                );
                Navigator.pop(ctx);
                showErpToast(context, 'Cashbook entry added');
              } catch (e) {
                showErpToast(ctx, '$e', isError: true);
              }
            },
          ),
        ],
      ),
    ),
  );
}

/// 8. Add / Edit Service Rate Card Item Sheet
Future<void> showServiceRateSheet(
  BuildContext context,
  AppState appState, {
  ErpServiceItem? existing,
}) {
  final codeCtrl = TextEditingController(text: existing?.code ?? '');
  final enCtrl = TextEditingController(text: existing?.nameEn ?? '');
  final hiCtrl = TextEditingController(text: existing?.nameHi ?? '');
  final feeCtrl = TextEditingController(
    text: existing != null
        ? paiseToDecimalString(existing.defaultFeePaise).replaceAll('.00', '')
        : '50',
  );
  final govtCtrl = TextEditingController(
    text: existing != null
        ? paiseToDecimalString(existing.govtChallanPaise).replaceAll('.00', '')
        : '0',
  );
  var selectedCat = existing?.category ?? kErpServiceCategories.first;

  return _showErpSheet(
    context,
    builder: (ctx, c) => StatefulBuilder(
      builder: (ctx, setS) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetHandle(c),
          Text(
            existing == null ? 'Add CSC Service Rate' : 'Edit Service Rate',
            style: AppType.title(c.ink).copyWith(fontSize: 20),
          ),
          const SizedBox(height: 12),
          Text('Category', style: AppType.caption(c.sub)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final cat in kErpServiceCategories)
                _choiceChip(
                  c,
                  label: cat,
                  selected: selectedCat == cat,
                  onTap: () => setS(() => selectedCat = cat),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _erpInput(c, controller: enCtrl, label: 'Service Name (English) *'),
          _erpInput(c, controller: hiCtrl, label: 'Hindi Name (optional)'),
          Row(
            children: [
              Expanded(child: _erpInput(c, controller: codeCtrl, label: 'Short Code')),
              const SizedBox(width: 10),
              Expanded(
                child: _erpInput(
                  c,
                  controller: feeCtrl,
                  label: 'Shop Fee (₹)',
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _erpInput(
                  c,
                  controller: govtCtrl,
                  label: 'Govt Challan (₹)',
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          AppBtn(
            'Save Rate',
            icon: Mdi.contentSaveOutline,
            kind: BtnKind.accent,
            onTap: () {
              try {
                appState.erp.upsertService(
                  id: existing?.id,
                  code: codeCtrl.text,
                  nameEn: enCtrl.text,
                  nameHi: hiCtrl.text,
                  category: selectedCat,
                  defaultFeePaise: parseRupeesToPaise(feeCtrl.text),
                  govtChallanPaise: parseRupeesToPaise(govtCtrl.text),
                );
                Navigator.pop(ctx);
                showErpToast(context, 'Service rate saved');
              } catch (e) {
                showErpToast(ctx, '$e', isError: true);
              }
            },
          ),
        ],
      ),
    ),
  );
}

/// 9. Add Reminder Sheet
Future<void> showAddReminderSheet(BuildContext context, AppState appState) {
  final titleCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  var daysOffset = 1;
  ErpCustomer? selectedCust;

  return _showErpSheet(
    context,
    builder: (ctx, c) => StatefulBuilder(
      builder: (ctx, setS) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetHandle(c),
          Text('Add Shop / Follow-up Reminder',
              style: AppType.title(c.ink).copyWith(fontSize: 20)),
          const SizedBox(height: 12),
          _erpInput(
            c,
            controller: titleCtrl,
            label: 'Reminder Title *',
            hint: 'PAN dispatch check / Caste cert download / Fee due',
          ),
          _erpInput(c, controller: noteCtrl, label: 'Details (optional)'),
          Wrap(
            spacing: 8,
            children: [
              for (final d in [0, 1, 3, 7, 30])
                _choiceChip(
                  c,
                  label: d == 0
                      ? 'Today'
                      : d == 1
                          ? 'Tomorrow'
                          : '+${d}d',
                  selected: daysOffset == d,
                  onTap: () => setS(() => daysOffset = d),
                ),
            ],
          ),
          if (appState.erp.customers.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Link Customer (optional)', style: AppType.caption(c.sub)),
            const SizedBox(height: 6),
            SizedBox(
              height: 34,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _choiceChip(
                    c,
                    label: 'General Shop',
                    selected: selectedCust == null,
                    onTap: () => setS(() => selectedCust = null),
                  ),
                  for (final cust in appState.erp.customers.where((e) => !e.isArchived)) ...[
                    const SizedBox(width: 8),
                    _choiceChip(
                      c,
                      label: cust.name,
                      selected: selectedCust?.id == cust.id,
                      onTap: () => setS(() => selectedCust = cust),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          AppBtn(
            'Save Reminder',
            icon: Mdi.bellOutline,
            kind: BtnKind.accent,
            onTap: () {
              try {
                final target = DateTime.now().add(Duration(days: daysOffset));
                appState.erp.addReminder(
                  customerId: selectedCust?.id,
                  title: titleCtrl.text,
                  note: noteCtrl.text,
                  remindAt: target.millisecondsSinceEpoch,
                );
                Navigator.pop(ctx);
                showErpToast(context, 'Reminder added');
              } catch (e) {
                showErpToast(ctx, '$e', isError: true);
              }
            },
          ),
        ],
      ),
    ),
  );
}

/// 10. Add Custom Govt / CSC Portal Bookmark Sheet
Future<void> showAddBookmarkSheet(BuildContext context, AppState appState) {
  final nameCtrl = TextEditingController();
  final urlCtrl = TextEditingController(text: 'https://');
  final catCtrl = TextEditingController(text: 'State Portal');

  return _showErpSheet(
    context,
    builder: (ctx, c) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sheetHandle(c),
        Text('Add CSC / Govt Portal Bookmark',
            style: AppType.title(c.ink).copyWith(fontSize: 20)),
        const SizedBox(height: 12),
        _erpInput(c, controller: nameCtrl, label: 'Portal Name *', hint: 'UP Bhulekh / e-District'),
        _erpInput(
          c,
          controller: urlCtrl,
          label: 'Portal URL *',
          keyboardType: TextInputType.url,
        ),
        _erpInput(c, controller: catCtrl, label: 'Category'),
        const SizedBox(height: 6),
        AppBtn(
          'Save Portal',
          icon: Mdi.bookmarkOutline,
          kind: BtnKind.accent,
          onTap: () {
            try {
              appState.erp.addBookmark(
                name: nameCtrl.text,
                url: urlCtrl.text,
                category: catCtrl.text,
              );
              Navigator.pop(ctx);
              showErpToast(context, 'Portal added');
            } catch (e) {
              showErpToast(ctx, '$e', isError: true);
            }
          },
        ),
      ],
    ),
  );
}

/// 11. Collect Balance Due Against an Invoice
Future<void> showCollectBillDueSheet(
  BuildContext context,
  AppState appState,
  ErpInvoice invoice,
) {
  final amtCtrl = TextEditingController(
    text: paiseToDecimalString(invoice.duePaise).replaceAll('.00', ''),
  );
  var mode = PaymentMode.cash;

  return _showErpSheet(
    context,
    builder: (ctx, c) => StatefulBuilder(
      builder: (ctx, setS) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetHandle(c),
          Text('Collect Bill Payment', style: AppType.title(c.ink).copyWith(fontSize: 20)),
          const SizedBox(height: 4),
          Text(
            '${invoice.receiptNo} • ${invoice.customerName} • Due ${formatInr(invoice.duePaise, compactWhole: true)}',
            style: AppType.small(c.sub),
          ),
          const SizedBox(height: 12),
          _erpInput(
            c,
            controller: amtCtrl,
            label: 'Receiving Amount (₹)',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in [PaymentMode.cash, PaymentMode.upi, PaymentMode.bank])
                _choiceChip(
                  c,
                  label: paymentModeLabel(m),
                  selected: mode == m,
                  onTap: () => setS(() => mode = m),
                ),
            ],
          ),
          const SizedBox(height: 14),
          AppBtn(
            'Record Payment',
            icon: Mdi.cashPlus,
            kind: BtnKind.accent,
            onTap: () {
              try {
                final p = parseRupeesToPaise(amtCtrl.text);
                appState.erp.collectInvoiceBalance(
                  invoiceId: invoice.id,
                  addPaidPaise: p,
                  paymentMode: mode,
                );
                Navigator.pop(ctx);
                showErpToast(context, 'Payment recorded (${formatInr(p, compactWhole: true)})');
              } catch (e) {
                showErpToast(ctx, '$e', isError: true);
              }
            },
          ),
        ],
      ),
    ),
  );
}

Color parseErpHexColor(String hex, Color fallback) {
  try {
    final clean = hex.trim().replaceFirst('#', '');
    if (clean.length == 6) return Color(int.parse('FF$clean', radix: 16));
    if (clean.length == 8) return Color(int.parse(clean, radix: 16));
  } catch (_) {}
  return fallback;
}

/// Offline Vector UPI / Text QR Code Renderer using `package:qr/qr.dart`.
class ErpUpiQrView extends StatelessWidget {
  final String data;
  final double size;

  const ErpUpiQrView({
    super.key,
    required this.data,
    this.size = 84,
  });

  @override
  Widget build(BuildContext context) {
    final qr = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final img = QrImage(qr);
    return Container(
      width: size + 8,
      height: size + 8,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.black12),
      ),
      child: CustomPaint(
        size: Size.square(size),
        painter: _ErpQrPainter(img),
      ),
    );
  }
}

class _ErpQrPainter extends CustomPainter {
  final QrImage qrImage;
  const _ErpQrPainter(this.qrImage);

  @override
  void paint(Canvas canvas, Size size) {
    final count = qrImage.moduleCount;
    if (count <= 0) return;
    final cell = size.width / count;
    final paint = Paint()..color = Colors.black;
    for (var r = 0; r < count; r++) {
      for (var c = 0; c < count; c++) {
        if (qrImage.isDark(r, c)) {
          canvas.drawRect(
            Rect.fromLTWH(c * cell, r * cell, cell + 0.25, cell + 0.25),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_ErpQrPainter oldDelegate) => oldDelegate.qrImage != qrImage;
}

/// Styled Invoice Preview Widget used both inside Settings/Billing and Bill Modal.
class ErpInvoicePreviewCard extends StatelessWidget {
  final ErpInvoice invoice;
  final ErpShopProfile profile;
  final ErpInvoiceSettings settings;

  const ErpInvoicePreviewCard({
    super.key,
    required this.invoice,
    required this.profile,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    final primary = parseErpHexColor(settings.primaryColorHex, const Color(0xFFAB183D));
    final hdrBg = parseErpHexColor(settings.headerBgHex, const Color(0xFFF8FAFC));
    final radius = settings.borderRadius.clamp(0, 16).toDouble();
    final borderW = settings.showBorder ? settings.borderWidth.clamp(1, 4).toDouble() : 0.6;
    final baseSz = settings.fontSize.clamp(12, 18).toDouble();
    final logoFile = profile.logoPath.isNotEmpty ? File(profile.logoPath) : null;
    final hasLogo = logoFile != null && logoFile.existsSync();
    final qrFile = profile.qrCodePath.isNotEmpty ? File(profile.qrCodePath) : null;
    final hasCustomQr = qrFile != null && qrFile.existsSync();
    final qrAmt = invoice.duePaise > 0 ? invoice.duePaise : invoice.totalPaise;
    final upiData = profile.upiId.trim().isNotEmpty
        ? buildUpiPayUri(
            upiId: profile.upiId,
            payeeName: profile.shopName,
            amountPaise: qrAmt,
            note: 'Bill ${invoice.receiptNo}',
          )
        : '';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: settings.showBorder ? primary : const Color(0xFFE5E7EB),
          width: borderW,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header block
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: hdrBg,
              borderRadius: BorderRadius.vertical(top: Radius.circular((radius - 1).clamp(0, 16).toDouble())),
              border: Border(bottom: BorderSide(color: primary.withValues(alpha: 0.25))),
            ),
            child: Row(
              children: [
                if (hasLogo) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(logoFile, width: 44, height: 44, fit: BoxFit.cover),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.shopName,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: baseSz + 3,
                          fontWeight: FontWeight.w700,
                          color: primary,
                        ),
                      ),
                      if (profile.cscId.isNotEmpty || profile.operatorName.isNotEmpty)
                        Text(
                          [
                            if (profile.cscId.isNotEmpty) 'CSC ID: ${profile.cscId}',
                            if (profile.operatorName.isNotEmpty) 'VLE: ${profile.operatorName}',
                          ].join(' | '),
                          style: TextStyle(fontSize: baseSz - 2.5, color: const Color(0xFF4B5563)),
                        ),
                      if (profile.phone.isNotEmpty || profile.address.isNotEmpty)
                        Text(
                          [
                            if (profile.phone.isNotEmpty) profile.phone,
                            if (profile.address.isNotEmpty) profile.address,
                          ].join(' • '),
                          style: TextStyle(fontSize: baseSz - 2.5, color: const Color(0xFF6B7280)),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Bill meta & Customer
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Bill: ${invoice.receiptNo}',
                      style: TextStyle(fontSize: baseSz - 1, fontWeight: FontWeight.w700, color: primary),
                    ),
                    Text(
                      erpShortDateTime(invoice.issuedAt),
                      style: TextStyle(fontSize: baseSz - 2.5, color: const Color(0xFF6B7280)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Customer: ${invoice.customerName}${invoice.customerPhone.isNotEmpty ? ' (${invoice.customerPhone})' : ''}',
                  style: TextStyle(fontSize: baseSz - 1.5, color: const Color(0xFF111827)),
                ),
                const Divider(height: 16, color: Color(0xFFE5E7EB)),

                // Table header
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Service',
                        style: TextStyle(fontSize: baseSz - 2, fontWeight: FontWeight.w700, color: const Color(0xFF374151)),
                      ),
                    ),
                    SizedBox(
                      width: 34,
                      child: Text(
                        'Qty',
                        textAlign: TextAlign.right,
                        style: TextStyle(fontSize: baseSz - 2, fontWeight: FontWeight.w700, color: const Color(0xFF374151)),
                      ),
                    ),
                    SizedBox(
                      width: 78,
                      child: Text(
                        'Total',
                        textAlign: TextAlign.right,
                        style: TextStyle(fontSize: baseSz - 2, fontWeight: FontWeight.w700, color: const Color(0xFF374151)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                for (final it in invoice.items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2.5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(it.label, style: TextStyle(fontSize: baseSz - 1.5, color: const Color(0xFF111827))),
                        ),
                        SizedBox(
                          width: 34,
                          child: Text(
                            '${it.qty}',
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: baseSz - 1.5, color: const Color(0xFF4B5563)),
                          ),
                        ),
                        SizedBox(
                          width: 78,
                          child: Text(
                            formatInr(it.lineSubtotalPaise, compactWhole: true),
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: baseSz - 1.5, fontWeight: FontWeight.w600, color: const Color(0xFF111827)),
                          ),
                        ),
                      ],
                    ),
                  ),

                const Divider(height: 16, color: Color(0xFFE5E7EB)),
                _invRow('Subtotal', formatInr(invoice.subtotalPaise, compactWhole: true), baseSz - 1.5, const Color(0xFF4B5563)),
                if (invoice.discountPaise > 0)
                  _invRow('Discount', '-${formatInr(invoice.discountPaise, compactWhole: true)}', baseSz - 1.5, const Color(0xFF059669)),
                if (invoice.taxPaise > 0)
                  _invRow('GST', '+${formatInr(invoice.taxPaise, compactWhole: true)}', baseSz - 1.5, const Color(0xFF4B5563)),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Grand Total (${paymentModeLabel(invoice.paymentMode)})',
                        style: TextStyle(fontSize: baseSz, fontWeight: FontWeight.w700, color: const Color(0xFF111827))),
                    Text(
                      formatInr(invoice.totalPaise, compactWhole: true),
                      style: TextStyle(fontSize: baseSz + 3, fontWeight: FontWeight.w800, color: primary),
                    ),
                  ],
                ),

                if (hasCustomQr || upiData.isNotEmpty) ...[
                  const Divider(height: 18, color: Color(0xFFE5E7EB)),
                  Row(
                    children: [
                      if (hasCustomQr)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(qrFile, width: 64, height: 64, fit: BoxFit.cover),
                        )
                      else
                        ErpUpiQrView(data: upiData, size: 64),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Scan to Pay / UPI / QR Code',
                                style: TextStyle(fontSize: baseSz - 1.5, fontWeight: FontWeight.w700, color: primary)),
                            if (profile.upiId.isNotEmpty)
                              Text(profile.upiId, style: TextStyle(fontSize: baseSz - 2.5, color: const Color(0xFF4B5563))),
                            Text('Pay ${formatInr(qrAmt, compactWhole: true)}',
                                style: TextStyle(fontSize: baseSz - 2, fontWeight: FontWeight.w600, color: const Color(0xFF111827))),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 10),
                Text(
                  'This is a computer generated invoice',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: baseSz - 3, color: const Color(0xFF6B7280)),
                ),
                Text(
                  'Generated by Pro CSC Tools',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: baseSz - 2.5, fontWeight: FontWeight.w600, color: primary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _invRow(String l, String r, double sz, Color col) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 1.5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(l, style: TextStyle(fontSize: sz, color: col)),
            Text(r, style: TextStyle(fontSize: sz, fontWeight: FontWeight.w600, color: col)),
          ],
        ),
      );
}

/// 12. 5-Action Invoice Modal (Print/PDF, Download bill_CSC-XXXX.pdf, WhatsApp, Copy, New Bill)
Future<void> showBillInvoiceModal(
  BuildContext context, {
  required AppState appState,
  required ErpInvoice invoice,
  required void Function(String path, String name) onOpenViewer,
  VoidCallback? onNewBill,
}) {
  var fmt = ReceiptFormat.a4;

  return _showErpSheet(
    context,
    builder: (ctx, c) => StatefulBuilder(
      builder: (ctx, setS) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetHandle(c),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Invoice ${invoice.receiptNo}',
                  style: AppType.title(c.ink).copyWith(fontSize: 20),
                ),
              ),
              IconButton(
                icon: MdiIcon(Mdi.close, size: 20, color: c.sub),
                onPressed: () => Navigator.pop(ctx),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ErpInvoicePreviewCard(
            invoice: invoice,
            profile: appState.erp.profile,
            settings: appState.erp.invoiceSettings,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _choiceChip(c, label: 'A4 PDF', selected: fmt == ReceiptFormat.a4, onTap: () => setS(() => fmt = ReceiptFormat.a4)),
              _choiceChip(c, label: '80mm Roll', selected: fmt == ReceiptFormat.thermal80, onTap: () => setS(() => fmt = ReceiptFormat.thermal80)),
              _choiceChip(c, label: '58mm Roll', selected: fmt == ReceiptFormat.thermal58, onTap: () => setS(() => fmt = ReceiptFormat.thermal58)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppBtn(
                  'Print / PDF',
                  icon: Mdi.printerOutline,
                  kind: BtnKind.accent,
                  height: 46,
                  onTap: () async {
                    Navigator.pop(ctx);
                    await generateAndOpenReceiptPdf(
                      context,
                      appState: appState,
                      invoice: invoice,
                      format: fmt,
                      onOpenViewer: onOpenViewer,
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppBtn(
                  'Download PDF',
                  icon: Mdi.downloadOutline,
                  kind: BtnKind.secondary,
                  height: 46,
                  onTap: () => generateAndOpenReceiptPdf(
                    ctx,
                    appState: appState,
                    invoice: invoice,
                    format: fmt,
                    onOpenViewer: onOpenViewer,
                    downloadToDevice: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AppBtn(
                  'WhatsApp',
                  icon: Mdi.whatsapp,
                  kind: BtnKind.secondary,
                  height: 44,
                  onTap: () => shareWhatsAppOrText(
                    ctx,
                    phone: invoice.customerPhone,
                    message: formatErpBillText(invoice, appState.erp.profile),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppBtn(
                  'Copy',
                  icon: Mdi.clipboardListOutline,
                  kind: BtnKind.secondary,
                  height: 44,
                  onTap: () async {
                    await Clipboard.setData(
                      ClipboardData(text: formatErpBillText(invoice, appState.erp.profile)),
                    );
                    if (ctx.mounted) showErpToast(ctx, 'Bill copied to clipboard');
                  },
                ),
              ),
              if (onNewBill != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: AppBtn(
                    'New Bill',
                    icon: Mdi.plus,
                    kind: BtnKind.primary,
                    height: 44,
                    onTap: () {
                      Navigator.pop(ctx);
                      onNewBill();
                    },
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    ),
  );
}
