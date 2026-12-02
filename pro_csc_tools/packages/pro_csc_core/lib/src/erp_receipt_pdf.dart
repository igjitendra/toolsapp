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

/// Generates an offline PDF receipt in A4, 80mm thermal, or 58mm thermal format
/// using pure-Dart integer paise formatting and optional UPI Pay QR code.
Future<Uint8List> buildErpReceiptPdf({
  required ErpInvoice invoice,
  required ErpShopProfile profile,
  ReceiptFormat format = ReceiptFormat.a4,
  String? tokenNumber,
}) async {
  final doc = pw.Document();
  final isThermal = format != ReceiptFormat.a4;
  final pageFormat = switch (format) {
    ReceiptFormat.a4 => PdfPageFormat.a4,
    ReceiptFormat.thermal80 => const PdfPageFormat(226.77, double.infinity, marginAll: 10),
    ReceiptFormat.thermal58 => const PdfPageFormat(164.41, double.infinity, marginAll: 8),
  };

  final baseSize = switch (format) {
    ReceiptFormat.a4 => 10.5,
    ReceiptFormat.thermal80 => 8.5,
    ReceiptFormat.thermal58 => 7.5,
  };

  final baseStyle = pw.TextStyle(fontSize: baseSize);
  final boldStyle = pw.TextStyle(fontSize: baseSize, fontWeight: pw.FontWeight.bold);
  final mutedStyle = pw.TextStyle(fontSize: baseSize - 1, color: PdfColors.grey700);
  final brandRed = PdfColor.fromHex('#B91C1C');

  final qrAmountPaise = invoice.duePaise > 0 ? invoice.duePaise : invoice.totalPaise;
  final hasUpiQr = profile.upiId.trim().isNotEmpty && qrAmountPaise > 0;
  final upiUri = hasUpiQr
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

  final bodyChildren = <pw.Widget>[
    // Shop Header
    pw.Container(
      width: double.infinity,
      padding: pw.EdgeInsets.all(isThermal ? 6 : 12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: brandRed, width: isThermal ? 0.8 : 1.2),
        borderRadius: pw.BorderRadius.circular(isThermal ? 4 : 8),
      ),
      child: pw.Column(
        crossAxisAlignment:
            isThermal ? pw.CrossAxisAlignment.center : pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            _pdfSafe(profile.shopName),
            style: pw.TextStyle(
              fontSize: isThermal ? baseSize + 3 : 17,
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
          if (profile.phone.trim().isNotEmpty || profile.gstin.trim().isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 2),
              child: pw.Text(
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

    if (hasUpiQr) ...[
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
              child: pw.BarcodeWidget(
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
                'Scan & Pay ${inr(qrAmountPaise)} via UPI (${profile.upiId})',
              ),
              style: mutedStyle,
              textAlign: pw.TextAlign.center,
            ),
          ],
        ),
      ),
    ],

    if (profile.receiptFooter.trim().isNotEmpty) ...[
      pw.SizedBox(height: isThermal ? 8 : 14),
      pw.Center(
        child: pw.Text(
          _pdfSafe(profile.receiptFooter),
          style: mutedStyle,
          textAlign: pw.TextAlign.center,
        ),
      ),
    ],
  ];

  doc.addPage(
    pw.Page(
      pageFormat: pageFormat,
      margin: isThermal
          ? null
          : const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 28),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: bodyChildren,
      ),
    ),
  );

  return Uint8List.fromList(await doc.save());
}
