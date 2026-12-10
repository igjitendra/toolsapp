import 'dart:convert';
import 'dart:io';

import 'erp_models.dart';
import 'erp_store.dart';

/// Complete Google Apps Script Web App (`doPost`) code for 4-in-1 CSC Master Sync
/// (`Bills_History`, `Customers`, `Services`, `Full_Backup`).
const String kCscGoogleAppsScriptCode = r'''
function doPost(e) {
  try {
    var ss = SpreadsheetApp.getActiveSpreadsheet();
    var data = JSON.parse(e.postData.contents || "{}");
    var action = data.action || "test_dummy";

    function ensureSheet(name, headers) {
      var sh = ss.getSheetByName(name);
      if (!sh) {
        sh = ss.insertSheet(name);
      }
      if (sh.getLastRow() === 0 && headers && headers.length > 0) {
        sh.appendRow(headers);
        var hdr = sh.getRange(1, 1, 1, headers.length);
        hdr.setBackground("#AB183D");
        hdr.setFontColor("#FFFFFF");
        hdr.setFontWeight("bold");
        sh.setFrozenRows(1);
      }
      return sh;
    }

    var billsSheet = ensureSheet("Bills_History", [
      "Bill_No", "Date", "Customer_Name", "Mobile", "Items",
      "Subtotal_INR", "Discount_INR", "GST_INR", "Grand_Total_INR",
      "Paid_INR", "Due_INR", "Payment_Mode", "Created_At"
    ]);
    var custSheet = ensureSheet("Customers", [
      "ID", "Name", "Mobile", "Village_Ward", "Balance_INR", "Created_At"
    ]);
    var srvSheet = ensureSheet("Services", [
      "ID", "Code", "Service_Name", "Category", "Fee_INR", "Govt_Fee_INR", "Active"
    ]);
    var backupSheet = ensureSheet("Full_Backup", [
      "Timestamp", "Bills_Count", "Customers_Count", "Services_Count", "Backup_JSON"
    ]);

    if (action === "test_dummy") {
      return ContentService.createTextOutput(JSON.stringify({
        ok: true,
        message: "Connected & 4 sheets verified!"
      })).setMimeType(ContentService.MimeType.JSON);
    }

    if (action === "add_bill" && data.bill) {
      var b = data.bill;
      billsSheet.appendRow([
        b.billNumber || "", b.date || "", b.customerName || "",
        b.customerMobile || "", b.itemsText || "",
        b.subtotalInr || 0, b.discountInr || 0, b.gstInr || 0,
        b.totalInr || 0, b.paidInr || 0, b.dueInr || 0,
        b.paymentMode || "", b.createdAt || ""
      ]);
      return ContentService.createTextOutput(JSON.stringify({
        ok: true,
        message: "Bill synced"
      })).setMimeType(ContentService.MimeType.JSON);
    }

    if (action === "master_sync") {
      function rewriteRows(sh, headers, rows) {
        sh.clearContents();
        sh.appendRow(headers);
        var hdr = sh.getRange(1, 1, 1, headers.length);
        hdr.setBackground("#AB183D");
        hdr.setFontColor("#FFFFFF");
        hdr.setFontWeight("bold");
        sh.setFrozenRows(1);
        if (rows && rows.length > 0) {
          sh.getRange(2, 1, rows.length, headers.length).setValues(rows);
        }
      }

      var bRows = (data.bills || []).map(function(b) {
        return [
          b.billNumber || "", b.date || "", b.customerName || "",
          b.customerMobile || "", b.itemsText || "",
          b.subtotalInr || 0, b.discountInr || 0, b.gstInr || 0,
          b.totalInr || 0, b.paidInr || 0, b.dueInr || 0,
          b.paymentMode || "", b.createdAt || ""
        ];
      });
      rewriteRows(billsSheet, [
        "Bill_No", "Date", "Customer_Name", "Mobile", "Items",
        "Subtotal_INR", "Discount_INR", "GST_INR", "Grand_Total_INR",
        "Paid_INR", "Due_INR", "Payment_Mode", "Created_At"
      ], bRows);

      var cRows = (data.customers || []).map(function(c) {
        return [c.id || "", c.name || "", c.mobile || "", c.village || "", c.balanceInr || 0, c.createdAt || ""];
      });
      rewriteRows(custSheet, ["ID", "Name", "Mobile", "Village_Ward", "Balance_INR", "Created_At"], cRows);

      var sRows = (data.services || []).map(function(s) {
        return [s.id || "", s.code || "", s.name || "", s.category || "", s.feeInr || 0, s.govtInr || 0, s.active ? "YES" : "NO"];
      });
      rewriteRows(srvSheet, ["ID", "Code", "Service_Name", "Category", "Fee_INR", "Govt_Fee_INR", "Active"], sRows);

      backupSheet.appendRow([
        new Date().toISOString(), bRows.length, cRows.length, sRows.length,
        data.backupJson || "{}"
      ]);

      return ContentService.createTextOutput(JSON.stringify({
        ok: true,
        message: "Master sync complete: " + bRows.length + " bills synced"
      })).setMimeType(ContentService.MimeType.JSON);
    }

    return ContentService.createTextOutput(JSON.stringify({
      ok: false,
      error: "Unknown action"
    })).setMimeType(ContentService.MimeType.JSON);
  } catch (err) {
    return ContentService.createTextOutput(JSON.stringify({
      ok: false,
      error: String(err)
    })).setMimeType(ContentService.MimeType.JSON);
  }
}
''';

class SheetSyncResult {
  final bool ok;
  final String message;

  const SheetSyncResult({required this.ok, required this.message});
}

class ErpSheetsSyncService {
  static Map<String, Object?> _billPayload(ErpInvoice inv) => {
        'billNumber': inv.receiptNo,
        'date': erpDayKey(inv.issuedAt),
        'customerName': inv.customerName,
        'customerMobile': inv.customerPhone,
        'itemsText': inv.items.map((e) => '${e.label} x${e.qty}').join(', '),
        'subtotalInr': paiseToDecimalString(inv.subtotalPaise),
        'discountInr': paiseToDecimalString(inv.discountPaise),
        'gstInr': paiseToDecimalString(inv.taxPaise),
        'totalInr': paiseToDecimalString(inv.totalPaise),
        'paidInr': paiseToDecimalString(inv.paidPaise),
        'dueInr': paiseToDecimalString(inv.duePaise),
        'paymentMode': paymentModeLabel(inv.paymentMode),
        'createdAt': erpShortDateTime(inv.issuedAt),
      };

  static Future<SheetSyncResult> _postJson(
    String rawUrl,
    Map<String, Object?> body,
  ) async {
    final cleanUrl = rawUrl.trim();
    if (!cleanUrl.startsWith('https://script.google.com/')) {
      return const SheetSyncResult(
        ok: false,
        message: 'Enter a valid Google Apps Script Web App URL (https://script.google.com/...).',
      );
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      var uri = Uri.parse(cleanUrl);
      final encoded = jsonEncode(body);
      var req = await client.postUrl(uri);
      req.followRedirects = false;
      req.headers.contentType = ContentType.json;
      req.write(encoded);
      var resp = await req.close();

      // Apps Script returns HTTP 302 redirect to googleusercontent after executing doPost.
      var hops = 0;
      while ((resp.statusCode == 301 ||
              resp.statusCode == 302 ||
              resp.statusCode == 303 ||
              resp.statusCode == 307 ||
              resp.statusCode == 308) &&
          hops < 5) {
        final loc = resp.headers.value(HttpHeaders.locationHeader);
        await resp.drain<void>();
        if (loc == null || loc.isEmpty) break;
        uri = uri.resolve(loc);
        req = await client.getUrl(uri);
        req.followRedirects = false;
        resp = await req.close();
        hops++;
      }

      final respText = await resp.transform(utf8.decoder).join();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        return SheetSyncResult(
          ok: false,
          message: 'HTTP ${resp.statusCode} from Apps Script.',
        );
      }

      try {
        final decoded = jsonDecode(respText);
        if (decoded is Map) {
          final ok = decoded['ok'] == true;
          final msg = (decoded['message'] ?? decoded['error'] ?? '').toString();
          return SheetSyncResult(
            ok: ok,
            message: msg.isEmpty ? (ok ? 'Synced successfully' : 'Sync failed') : msg,
          );
        }
      } catch (_) {
        // Apps Script HTML/plain OK page after 302 redirect
      }
      return const SheetSyncResult(ok: true, message: 'Synced to Google Sheets!');
    } catch (e) {
      return SheetSyncResult(ok: false, message: 'Network error: $e');
    } finally {
      client.close(force: true);
    }
  }

  static Future<SheetSyncResult> testAndCreateSheets(String url) =>
      _postJson(url, {'action': 'test_dummy'});

  static Future<SheetSyncResult> pushSingleBill(String url, ErpInvoice bill) =>
      _postJson(url, {
        'action': 'add_bill',
        'bill': _billPayload(bill),
      });

  static Future<SheetSyncResult> masterSyncAll(String url, ErpStore store) =>
      _postJson(url, {
        'action': 'master_sync',
        'bills': store.invoices.map(_billPayload).toList(),
        'customers': store.customers
            .map((c) => {
                  'id': c.id,
                  'name': c.name,
                  'mobile': c.phone,
                  'village': c.villageWard,
                  'balanceInr': paiseToDecimalString(c.balancePaise),
                  'createdAt': erpShortDateTime(c.createdAt),
                })
            .toList(),
        'services': store.allServices
            .map((s) => {
                  'id': s.id,
                  'code': s.code,
                  'name': s.nameEn,
                  'category': s.category,
                  'feeInr': paiseToDecimalString(s.defaultFeePaise),
                  'govtInr': paiseToDecimalString(s.govtChallanPaise),
                  'active': s.isActive,
                })
            .toList(),
        'backupJson': store.exportBackupJson(),
      });
}
