import 'dart:io';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'erp_models.dart';

String _pdfSafe(String text) {
  final replaced = text.replaceAll('₹', 'Rs.').replaceAll('–', '-').replaceAll('—', '-');
  final buf = StringBuffer();
  for (final rune in replaced.runes) {
    if (rune == 0x0A || (rune >= 0x20 && rune <= 0x7E)) {
      buf.writeCharCode(rune);
    } else if (rune >= 0xA0 && rune <= 0xFF) {
      buf.writeCharCode(rune);
    } else {
      buf.write(' ');
    }
  }
  final out = buf.toString().replaceAll(RegExp(r' +'), ' ').trim();
  return out.isEmpty ? '-' : out;
}

String buildUpiPayUri({
  required String upiId,
  required String payeeName,
  required int amountPaise,
  required String note,
}) {
  final cleanVpa = upiId.trim();
  final pn = Uri.encodeComponent(payeeName.trim().isEmpty ? 'CSC Shop' : payeeName.trim());
  final tn = Uri.encodeComponent(note.trim().isEmpty ? 'CSC Receipt' : note.trim());
  final am = paiseToDecimalString(amountPaise > 0 ? amountPaise : 0);
  if (amountPaise > 0) {
    return 'upi://pay?pa=$cleanVpa&pn=$pn&am=$am&cu=INR&tn=$tn';
  }
  return 'upi://pay?pa=$cleanVpa&pn=$pn&cu=INR&tn=$tn';
}

PdfColor _safeHexColor(String hex, PdfColor fallback) {
  try {
    return PdfColor.fromHex(hex.trim().startsWith('#') ? hex.trim() : '#${hex.trim()}');
  } catch (_) {
    return fallback;
  }
}

pw.MemoryImage? _tryLoadPdfImage(String path) {
  if (path.trim().isEmpty) return null;
  try {
    final f = File(path.trim());
    if (!f.existsSync()) return null;
    final bytes = f.readAsBytesSync();
    if (bytes.isEmpty) return null;
    return pw.MemoryImage(bytes);
  } catch (_) {
    return null;
  }
}

/// Generates an offline PDF receipt in A4, 80mm thermal, or 58mm thermal format
/// using pure-Dart integer paise formatting, custom invoice theme settings,
/// center logo & uploaded/generated UPI Pay QR code.
Future<Uint8List> buildErpReceiptPdf({
  required ErpInvoice invoice,
  required ErpShopProfile profile,
  ErpInvoiceSettings invoiceSettings = const ErpInvoiceSettings(),
  ReceiptFormat format = ReceiptFormat.a4,
  String? tokenNumber,
}) async {
  final doc = pw.Document();
  final isThermal = format != ReceiptFormat.a4;
  final logoImg = _tryLoadPdfImage(profile.logoPath);
  final customQrImg = _tryLoadPdfImage(profile.qrCodePath);
  final qrAmountPaise = invoice.duePaise > 0 ? invoice.duePaise : invoice.totalPaise;
  final hasGeneratedQr = profile.upiId.trim().isNotEmpty && qrAmountPaise > 0;
  final hasQrCheck = customQrImg != null || hasGeneratedQr;

  final estimatedThermalHeight = (310.0 +
          invoice.items.length * 30.0 +
          (logoImg != null ? 46.0 : 0.0) +
          (hasQrCheck ? 115.0 : 0.0) +
          (profile.receiptFooter.trim().isNotEmpty ? 48.0 : 32.0))
      .clamp(340.0, 2400.0)
      .toDouble();
  final pageFormat = switch (format) {
    ReceiptFormat.a4 => PdfPageFormat.a4,
    ReceiptFormat.thermal80 => PdfPageFormat(
        226.77,
        estimatedThermalHeight,
        marginAll: 10,
      ),
    ReceiptFormat.thermal58 => PdfPageFormat(
        164.41,
        estimatedThermalHeight + 30.0,
        marginAll: 8,
      ),
  };

  final baseSize = switch (format) {
    ReceiptFormat.a4 => (invoiceSettings.fontSize.toDouble() - 3.0).clamp(9.0, 14.0).toDouble(),
    ReceiptFormat.thermal80 => 8.5,
    ReceiptFormat.thermal58 => 7.5,
  };

  final baseStyle = pw.TextStyle(fontSize: baseSize);
  final boldStyle = pw.TextStyle(fontSize: baseSize, fontWeight: pw.FontWeight.bold);
  final mutedStyle = pw.TextStyle(fontSize: baseSize - 1, color: PdfColors.grey700);
  final brandRed = _safeHexColor(invoiceSettings.primaryColorHex, PdfColor.fromHex('#AB183D'));
  final headerBg = _safeHexColor(invoiceSettings.headerBgHex, PdfColor.fromHex('#F8FAFC'));

  final upiUri = hasGeneratedQr
      ? buildUpiPayUri(
          upiId: profile.upiId,
          payeeName: profile.shopName,
          amountPaise: qrAmountPaise,
          note: 'Receipt ${invoice.receiptNo}',
        )
      : '';

  final (cgst, sgst) = splitCgstSgst(invoice.taxPaise);
  String inr(int p) => formatInr(p, symbol: 'Rs. ');

  pw.Widget kv(String left, String right, {pw.TextStyle? style}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(child: pw.Text(_pdfSafe(left), style: style ?? baseStyle)),
            pw.SizedBox(width: 8),
            pw.Text(_pdfSafe(right), style: style ?? boldStyle),
          ],
        ),
      );

  final borderRadius = isThermal
      ? 4.0
      : invoiceSettings.borderRadius.clamp(0, 16).toDouble();
  final borderW = isThermal
      ? 0.8
      : (invoiceSettings.showBorder ? invoiceSettings.borderWidth.clamp(1, 4).toDouble() * 0.6 : 0.0);

  final bodyChildren = <pw.Widget>[
    // Shop Header
    pw.Container(
      width: double.infinity,
      padding: pw.EdgeInsets.all(isThermal ? 6 : 12),
      decoration: pw.BoxDecoration(
        color: headerBg,
        border: invoiceSettings.showBorder || isThermal
            ? pw.Border.all(color: brandRed, width: borderW > 0 ? borderW : 0.8)
            : null,
        borderRadius: pw.BorderRadius.circular(borderRadius),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          if (logoImg != null) ...[
            pw.ClipRRect(
              horizontalRadius: 6,
              verticalRadius: 6,
              child: pw.Image(
                logoImg,
                width: isThermal ? 28 : 44,
                height: isThermal ? 28 : 44,
                fit: pw.BoxFit.cover,
              ),
            ),
            pw.SizedBox(width: isThermal ? 6 : 10),
          ],
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment:
                  isThermal ? pw.CrossAxisAlignment.center : pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  _pdfSafe(profile.shopName),
                  style: pw.TextStyle(
                    fontSize: isThermal ? baseSize + 3 : baseSize + 6,
                    fontWeight: pw.FontWeight.bold,
                    color: brandRed,
                  ),
                  textAlign: isThermal ? pw.TextAlign.center : pw.TextAlign.left,
                ),
                if (profile.operatorName.trim().isNotEmpty || profile.cscId.trim().isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 2),
                    child: pw.Text(
                      _pdfSafe([
                        if (profile.operatorName.trim().isNotEmpty) 'VLE: ${profile.operatorName.trim()}',
                        if (profile.cscId.trim().isNotEmpty) 'CSC ID: ${profile.cscId.trim()}',
                      ].join(' | ')),
                      style: mutedStyle,
                    ),
                  ),
                if (profile.address.trim().isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 2),
                    child: pw.Text(
                      _pdfSafe(profile.address),
                      style: mutedStyle,
                      textAlign: isThermal ? pw.TextAlign.center : pw.TextAlign.left,
                    ),
                  ),
                if (profile.phone.trim().isNotEmpty || profile.gstin.trim().isNotEmpty || profile.email.trim().isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 2),
                    child: pw.Text(
                      _pdfSafe([
                        if (profile.phone.trim().isNotEmpty) 'Ph: ${profile.phone.trim()}',
                        if (profile.email.trim().isNotEmpty) profile.email.trim(),
                        if (profile.gstin.trim().isNotEmpty) 'GSTIN: ${profile.gstin.trim()}',
                      ].join(' | ')),
                      style: mutedStyle,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
                _pdfSafe([
                  if (profile.phone.trim().isNotEmpty) 'Ph: ${profile.phone.trim()}',
                  if (profile.gstin.trim().isNotEmpty) 'GSTIN: ${profile.gstin.trim()}',
                ].join(' | ')),
                style: mutedStyle,
              ),
            ),
        ],
      ),
    ),
    pw.SizedBox(height: isThermal ? 6 : 12),

    // Receipt Metadata
    kv('Receipt No:', invoice.receiptNo, style: boldStyle),
    kv('Date:', erpShortDateTime(invoice.issuedAt)),
    if (tokenNumber != null && tokenNumber.trim().isNotEmpty)
      kv('Token:', tokenNumber),
    kv('Customer:', invoice.customerName),
    if (invoice.customerPhone.trim().isNotEmpty)
      kv('Phone:', invoice.customerPhone),
    kv('Mode:', paymentModeLabel(invoice.paymentMode)),

    pw.Divider(thickness: 0.7, color: PdfColors.grey400),

    // Line items header
    pw.Row(
      children: [
        pw.Expanded(child: pw.Text('Service / Item', style: boldStyle)),
        pw.SizedBox(width: 28, child: pw.Text('Qty', style: boldStyle, textAlign: pw.TextAlign.right)),
        pw.SizedBox(width: isThermal ? 58 : 90, child: pw.Text('Amount', style: boldStyle, textAlign: pw.TextAlign.right)),
      ],
    ),
    pw.SizedBox(height: 3),

    for (final it in invoice.items)
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(_pdfSafe(it.label), style: baseStyle),
                  if (it.govtChallanPaise > 0)
                    pw.Text(
                      _pdfSafe(
                        'Fee ${inr(it.unitPricePaise)} + Govt ${inr(it.govtChallanPaise)}',
                      ),
                      style: mutedStyle,
                    ),
                ],
              ),
            ),
            pw.SizedBox(
              width: 28,
              child: pw.Text('${it.qty}', style: baseStyle, textAlign: pw.TextAlign.right),
            ),
            pw.SizedBox(
              width: isThermal ? 58 : 90,
              child: pw.Text(
                _pdfSafe(inr(it.lineTotalPaise)),
                style: baseStyle,
                textAlign: pw.TextAlign.right,
              ),
            ),
          ],
        ),
      ),

    pw.Divider(thickness: 0.7, color: PdfColors.grey400),

    // Totals
    kv('Subtotal', inr(invoice.subtotalPaise)),
    if (invoice.discountPaise > 0)
      kv('Discount', '-${inr(invoice.discountPaise)}'),
    if (invoice.taxPaise > 0) ...[
      kv('CGST', inr(cgst)),
      kv('SGST', inr(sgst)),
    ],
    pw.Divider(thickness: 0.9, color: brandRed),
    kv(
      'TOTAL PAYABLE',
      inr(invoice.totalPaise),
      style: pw.TextStyle(
        fontSize: baseSize + 1.5,
        fontWeight: pw.FontWeight.bold,
        color: brandRed,
      ),
    ),
    kv('Paid', inr(invoice.paidPaise), style: boldStyle),
    if (invoice.duePaise > 0)
      kv(
        'BALANCE DUE (UDHAR)',
        inr(invoice.duePaise),
        style: pw.TextStyle(
          fontSize: baseSize + 0.5,
          fontWeight: pw.FontWeight.bold,
          color: brandRed,
        ),
      )
    else
      kv('Status', 'PAID IN FULL', style: boldStyle),

    if (hasQrCheck) ...[
      pw.SizedBox(height: isThermal ? 8 : 14),
      pw.Center(
        child: pw.Column(
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400, width: 0.8),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: customQrImg != null
                  ? pw.Image(
                      customQrImg,
                      width: isThermal ? 76 : 110,
                      height: isThermal ? 76 : 110,
                      fit: pw.BoxFit.contain,
                    )
                  : pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(
                        errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium,
                      ),
                      data: upiUri,
                      width: isThermal ? 76 : 110,
                      height: isThermal ? 76 : 110,
                    ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              _pdfSafe(
                hasGeneratedQr
                    ? 'Scan to Pay ${inr(qrAmountPaise)} / UPI / QR Code (${profile.upiId})'
                    : 'Scan to Pay / UPI / QR Code',
              ),
              style: mutedStyle,
              textAlign: pw.TextAlign.center,
            ),
          ],
        ),
      ),
    ],

    pw.SizedBox(height: isThermal ? 8 : 14),
    pw.Center(
      child: pw.Column(
        children: [
          if (profile.receiptFooter.trim().isNotEmpty)
            pw.Text(
              _pdfSafe(profile.receiptFooter),
              style: mutedStyle,
              textAlign: pw.TextAlign.center,
            ),
          pw.SizedBox(height: 2),
          pw.Text(
            'This is a computer generated invoice',
            style: mutedStyle,
            textAlign: pw.TextAlign.center,
          ),
          pw.Text(
            'Generated by Pro CSC Tools',
            style: pw.TextStyle(fontSize: baseSize - 1, fontWeight: pw.FontWeight.bold, color: brandRed),
            textAlign: pw.TextAlign.center,
          ),
        ],
      ),
    ),
  ];

  doc.addPage(
    pw.Page(
      pageFormat: pageFormat,
      margin: isThermal
          ? null
          : const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 28),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        mainAxisSize: pw.MainAxisSize.min,
        children: bodyChildren,
      ),
    ),
  );

  return Uint8List.fromList(await doc.save());
}

/// Generates an A4 CSC Billing & Cashbook financial report PDF for any date range.
Future<Uint8List> buildErpReportPdf({
  required ErpPeriodReport report,
  required ErpShopProfile profile,
  required String periodLabel,
  List<ErpInvoice> invoices = const [],
}) async {
  final doc = pw.Document();
  final brandRed = PdfColor.fromHex('#B91C1C');
  final softBg = PdfColor.fromHex('#FEF2F2');
  final boldStyle = pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold);
  final baseStyle = const pw.TextStyle(fontSize: 9.5);
  final mutedStyle = pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700);

  String inr(int p) => formatInr(p, symbol: 'Rs. ');

  pw.Widget statRow(String label, String val, {bool accent = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(_pdfSafe(label), style: baseStyle),
            pw.Text(
              _pdfSafe(val),
              style: accent
                  ? pw.TextStyle(
                      fontSize: 10.5,
                      fontWeight: pw.FontWeight.bold,
                      color: brandRed,
                    )
                  : boldStyle,
            ),
          ],
        ),
      );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 28),
      build: (_) => [
        pw.Container(
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
            color: softBg,
            border: pw.Border.all(color: brandRed, width: 1.2),
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    _pdfSafe(profile.shopName),
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: brandRed,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    _pdfSafe('CSC Billing & Cashbook Report - $periodLabel'),
                    style: boldStyle,
                  ),
                  if (profile.cscId.trim().isNotEmpty)
                    pw.Text(_pdfSafe('CSC ID: ${profile.cscId}'), style: mutedStyle),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    _pdfSafe('${erpDayKey(report.startMs)} to ${erpDayKey(report.endMs)}'),
                    style: boldStyle,
                  ),
                  pw.Text(
                    _pdfSafe('Generated: ${erpShortDateTime(DateTime.now().millisecondsSinceEpoch)}'),
                    style: mutedStyle,
                  ),
                ],
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 14),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey300),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('INCOME & CASH SUMMARY', style: boldStyle),
                    pw.Divider(color: PdfColors.grey300),
                    statRow('Total Bills', '${report.billsCount}'),
                    statRow('Total Billed', inr(report.totalBilledPaise)),
                    statRow('Total Collected', inr(report.totalCollectedPaise), accent: true),
                    statRow('Pending Udhar / Due', inr(report.totalDuePaise)),
                    statRow('Discounts Given', inr(report.discountPaise)),
                    statRow('GST Collected', inr(report.taxPaise)),
                    statRow('Manual Income', inr(report.manualIncomePaise)),
                    statRow('Shop Expenses', inr(report.expensePaise)),
                    statRow('Wallet Top-ups', inr(report.walletTopupPaise)),
                    pw.Divider(color: brandRed),
                    statRow('Net Counter Cash', inr(report.netCashPaise), accent: true),
                  ],
                ),
              ),
            ),
            pw.SizedBox(width: 12),
            pw.Expanded(
              child: pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey300),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('PAYMENT MODE SPLIT', style: boldStyle),
                    pw.Divider(color: PdfColors.grey300),
                    statRow('Cash', inr(report.cashPaise)),
                    statRow('UPI / QR', inr(report.upiPaise)),
                    statRow('Bank / Card', inr(report.bankPaise)),
                    statRow('Udhar (Credit)', inr(report.udharPaise)),
                    pw.SizedBox(height: 10),
                    pw.Text('TOP SERVICES', style: boldStyle),
                    pw.Divider(color: PdfColors.grey300),
                    if (report.topServices.isEmpty)
                      pw.Text('No billed services in period.', style: mutedStyle)
                    else
                      for (final s in report.topServices.take(8))
                        statRow('${s.label} (x${s.count})', inr(s.revenuePaise)),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (invoices.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Text('RECENT BILLS IN PERIOD', style: boldStyle),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerStyle: boldStyle,
            cellStyle: baseStyle,
            headerDecoration: pw.BoxDecoration(color: softBg),
            headers: const ['Receipt', 'Date', 'Customer', 'Mode', 'Total', 'Paid', 'Due'],
            data: [
              for (final inv in invoices.take(40))
                [
                  _pdfSafe(inv.receiptNo),
                  _pdfSafe(erpShortDateTime(inv.issuedAt)),
                  _pdfSafe(inv.customerName),
                  _pdfSafe(paymentModeLabel(inv.paymentMode)),
                  _pdfSafe(inr(inv.totalPaise)),
                  _pdfSafe(inr(inv.paidPaise)),
                  _pdfSafe(inr(inv.duePaise)),
                ],
            ],
          ),
        ],
      ],
    ),
  );

  return Uint8List.fromList(await doc.save());
}
