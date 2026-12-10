import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'erp_models.dart';
import 'models.dart';
import 'storage.dart';

/// Pure-Dart offline CSC Shop ERP repository backed by atomic JSON persistence.
class ErpStore {
  final StorageManager storage;

  int _idSeq = 1;
  int _lastBillNumber = 0;
  ErpShopProfile profile = const ErpShopProfile();
  ErpInvoiceSettings invoiceSettings = const ErpInvoiceSettings();
  ErpGoogleSheetConfig sheetConfig = const ErpGoogleSheetConfig();
  List<ErpCustomer> _customers = [];
  List<ErpServiceItem> _services = [];
  List<ErpWorkOrder> _orders = [];
  List<ErpKhataEntry> _khata = [];
  List<ErpInvoice> _invoices = [];
  List<ErpCashEntry> _cashEntries = [];
  List<ErpReminder> _reminders = [];
  List<ErpBookmark> _bookmarks = [];

  ErpStore(this.storage) {
    load();
  }

  Directory get _erpDir {
    final d = Directory(p.join(storage.baseDir.path, 'erp'));
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  File get _dbFile => File(p.join(_erpDir.path, 'erp_db.json'));

  Directory get receiptsFolder {
    final d = Directory(p.join(storage.rootFolder.path, 'CSC Receipts'));
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  List<ErpCustomer> get customers => _customers
      .where((c) => c.deletedAt == null)
      .toList()
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  List<ErpServiceItem> get services =>
      _services.where((s) => s.isActive).toList(growable: false);

  List<ErpServiceItem> get allServices => List.unmodifiable(_services);

  List<ErpWorkOrder> get workOrders => _orders
      .where((o) => o.deletedAt == null)
      .toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<ErpKhataEntry> get khataEntries => _khata
      .where((k) => k.deletedAt == null)
      .toList()
    ..sort((a, b) => b.entryAt.compareTo(a.entryAt));

  List<ErpInvoice> get invoices => _invoices
      .where((i) => i.deletedAt == null)
      .toList()
    ..sort((a, b) => b.issuedAt.compareTo(a.issuedAt));

  List<ErpCashEntry> get cashEntries => _cashEntries
      .where((c) => c.deletedAt == null)
      .toList()
    ..sort((a, b) => b.entryAt.compareTo(a.entryAt));

  List<ErpReminder> get reminders => List.of(_reminders)
    ..sort((a, b) {
      if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
      return a.remindAt.compareTo(b.remindAt);
    });

  List<ErpBookmark> get bookmarks => List.of(_bookmarks)
    ..sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return a.name.compareTo(b.name);
    });

  void load() {
    if (!_dbFile.existsSync()) {
      _services = _defaultServices();
      _bookmarks = _defaultBookmarks();
      _flush(notifyStorage: false);
      return;
    }
    try {
      final map =
          (jsonDecode(_dbFile.readAsStringSync()) as Map).cast<String, Object?>();
      _idSeq = (map['idSeq'] as num?)?.toInt() ?? 1;
      _lastBillNumber = (map['lastBillNumber'] as num?)?.toInt() ?? 0;
      if (map['profile'] is Map) {
        profile = ErpShopProfile.fromJson(
          (map['profile'] as Map).cast<String, Object?>(),
        );
      }
      if (map['invoiceSettings'] is Map) {
        invoiceSettings = ErpInvoiceSettings.fromJson(
          (map['invoiceSettings'] as Map).cast<String, Object?>(),
        );
      }
      if (map['sheetConfig'] is Map) {
        sheetConfig = ErpGoogleSheetConfig.fromJson(
          (map['sheetConfig'] as Map).cast<String, Object?>(),
        );
      }
      _customers = _decodeList(map['customers'], ErpCustomer.fromJson);
      _services = _decodeList(map['services'], ErpServiceItem.fromJson);
      if (_services.isEmpty) _services = _defaultServices();
      _orders = _decodeList(map['orders'], ErpWorkOrder.fromJson);
      _khata = _decodeList(map['khata'], ErpKhataEntry.fromJson);
      _invoices = _decodeList(map['invoices'], ErpInvoice.fromJson);
      _cashEntries = _decodeList(map['cashEntries'], ErpCashEntry.fromJson);
      _reminders = _decodeList(map['reminders'], ErpReminder.fromJson);
      _bookmarks = _decodeList(map['bookmarks'], ErpBookmark.fromJson);
      if (_bookmarks.isEmpty) _bookmarks = _defaultBookmarks();
      _recomputeAllCustomerBalances();
    } catch (_) {
      _services = _defaultServices();
      _bookmarks = _defaultBookmarks();
    }
  }

  List<T> _decodeList<T>(
    Object? raw,
    T Function(Map<String, Object?>) decoder,
  ) {
    if (raw is! List) return <T>[];
    return raw
        .whereType<Map>()
        .map((m) => decoder(m.cast<String, Object?>()))
        .toList();
  }

  void _flush({bool notifyStorage = true}) {
    final payload = {
      'version': 2,
      'idSeq': _idSeq,
      'lastBillNumber': _lastBillNumber,
      'profile': profile.toJson(),
      'invoiceSettings': invoiceSettings.toJson(),
      'sheetConfig': sheetConfig.toJson(),
      'customers': _customers.map((e) => e.toJson()).toList(),
      'services': _services.map((e) => e.toJson()).toList(),
      'orders': _orders.map((e) => e.toJson()).toList(),
      'khata': _khata.map((e) => e.toJson()).toList(),
      'invoices': _invoices.map((e) => e.toJson()).toList(),
      'cashEntries': _cashEntries.map((e) => e.toJson()).toList(),
      'reminders': _reminders.map((e) => e.toJson()).toList(),
      'bookmarks': _bookmarks.map((e) => e.toJson()).toList(),
    };
    final tmp = File(p.join(_erpDir.path, 'erp_db.tmp'));
    tmp.writeAsStringSync(jsonEncode(payload));
    if (_dbFile.existsSync()) _dbFile.deleteSync();
    tmp.renameSync(_dbFile.path);
    if (notifyStorage) storage.notifyChanged();
  }

  String _nextId(String prefix) => newErpId(prefix, _idSeq++);

  int get lastBillNumber => _lastBillNumber;

  String peekNextBillNumber() =>
      'CSC-${(_lastBillNumber + 1).toString().padLeft(4, '0')}';

  // ── Shop Profile, Invoice Theme & Sheets Config ────────────────────────────

  void saveShopProfile(ErpShopProfile next) {
    profile = next;
    _flush();
  }

  void saveInvoiceSettings(ErpInvoiceSettings next) {
    invoiceSettings = next;
    _flush();
  }

  void saveSheetConfig(ErpGoogleSheetConfig next) {
    sheetConfig = next;
    _flush();
  }

  // ── Customers & CRM ────────────────────────────────────────────────────────

  ErpCustomer? customerById(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final c in _customers) {
      if (c.id == id && c.deletedAt == null) return c;
    }
    return null;
  }

  /// Looks up a customer by mobile number (normalizes whitespace/punctuation
  /// and matches exact or trailing 10 digits for Indian mobile convenience).
  ErpCustomer? customerByPhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return null;
    final tail10 = digits.length >= 10 ? digits.substring(digits.length - 10) : digits;
    for (final c in _customers) {
      if (c.deletedAt != null) continue;
      final cDigits = c.phone.replaceAll(RegExp(r'\D'), '');
      if (cDigits.isEmpty) continue;
      final cTail10 =
          cDigits.length >= 10 ? cDigits.substring(cDigits.length - 10) : cDigits;
      if (cDigits == digits || (tail10.length == 10 && cTail10 == tail10)) {
        return c;
      }
    }
    return null;
  }

  ErpCustomer addCustomer({
    required String name,
    String phone = '',
    String villageWard = '',
    String maskedIdRef = '',
  }) {
    final cleanName = name.trim();
    if (cleanName.isEmpty) failUser('Customer name is required.');
    final now = DateTime.now().millisecondsSinceEpoch;
    final cleanPhone = phone.replaceAll(RegExp(r'\s+'), '').trim();
    final c = ErpCustomer(
      id: _nextId('cust'),
      name: cleanName,
      phone: cleanPhone,
      villageWard: villageWard.trim(),
      maskedIdRef: maskAadhaarText(maskedIdRef.trim()),
      balancePaise: 0,
      createdAt: now,
      updatedAt: now,
    );
    _customers.add(c);
    _flush();
    return c;
  }

  void updateCustomer(ErpCustomer updated) {
    final idx = _customers.indexWhere((c) => c.id == updated.id);
    if (idx < 0) failUser('Customer not found.');
    final now = DateTime.now().millisecondsSinceEpoch;
    _customers[idx] = updated.copyWith(
      maskedIdRef: maskAadhaarText(updated.maskedIdRef),
      updatedAt: now,
    );
    _flush();
  }

  void toggleArchiveCustomer(String id) {
    final idx = _customers.indexWhere((c) => c.id == id && c.deletedAt == null);
    if (idx < 0) return;
    final cur = _customers[idx];
    _customers[idx] = cur.copyWith(
      isArchived: !cur.isArchived,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _flush();
  }

  void deleteCustomer(String id) {
    final idx = _customers.indexWhere((c) => c.id == id && c.deletedAt == null);
    if (idx < 0) return;
    final cust = _customers[idx];
    if (cust.balancePaise != 0) {
      failUser(
        'Cannot delete customer with pending Khata balance (${formatInr(cust.balancePaise)}). Settle or archive instead.',
      );
    }
    final hasActiveOrders = _orders.any(
      (o) => o.deletedAt == null && o.customerId == id && !o.isTerminal,
    );
    if (hasActiveOrders) {
      failUser(
        'Customer has active pending Work Orders. Mark them delivered/cancelled first.',
      );
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    _customers[idx] = cust.copyWith(deletedAt: now, updatedAt: now);
    _flush();
  }

  // ── Service Rate Card ──────────────────────────────────────────────────────

  ErpServiceItem upsertService({
    String? id,
    required String code,
    required String nameEn,
    String nameHi = '',
    String category = 'Government',
    required int defaultFeePaise,
    int govtChallanPaise = 0,
    int gstBps = 0,
    bool isActive = true,
  }) {
    if (nameEn.trim().isEmpty) failUser('Service name is required.');
    final cleanCat = category.trim().isEmpty ? 'Government' : category.trim();
    final fee = defaultFeePaise < 0 ? 0 : defaultFeePaise;
    final govt = govtChallanPaise < 0 ? 0 : govtChallanPaise;
    final existingIdx = id == null ? -1 : _services.indexWhere((s) => s.id == id);
    if (existingIdx >= 0) {
      final next = _services[existingIdx].copyWith(
        code: code.trim().isEmpty ? _services[existingIdx].code : code.trim(),
        nameEn: nameEn.trim(),
        nameHi: nameHi.trim(),
        category: cleanCat,
        defaultFeePaise: fee,
        govtChallanPaise: govt,
        gstBps: gstBps < 0 ? 0 : gstBps,
        isActive: isActive,
      );
      _services[existingIdx] = next;
      _flush();
      return next;
    }
    final item = ErpServiceItem(
      id: _nextId('srv'),
      code: code.trim().isEmpty ? 'CSC' : code.trim().toUpperCase(),
      nameEn: nameEn.trim(),
      nameHi: nameHi.trim(),
      category: cleanCat,
      defaultFeePaise: fee,
      govtChallanPaise: govt,
      gstBps: gstBps < 0 ? 0 : gstBps,
      isActive: isActive,
    );
    _services.add(item);
    _flush();
    return item;
  }

  void deleteService(String id) {
    _services.removeWhere((s) => s.id == id);
    _flush();
  }

  // ── Work Orders & Token Queue ──────────────────────────────────────────────

  String nextTokenNumber(String dayKey) {
    var maxNum = 0;
    for (final o in _orders) {
      if (o.tokenDate == dayKey && o.tokenNumber.startsWith('T-')) {
        final n = int.tryParse(o.tokenNumber.substring(2)) ?? 0;
        if (n > maxNum) maxNum = n;
      }
    }
    return 'T-${(maxNum + 1).toString().padLeft(3, '0')}';
  }

  String _nextReceiptNo(int nowMs) {
    final day = erpDayKey(nowMs).replaceAll('-', '');
    final prefix = 'REC-$day-';
    var maxSeq = 0;
    for (final inv in _invoices) {
      if (inv.receiptNo.startsWith(prefix)) {
        final n = int.tryParse(inv.receiptNo.substring(prefix.length)) ?? 0;
        if (n > maxSeq) maxSeq = n;
      }
    }
    return '$prefix${(maxSeq + 1).toString().padLeft(3, '0')}';
  }

  ErpWorkOrder createWorkOrder({
    required String title,
    String? customerId,
    String customerName = 'Walk-in',
    String customerPhone = '',
    String? serviceId,
    String portalRefNo = '',
    required int feePaise,
    int govtCostPaise = 0,
    int paidPaise = 0,
    PaymentMode paymentMode = PaymentMode.cash,
    int? dueAt,
    String notes = '',
    List<String> attachedFiles = const [],
    bool createInvoice = true,
  }) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) failUser('Service / kaam title is required.');
    final now = DateTime.now().millisecondsSinceEpoch;
    final day = erpDayKey(now);

    final cust = customerById(customerId);
    final resolvedCustId = cust?.id;
    final resolvedName = cust?.name ??
        (customerName.trim().isEmpty ? 'Walk-in' : customerName.trim());
    final resolvedPhone = cust?.phone.isNotEmpty == true
        ? cust!.phone
        : customerPhone.trim();

    final fee = feePaise < 0 ? 0 : feePaise;
    final govt = govtCostPaise < 0 ? 0 : govtCostPaise;
    final total = fee + govt;
    final paid = paidPaise.clamp(0, total).toInt();
    final due = total - paid;

    if (due > 0 && resolvedCustId == null) {
      failUser('Udhar / partial payment requires selecting or adding a Customer.');
    }

    final orderId = _nextId('ord');
    String? invId;
    if (createInvoice && total > 0) {
      final inv = _createInvoiceInternal(
        customerId: resolvedCustId,
        customerName: resolvedName,
        customerPhone: resolvedPhone,
        workOrderId: orderId,
        items: [
          ErpInvoiceItem(
            id: _nextId('item'),
            label: cleanTitle,
            qty: 1,
            unitPricePaise: fee,
            govtChallanPaise: govt,
          ),
        ],
        discountPaise: 0,
        paidPaise: paid,
        paymentMode: due > 0 && paid == 0 ? PaymentMode.udhar : paymentMode,
        nowMs: now,
        khataNote: '$cleanTitle (${nextTokenNumber(day)})',
      );
      invId = inv.id;
    } else if (due > 0 && resolvedCustId != null) {
      _khata.add(
        ErpKhataEntry(
          id: _nextId('kh'),
          customerId: resolvedCustId,
          workOrderId: orderId,
          entryType: KhataEntryType.debitDue,
          amountPaise: due,
          paymentMode: PaymentMode.udhar,
          note: '$cleanTitle (${nextTokenNumber(day)})',
          entryAt: now,
        ),
      );
      _recalcBalanceFor(resolvedCustId, now);
    }

    final order = ErpWorkOrder(
      id: orderId,
      tokenNumber: nextTokenNumber(day),
      tokenDate: day,
      customerId: resolvedCustId,
      customerName: resolvedName,
      customerPhone: resolvedPhone,
      serviceId: serviceId,
      title: cleanTitle,
      portalRefNo: portalRefNo.trim(),
      status: WorkOrderStatus.queued,
      feePaise: fee,
      govtCostPaise: govt,
      paidPaise: paid,
      paymentMode: paymentMode,
      dueAt: dueAt,
      notes: maskAadhaarText(notes.trim()),
      attachedFiles: List.of(attachedFiles),
      invoiceId: invId,
      createdAt: now,
      updatedAt: now,
    );
    _orders.add(order);
    _flush();
    return order;
  }

  void updateWorkOrderStatus(
    String id,
    WorkOrderStatus next, {
    String? portalRefNo,
    String? notes,
  }) {
    final idx = _orders.indexWhere((o) => o.id == id && o.deletedAt == null);
    if (idx < 0) failUser('Work order not found.');
    final cur = _orders[idx];
    if (!isValidWorkTransition(cur.status, next)) {
      failUser(
        'Cannot change status directly from ${workOrderStatusLabel(cur.status)} to ${workOrderStatusLabel(next)}.',
      );
    }
    _orders[idx] = cur.copyWith(
      status: next,
      portalRefNo: portalRefNo ?? cur.portalRefNo,
      notes: notes != null ? maskAadhaarText(notes) : cur.notes,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _flush();
  }

  void updateWorkOrderDetails({
    required String id,
    String? portalRefNo,
    String? notes,
    int? dueAt,
    bool clearDueAt = false,
    List<String>? attachedFiles,
  }) {
    final idx = _orders.indexWhere((o) => o.id == id && o.deletedAt == null);
    if (idx < 0) failUser('Work order not found.');
    final cur = _orders[idx];
    _orders[idx] = cur.copyWith(
      portalRefNo: portalRefNo,
      notes: notes != null ? maskAadhaarText(notes) : null,
      dueAt: dueAt,
      clearDueAt: clearDueAt,
      attachedFiles: attachedFiles,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _flush();
  }

  void collectOrderBalance({
    required String orderId,
    required int addPaidPaise,
    PaymentMode paymentMode = PaymentMode.cash,
  }) {
    if (addPaidPaise <= 0) failUser('Amount must be greater than zero.');
    final idx = _orders.indexWhere((o) => o.id == orderId && o.deletedAt == null);
    if (idx < 0) failUser('Work order not found.');
    final cur = _orders[idx];
    final maxAdd = cur.duePaise;
    if (maxAdd <= 0) failUser('Order is already paid in full.');
    final applied = addPaidPaise > maxAdd ? maxAdd : addPaidPaise;
    final now = DateTime.now().millisecondsSinceEpoch;

    _orders[idx] = cur.copyWith(
      paidPaise: cur.paidPaise + applied,
      paymentMode: paymentMode,
      updatedAt: now,
    );

    if (cur.customerId != null) {
      _khata.add(
        ErpKhataEntry(
          id: _nextId('kh'),
          customerId: cur.customerId!,
          workOrderId: cur.id,
          invoiceId: cur.invoiceId,
          entryType: KhataEntryType.creditPaid,
          amountPaise: applied,
          paymentMode: paymentMode,
          note: 'Order payment (${cur.tokenNumber})',
          entryAt: now,
        ),
      );
      _recalcBalanceFor(cur.customerId!, now);
    } else {
      _cashEntries.add(
        ErpCashEntry(
          id: _nextId('cash'),
          entryType: CashEntryType.manualIncome,
          category: 'Counter',
          title: 'Order payment (${cur.tokenNumber})',
          amountPaise: applied,
          paymentMode: paymentMode,
          entryAt: now,
        ),
      );
    }

    if (cur.invoiceId != null) {
      final invIdx = _invoices.indexWhere((i) => i.id == cur.invoiceId);
      if (invIdx >= 0) {
        final inv = _invoices[invIdx];
        final nextPaid = (inv.paidPaise + applied).clamp(0, inv.totalPaise).toInt();
        _invoices[invIdx] = ErpInvoice(
          id: inv.id,
          receiptNo: inv.receiptNo,
          customerId: inv.customerId,
          customerName: inv.customerName,
          customerPhone: inv.customerPhone,
          workOrderId: inv.workOrderId,
          items: inv.items,
          subtotalPaise: inv.subtotalPaise,
          discountPaise: inv.discountPaise,
          taxPaise: inv.taxPaise,
          totalPaise: inv.totalPaise,
          initialPaidPaise: inv.initialPaidPaise,
          paidPaise: nextPaid,
          duePaise: inv.totalPaise - nextPaid,
          paymentMode: inv.initialPaidPaise > 0 ? inv.paymentMode : paymentMode,
          pdfPath: inv.pdfPath,
          issuedAt: inv.issuedAt,
          deletedAt: inv.deletedAt,
        );
      }
    }
    _flush();
  }

  void deleteWorkOrder(String id) {
    final idx = _orders.indexWhere((o) => o.id == id && o.deletedAt == null);
    if (idx < 0) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _orders[idx] = _orders[idx].copyWith(deletedAt: now, updatedAt: now);
    _flush();
  }

  // ── Billing & Invoices ─────────────────────────────────────────────────────

  ErpInvoice _createInvoiceInternal({
    String? customerId,
    required String customerName,
    String customerPhone = '',
    String? workOrderId,
    required List<ErpInvoiceItem> items,
    int discountBps = 0,
    int discountPaise = 0,
    int? gstBps,
    required int paidPaise,
    PaymentMode paymentMode = PaymentMode.cash,
    required int nowMs,
    String khataNote = '',
    bool useCscBillNumber = false,
  }) {
    if (items.isEmpty) failUser('Add at least one bill item.');
    final int subtotal;
    final int disc;
    final int tax;
    final int total;
    if (gstBps != null || discountBps > 0) {
      final breakdown = computeCscBillBreakdown(
        items: items,
        discountBps: discountBps,
        discountPaiseOverride: discountBps > 0 ? null : discountPaise,
        gstBps: gstBps ?? 0,
      );
      subtotal = breakdown.subtotalPaise;
      disc = breakdown.discountPaise;
      tax = breakdown.gstPaise;
      total = breakdown.totalPaise;
    } else {
      var s = 0;
      var t = 0;
      for (final it in items) {
        s += it.lineSubtotalPaise;
        t += it.lineTaxPaise;
      }
      subtotal = s;
      disc = discountPaise.clamp(0, subtotal).toInt();
      tax = t;
      total = subtotal - disc + tax;
    }

    final paid = paidPaise.clamp(0, total).toInt();
    final due = total - paid;

    if (due > 0 && (customerId == null || customerById(customerId) == null)) {
      failUser('Select a Customer before keeping Udhar / balance due.');
    }

    final billNo = useCscBillNumber
        ? 'CSC-${(++_lastBillNumber).toString().padLeft(4, '0')}'
        : _nextReceiptNo(nowMs);

    final inv = ErpInvoice(
      id: _nextId('inv'),
      receiptNo: billNo,
      customerId: customerId,
      customerName: customerName.trim().isEmpty ? 'Walk-in' : customerName.trim(),
      customerPhone: customerPhone.trim(),
      workOrderId: workOrderId,
      items: items,
      subtotalPaise: subtotal,
      discountBps: discountBps,
      discountPaise: disc,
      gstBps: gstBps ?? 0,
      taxPaise: tax,
      totalPaise: total,
      initialPaidPaise: paid,
      paidPaise: paid,
      duePaise: due,
      paymentMode: due > 0 && paid == 0 ? PaymentMode.udhar : paymentMode,
      issuedAt: nowMs,
    );
    _invoices.add(inv);

    if (due > 0 && customerId != null) {
      _khata.add(
        ErpKhataEntry(
          id: _nextId('kh'),
          customerId: customerId,
          workOrderId: workOrderId,
          invoiceId: inv.id,
          entryType: KhataEntryType.debitDue,
          amountPaise: due,
          paymentMode: PaymentMode.udhar,
          note: khataNote.isEmpty ? 'Bill ${inv.receiptNo} due' : khataNote,
          entryAt: nowMs,
        ),
      );
      _recalcBalanceFor(customerId, nowMs);
    }
    return inv;
  }

  ErpInvoice createInvoice({
    String? customerId,
    String customerName = 'Walk-in',
    String customerPhone = '',
    String? workOrderId,
    required List<ErpInvoiceItem> items,
    int discountBps = 0,
    int discountPaise = 0,
    int? gstBps,
    required int paidPaise,
    PaymentMode paymentMode = PaymentMode.cash,
    bool useCscBillNumber = true,
  }) {
    final cust = customerById(customerId);
    final now = DateTime.now().millisecondsSinceEpoch;
    final inv = _createInvoiceInternal(
      customerId: cust?.id,
      customerName: cust?.name ?? customerName,
      customerPhone: cust?.phone ?? customerPhone,
      workOrderId: workOrderId,
      items: items,
      discountBps: discountBps,
      discountPaise: discountPaise,
      gstBps: gstBps,
      paidPaise: paidPaise,
      paymentMode: paymentMode,
      nowMs: now,
      useCscBillNumber: useCscBillNumber,
    );
    _flush();
    return inv;
  }

  /// Updates an existing invoice cleanly (used when clicking "View / Edit" from History)
  /// and synchronizes any Khata due entry cleanly.
  ErpInvoice updateInvoice({
    required String invoiceId,
    String? customerId,
    String customerName = 'Walk-in',
    String customerPhone = '',
    required List<ErpInvoiceItem> items,
    int discountBps = 0,
    int discountPaise = 0,
    int? gstBps,
    required int paidPaise,
    PaymentMode paymentMode = PaymentMode.cash,
  }) {
    final idx = _invoices.indexWhere((i) => i.id == invoiceId && i.deletedAt == null);
    if (idx < 0) failUser('Bill not found.');
    if (items.isEmpty) failUser('Add at least one bill item.');
    final old = _invoices[idx];
    final cust = customerById(customerId);
    final resolvedCustId = cust?.id;
    final now = DateTime.now().millisecondsSinceEpoch;

    final int subtotal;
    final int disc;
    final int tax;
    final int total;
    if (gstBps != null || discountBps > 0) {
      final b = computeCscBillBreakdown(
        items: items,
        discountBps: discountBps,
        discountPaiseOverride: discountBps > 0 ? null : discountPaise,
        gstBps: gstBps ?? 0,
      );
      subtotal = b.subtotalPaise;
      disc = b.discountPaise;
      tax = b.gstPaise;
      total = b.totalPaise;
    } else {
      var s = 0;
      var t = 0;
      for (final it in items) {
        s += it.lineSubtotalPaise;
        t += it.lineTaxPaise;
      }
      subtotal = s;
      disc = discountPaise.clamp(0, subtotal).toInt();
      tax = t;
      total = subtotal - disc + tax;
    }

    final paid = paidPaise.clamp(0, total).toInt();
    final due = total - paid;
    if (due > 0 && resolvedCustId == null) {
      failUser('Select a Customer before keeping Udhar / balance due.');
    }

    // Soft-delete previous khata entries bound to this invoice and re-insert if due > 0.
    for (var i = 0; i < _khata.length; i++) {
      if (_khata[i].deletedAt == null && _khata[i].invoiceId == invoiceId) {
        _khata[i] = _khata[i].copyWith(deletedAt: now);
      }
    }

    final updated = ErpInvoice(
      id: old.id,
      receiptNo: old.receiptNo,
      customerId: resolvedCustId,
      customerName: cust?.name ?? (customerName.trim().isEmpty ? 'Walk-in' : customerName.trim()),
      customerPhone: cust?.phone ?? customerPhone.trim(),
      workOrderId: old.workOrderId,
      items: items,
      subtotalPaise: subtotal,
      discountBps: discountBps,
      discountPaise: disc,
      gstBps: gstBps ?? 0,
      taxPaise: tax,
      totalPaise: total,
      initialPaidPaise: paid,
      paidPaise: paid,
      duePaise: due,
      paymentMode: due > 0 && paid == 0 ? PaymentMode.udhar : paymentMode,
      pdfPath: old.pdfPath,
      issuedAt: old.issuedAt,
      deletedAt: null,
    );
    _invoices[idx] = updated;

    if (due > 0 && resolvedCustId != null) {
      _khata.add(
        ErpKhataEntry(
          id: _nextId('kh'),
          customerId: resolvedCustId,
          workOrderId: old.workOrderId,
          invoiceId: updated.id,
          entryType: KhataEntryType.debitDue,
          amountPaise: due,
          paymentMode: PaymentMode.udhar,
          note: 'Bill ${updated.receiptNo} due',
          entryAt: now,
        ),
      );
    }
    _recomputeAllCustomerBalances();
    _flush();
    return updated;
  }

  /// Soft-deletes a bill from History and reconciles any associated Khata entries.
  void deleteInvoice(String invoiceId) {
    final idx = _invoices.indexWhere((i) => i.id == invoiceId && i.deletedAt == null);
    if (idx < 0) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _invoices[idx] = _invoices[idx].copyWith(deletedAt: now);
    for (var i = 0; i < _khata.length; i++) {
      if (_khata[i].deletedAt == null && _khata[i].invoiceId == invoiceId) {
        _khata[i] = _khata[i].copyWith(deletedAt: now);
      }
    }
    _recomputeAllCustomerBalances();
    _flush();
  }

  void attachInvoicePdfPath(String invoiceId, String path) {
    final idx = _invoices.indexWhere((i) => i.id == invoiceId);
    if (idx < 0) return;
    _invoices[idx] = _invoices[idx].copyWith(pdfPath: path);
    _flush();
  }

  /// Records a payment against an invoice's due balance (Khata jama or counter payment)
  /// and keeps any linked work order synchronized without double-counting cash collected.
  void collectInvoiceBalance({
    required String invoiceId,
    required int addPaidPaise,
    PaymentMode paymentMode = PaymentMode.cash,
  }) {
    if (addPaidPaise <= 0) failUser('Amount must be greater than zero.');
    final idx = _invoices.indexWhere((i) => i.id == invoiceId && i.deletedAt == null);
    if (idx < 0) failUser('Invoice not found.');
    final inv = _invoices[idx];
    if (inv.workOrderId != null) {
      collectOrderBalance(
        orderId: inv.workOrderId!,
        addPaidPaise: addPaidPaise,
        paymentMode: paymentMode,
      );
      return;
    }
    if (inv.duePaise <= 0) failUser('Bill is already paid in full.');
    final applied = addPaidPaise > inv.duePaise ? inv.duePaise : addPaidPaise;
    final nextPaid = (inv.paidPaise + applied).clamp(0, inv.totalPaise).toInt();
    final now = DateTime.now().millisecondsSinceEpoch;

    _invoices[idx] = ErpInvoice(
      id: inv.id,
      receiptNo: inv.receiptNo,
      customerId: inv.customerId,
      customerName: inv.customerName,
      customerPhone: inv.customerPhone,
      workOrderId: inv.workOrderId,
      items: inv.items,
      subtotalPaise: inv.subtotalPaise,
      discountPaise: inv.discountPaise,
      taxPaise: inv.taxPaise,
      totalPaise: inv.totalPaise,
      initialPaidPaise: inv.initialPaidPaise,
      paidPaise: nextPaid,
      duePaise: inv.totalPaise - nextPaid,
      paymentMode: inv.initialPaidPaise > 0 ? inv.paymentMode : paymentMode,
      pdfPath: inv.pdfPath,
      issuedAt: inv.issuedAt,
      deletedAt: inv.deletedAt,
    );

    if (inv.customerId != null) {
      _khata.add(
        ErpKhataEntry(
          id: _nextId('kh'),
          customerId: inv.customerId!,
          invoiceId: inv.id,
          entryType: KhataEntryType.creditPaid,
          amountPaise: applied,
          paymentMode: paymentMode,
          note: 'Bill payment (${inv.receiptNo})',
          entryAt: now,
        ),
      );
      _recalcBalanceFor(inv.customerId!, now);
    } else {
      _cashEntries.add(
        ErpCashEntry(
          id: _nextId('cash'),
          entryType: CashEntryType.manualIncome,
          category: 'Counter',
          title: 'Bill payment (${inv.receiptNo})',
          amountPaise: applied,
          paymentMode: paymentMode,
          entryAt: now,
        ),
      );
    }
    _flush();
  }

  // ── Khata / Udhar Ledger ───────────────────────────────────────────────────

  List<ErpKhataEntry> khataForCustomer(String customerId) => _khata
      .where((k) => k.deletedAt == null && k.customerId == customerId)
      .toList()
    ..sort((a, b) => b.entryAt.compareTo(a.entryAt));

  ErpKhataEntry addKhataEntry({
    required String customerId,
    required KhataEntryType entryType,
    required int amountPaise,
    PaymentMode paymentMode = PaymentMode.cash,
    String note = '',
  }) {
    if (amountPaise <= 0) failUser('Amount must be greater than zero.');
    if (customerById(customerId) == null) failUser('Customer not found.');
    final now = DateTime.now().millisecondsSinceEpoch;
    final entry = ErpKhataEntry(
      id: _nextId('kh'),
      customerId: customerId,
      entryType: entryType,
      amountPaise: amountPaise,
      paymentMode: paymentMode,
      note: maskAadhaarText(note.trim()),
      entryAt: now,
    );
    _khata.add(entry);
    _recalcBalanceFor(customerId, now);
    _flush();
    return entry;
  }

  void softDeleteKhataEntry(String entryId) {
    final idx = _khata.indexWhere((k) => k.id == entryId && k.deletedAt == null);
    if (idx < 0) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final cid = _khata[idx].customerId;
    _khata[idx] = _khata[idx].copyWith(deletedAt: now);
    _recalcBalanceFor(cid, now);
    _flush();
  }

  void _recalcBalanceFor(String customerId, int nowMs) {
    var bal = 0;
    for (final k in _khata) {
      if (k.deletedAt != null || k.customerId != customerId) continue;
      if (k.entryType == KhataEntryType.debitDue) {
        bal += k.amountPaise;
      } else {
        bal -= k.amountPaise;
      }
    }
    final idx = _customers.indexWhere((c) => c.id == customerId);
    if (idx >= 0) {
      _customers[idx] = _customers[idx].copyWith(
        balancePaise: bal,
        updatedAt: nowMs,
      );
    }
  }

  void _recomputeAllCustomerBalances() {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (var i = 0; i < _customers.length; i++) {
      final cid = _customers[i].id;
      var bal = 0;
      for (final k in _khata) {
        if (k.deletedAt != null || k.customerId != cid) continue;
        bal += k.entryType == KhataEntryType.debitDue ? k.amountPaise : -k.amountPaise;
      }
      _customers[i] = _customers[i].copyWith(balancePaise: bal, updatedAt: now);
    }
  }

  /// Verifies strict integer ledger invariant (`balancePaise == SUM(debit) - SUM(credit)`).
  List<String> verifyLedgerIntegrity() {
    final mismatches = <String>[];
    for (final c in _customers) {
      if (c.deletedAt != null) continue;
      var calc = 0;
      for (final k in _khata) {
        if (k.deletedAt != null || k.customerId != c.id) continue;
        calc += k.entryType == KhataEntryType.debitDue ? k.amountPaise : -k.amountPaise;
      }
      if (c.balancePaise != calc) mismatches.add(c.id);
    }
    return mismatches;
  }

  // ── Daily Cashbook (Expenses / Income / Wallet) ────────────────────────────

  ErpCashEntry addCashEntry({
    required CashEntryType entryType,
    required String category,
    required String title,
    required int amountPaise,
    PaymentMode paymentMode = PaymentMode.cash,
    String note = '',
  }) {
    if (amountPaise <= 0) failUser('Amount must be greater than zero.');
    if (title.trim().isEmpty) failUser('Entry title is required.');
    final now = DateTime.now().millisecondsSinceEpoch;
    final e = ErpCashEntry(
      id: _nextId('cash'),
      entryType: entryType,
      category: category.trim().isEmpty ? 'Shop' : category.trim(),
      title: title.trim(),
      amountPaise: amountPaise,
      paymentMode: paymentMode,
      note: maskAadhaarText(note.trim()),
      entryAt: now,
    );
    _cashEntries.add(e);
    _flush();
    return e;
  }

  void deleteCashEntry(String id) {
    final idx = _cashEntries.indexWhere((c) => c.id == id && c.deletedAt == null);
    if (idx < 0) return;
    _cashEntries[idx] = _cashEntries[idx].copyWith(
      deletedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _flush();
  }

  // ── Reminders & Govt Portals ───────────────────────────────────────────────

  ErpReminder addReminder({
    String? customerId,
    String? workOrderId,
    required String title,
    String note = '',
    required int remindAt,
  }) {
    if (title.trim().isEmpty) failUser('Reminder title is required.');
    final r = ErpReminder(
      id: _nextId('rem'),
      customerId: customerId,
      workOrderId: workOrderId,
      title: title.trim(),
      note: maskAadhaarText(note.trim()),
      remindAt: remindAt,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    _reminders.add(r);
    _flush();
    return r;
  }

  void toggleReminderDone(String id) {
    final idx = _reminders.indexWhere((r) => r.id == id);
    if (idx < 0) return;
    _reminders[idx] = _reminders[idx].copyWith(isDone: !_reminders[idx].isDone);
    _flush();
  }

  void deleteReminder(String id) {
    _reminders.removeWhere((r) => r.id == id);
    _flush();
  }

  ErpBookmark addBookmark({
    required String name,
    required String url,
    String category = 'CSC Portal',
  }) {
    if (name.trim().isEmpty) failUser('Portal name is required.');
    var cleanUrl = url.trim();
    if (cleanUrl.isEmpty) failUser('Portal URL is required.');
    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      cleanUrl = 'https://$cleanUrl';
    }
    final b = ErpBookmark(
      id: _nextId('bm'),
      name: name.trim(),
      url: cleanUrl,
      category: category.trim().isEmpty ? 'CSC Portal' : category.trim(),
      isPinned: true,
    );
    _bookmarks.add(b);
    _flush();
    return b;
  }

  void toggleBookmarkPin(String id) {
    final idx = _bookmarks.indexWhere((b) => b.id == id);
    if (idx < 0) return;
    _bookmarks[idx] = _bookmarks[idx].copyWith(isPinned: !_bookmarks[idx].isPinned);
    _flush();
  }

  void deleteBookmark(String id) {
    _bookmarks.removeWhere((b) => b.id == id);
    _flush();
  }

  // ── Daily Dashboard Summary ────────────────────────────────────────────────

  ErpDailySummary dailySummary([String? forDayKey]) {
    final targetDay =
        forDayKey ?? erpDayKey(DateTime.now().millisecondsSinceEpoch);

    var ordersCount = 0;
    var activeQueue = 0;
    var readyCount = 0;
    var deliveredCount = 0;
    var serviceRev = 0;
    var govtChallan = 0;

    for (final o in _orders) {
      if (o.deletedAt != null) continue;
      if (!o.isTerminal) activeQueue++;
      if (o.status == WorkOrderStatus.readyForPickup) readyCount++;
      if (o.tokenDate == targetDay) {
        ordersCount++;
        if (o.status == WorkOrderStatus.delivered) deliveredCount++;
        if (o.status != WorkOrderStatus.cancelled) {
          serviceRev += o.feePaise;
          govtChallan += o.govtCostPaise;
        }
      }
    }

    var collectedToday = 0;
    for (final inv in _invoices) {
      if (inv.deletedAt != null) continue;
      if (erpDayKey(inv.issuedAt) == targetDay) {
        collectedToday += inv.initialPaidPaise;
      }
    }
    // Count Khata jama recoveries made on targetDay (without duplicate counting initialPaidPaise)
    for (final k in _khata) {
      if (k.deletedAt != null) continue;
      if (k.entryType == KhataEntryType.creditPaid &&
          erpDayKey(k.entryAt) == targetDay) {
        collectedToday += k.amountPaise;
      }
    }

    var expenseToday = 0;
    var manualIncomeToday = 0;
    var walletTopupToday = 0;
    for (final c in _cashEntries) {
      if (c.deletedAt != null || erpDayKey(c.entryAt) != targetDay) continue;
      switch (c.entryType) {
        case CashEntryType.expense:
          expenseToday += c.amountPaise;
        case CashEntryType.manualIncome:
          manualIncomeToday += c.amountPaise;
        case CashEntryType.walletTopup:
          walletTopupToday += c.amountPaise;
      }
    }

    var totalUdhar = 0;
    for (final cust in _customers) {
      if (cust.deletedAt == null && cust.balancePaise > 0) {
        totalUdhar += cust.balancePaise;
      }
    }

    final pendingRem = _reminders.where((r) => !r.isDone).length;
    final netCash =
        collectedToday + manualIncomeToday - expenseToday - walletTopupToday;

    return ErpDailySummary(
      dayKey: targetDay,
      ordersCount: ordersCount,
      activeQueueCount: activeQueue,
      readyCount: readyCount,
      deliveredCount: deliveredCount,
      serviceRevenuePaise: serviceRev,
      govtChallanPaise: govtChallan,
      collectedPaise: collectedToday,
      expensePaise: expenseToday,
      manualIncomePaise: manualIncomeToday,
      walletTopupPaise: walletTopupToday,
      netCashPaise: netCash,
      totalOutstandingUdharPaise: totalUdhar,
      pendingRemindersCount: pendingRem,
    );
  }

  /// Computes a strictly integer-paise financial, GST, payment-mode, and
  /// top-service summary for invoices/khata/cashbook entries within `[startMs, endMs]`.
  ErpPeriodReport periodReport({
    required int startMs,
    required int endMs,
  }) {
    var billsCount = 0;
    var totalBilled = 0;
    var totalCollected = 0;
    var totalDue = 0;
    var discount = 0;
    var tax = 0;
    var cash = 0;
    var upi = 0;
    var card = 0;
    var bank = 0;
    var udhar = 0;

    final serviceCounts = <String, int>{};
    final serviceRev = <String, int>{};
    final dayCounts = <String, int>{};
    final dayBilled = <String, int>{};
    final dayCollected = <String, int>{};

    void addByMode(PaymentMode mode, int amountPaise) {
      if (amountPaise <= 0) return;
      switch (mode) {
        case PaymentMode.cash:
          cash += amountPaise;
        case PaymentMode.upi:
          upi += amountPaise;
        case PaymentMode.card:
          card += amountPaise;
        case PaymentMode.bank:
          bank += amountPaise;
        case PaymentMode.udhar:
          udhar += amountPaise;
      }
    }

    for (final inv in _invoices) {
      if (inv.deletedAt != null) continue;
      if (inv.issuedAt < startMs || inv.issuedAt > endMs) continue;
      billsCount++;
      totalBilled += inv.totalPaise;
      totalDue += inv.duePaise;
      discount += inv.discountPaise;
      tax += inv.taxPaise;
      totalCollected += inv.initialPaidPaise;
      addByMode(inv.paymentMode, inv.initialPaidPaise);
      if (inv.duePaise > 0) {
        udhar += inv.duePaise;
      }
      final day = erpDayKey(inv.issuedAt);
      dayCounts[day] = (dayCounts[day] ?? 0) + 1;
      dayBilled[day] = (dayBilled[day] ?? 0) + inv.totalPaise;
      dayCollected[day] = (dayCollected[day] ?? 0) + inv.initialPaidPaise;
      for (final item in inv.items) {
        final key = item.label.trim().isEmpty ? 'Service' : item.label.trim();
        serviceCounts[key] = (serviceCounts[key] ?? 0) + item.qty;
        serviceRev[key] = (serviceRev[key] ?? 0) + item.lineSubtotalPaise;
      }
    }

    for (final k in _khata) {
      if (k.deletedAt != null) continue;
      if (k.entryAt < startMs || k.entryAt > endMs) continue;
      if (k.entryType == KhataEntryType.creditPaid) {
        totalCollected += k.amountPaise;
        addByMode(k.paymentMode, k.amountPaise);
        final day = erpDayKey(k.entryAt);
        dayCollected[day] = (dayCollected[day] ?? 0) + k.amountPaise;
      }
    }

    var expense = 0;
    var manualIncome = 0;
    var walletTopup = 0;
    for (final c in _cashEntries) {
      if (c.deletedAt != null) continue;
      if (c.entryAt < startMs || c.entryAt > endMs) continue;
      switch (c.entryType) {
        case CashEntryType.expense:
          expense += c.amountPaise;
        case CashEntryType.manualIncome:
          manualIncome += c.amountPaise;
          addByMode(c.paymentMode, c.amountPaise);
        case CashEntryType.walletTopup:
          walletTopup += c.amountPaise;
      }
    }

    final topServices = serviceRev.entries
        .map(
          (e) => ErpServiceUsageStat(
            label: e.key,
            count: serviceCounts[e.key] ?? 0,
            revenuePaise: e.value,
          ),
        )
        .toList()
      ..sort((a, b) => b.revenuePaise.compareTo(a.revenuePaise));

    final dayKeys = <String>{...dayBilled.keys, ...dayCollected.keys}.toList()..sort();
    final dailyPoints = [
      for (final d in dayKeys)
        ErpDailyIncomePoint(
          dayKey: d,
          billsCount: dayCounts[d] ?? 0,
          billedPaise: dayBilled[d] ?? 0,
          collectedPaise: dayCollected[d] ?? 0,
        ),
    ];

    final netCash = totalCollected + manualIncome - expense - walletTopup;

    return ErpPeriodReport(
      startMs: startMs,
      endMs: endMs,
      billsCount: billsCount,
      totalBilledPaise: totalBilled,
      totalCollectedPaise: totalCollected,
      totalDuePaise: totalDue,
      discountPaise: discount,
      taxPaise: tax,
      cashPaise: cash,
      upiPaise: upi,
      cardPaise: card,
      bankPaise: bank,
      udharPaise: udhar,
      expensePaise: expense,
      manualIncomePaise: manualIncome,
      walletTopupPaise: walletTopup,
      netCashPaise: netCash,
      topServices: topServices,
      dailyPoints: dailyPoints,
    );
  }

  /// Exports a portable JSON backup snapshot of all ERP records (all money in integer paise).
  String exportBackupJson() {
    final payload = {
      'app': 'ProCscTools-ERP',
      'version': 2,
      'exportedAt': DateTime.now().millisecondsSinceEpoch,
      'idSeq': _idSeq,
      'lastBillNumber': _lastBillNumber,
      'profile': profile.toJson(),
      'invoiceSettings': invoiceSettings.toJson(),
      'sheetConfig': sheetConfig.toJson(),
      'customers': _customers.map((e) => e.toJson()).toList(),
      'services': _services.map((e) => e.toJson()).toList(),
      'orders': _orders.map((e) => e.toJson()).toList(),
      'khata': _khata.map((e) => e.toJson()).toList(),
      'invoices': _invoices.map((e) => e.toJson()).toList(),
      'cashEntries': _cashEntries.map((e) => e.toJson()).toList(),
      'reminders': _reminders.map((e) => e.toJson()).toList(),
      'bookmarks': _bookmarks.map((e) => e.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Restores an ERP JSON backup created by [exportBackupJson] or raw `erp_db.json`.
  void importBackupJson(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) failUser('Invalid backup file format.');
    final map = decoded.cast<String, Object?>();
    final hasAnySection = map.containsKey('profile') ||
        map.containsKey('customers') ||
        map.containsKey('invoices') ||
        map.containsKey('orders');
    if (!hasAnySection) {
      failUser('Backup file does not contain ProCscTools ERP data.');
    }

    _idSeq = (map['idSeq'] as num?)?.toInt() ?? _idSeq;
    _lastBillNumber = (map['lastBillNumber'] as num?)?.toInt() ?? _lastBillNumber;
    if (map['profile'] is Map) {
      profile = ErpShopProfile.fromJson(
        (map['profile'] as Map).cast<String, Object?>(),
      );
    }
    if (map['invoiceSettings'] is Map) {
      invoiceSettings = ErpInvoiceSettings.fromJson(
        (map['invoiceSettings'] as Map).cast<String, Object?>(),
      );
    }
    if (map['sheetConfig'] is Map) {
      sheetConfig = ErpGoogleSheetConfig.fromJson(
        (map['sheetConfig'] as Map).cast<String, Object?>(),
      );
    }
    _customers = _decodeList(map['customers'], ErpCustomer.fromJson);
    final decodedServices = _decodeList(map['services'], ErpServiceItem.fromJson);
    _services = decodedServices.isEmpty ? _defaultServices() : decodedServices;
    _orders = _decodeList(map['orders'], ErpWorkOrder.fromJson);
    _khata = _decodeList(map['khata'], ErpKhataEntry.fromJson);
    _invoices = _decodeList(map['invoices'], ErpInvoice.fromJson);
    _cashEntries = _decodeList(map['cashEntries'], ErpCashEntry.fromJson);
    _reminders = _decodeList(map['reminders'], ErpReminder.fromJson);
    final decodedBookmarks = _decodeList(map['bookmarks'], ErpBookmark.fromJson);
    _bookmarks = decodedBookmarks.isEmpty ? _defaultBookmarks() : decodedBookmarks;
    _recomputeAllCustomerBalances();
    _flush();
  }

  /// Clears transactional ERP records while optionally preserving shop profile and default rate card.
  void resetAllData({bool keepProfile = true}) {
    if (!keepProfile) {
      profile = const ErpShopProfile();
    }
    _idSeq = 1;
    _lastBillNumber = 0;
    _customers = [];
    _orders = [];
    _khata = [];
    _invoices = [];
    _cashEntries = [];
    _reminders = [];
    _services = _defaultServices();
    _bookmarks = _defaultBookmarks();
    _flush();
  }

  static List<ErpServiceItem> _defaultServices() => const [
        ErpServiceItem(
          id: 'srv_pan',
          code: 'PAN-NEW',
          nameEn: 'PAN Card Apply',
          nameHi: 'पैन कार्ड आवेदन',
          category: 'Government',
          defaultFeePaise: 5000,
          govtChallanPaise: 0,
        ),
        ErpServiceItem(
          id: 'srv_aadhaar',
          code: 'UID-UPD',
          nameEn: 'Aadhaar Update',
          nameHi: 'आधार अपडेट',
          category: 'Government',
          defaultFeePaise: 3000,
          govtChallanPaise: 0,
        ),
        ErpServiceItem(
          id: 'srv_voter',
          code: 'NVSP-ID',
          nameEn: 'Voter ID Apply',
          nameHi: 'वोटर आईडी आवेदन',
          category: 'Government',
          defaultFeePaise: 4000,
          govtChallanPaise: 0,
        ),
        ErpServiceItem(
          id: 'srv_ayushman',
          code: 'PMJAY',
          nameEn: 'Ayushman Card',
          nameHi: 'आयुष्मान कार्ड',
          category: 'Government',
          defaultFeePaise: 6000,
          govtChallanPaise: 0,
        ),
        ErpServiceItem(
          id: 'srv_elec',
          code: 'BBPS-EL',
          nameEn: 'Electricity Bill',
          nameHi: 'बिजली बिल',
          category: 'Recharge',
          defaultFeePaise: 2000,
          govtChallanPaise: 0,
        ),
        ErpServiceItem(
          id: 'srv_csp',
          code: 'AEPS-CSP',
          nameEn: 'Bank CSP Withdrawal',
          nameHi: 'बैंक सीएसपी निकासी',
          category: 'Banking',
          defaultFeePaise: 1000,
          govtChallanPaise: 0,
        ),
        ErpServiceItem(
          id: 'srv_ins',
          code: 'INS-PREM',
          nameEn: 'Insurance Premium',
          nameHi: 'बीमा प्रीमियम',
          category: 'Insurance',
          defaultFeePaise: 10000,
          govtChallanPaise: 0,
        ),
        ErpServiceItem(
          id: 'srv_mob',
          code: 'MOB-RCH',
          nameEn: 'Mobile Recharge',
          nameHi: 'मोबाइल रिचार्ज',
          category: 'Recharge',
          defaultFeePaise: 1000,
          govtChallanPaise: 0,
        ),
        ErpServiceItem(
          id: 'srv_dth',
          code: 'DTH-RCH',
          nameEn: 'DTH Recharge',
          nameHi: 'डीटीएच रिचार्ज',
          category: 'Recharge',
          defaultFeePaise: 1000,
          govtChallanPaise: 0,
        ),
        ErpServiceItem(
          id: 'srv_passport',
          code: 'PSK-SRV',
          nameEn: 'Passport Service',
          nameHi: 'पासपोर्ट सेवा',
          category: 'Government',
          defaultFeePaise: 15000,
          govtChallanPaise: 0,
        ),
      ];

  static List<ErpBookmark> _defaultBookmarks() => const [
        ErpBookmark(
          id: 'bm_csc',
          name: 'Digital Seva Portal (CSC)',
          url: 'https://digitalseva.csc.gov.in/',
          category: 'CSC Core',
          isPinned: true,
        ),
        ErpBookmark(
          id: 'bm_myaadhaar',
          name: 'UIDAI myAadhaar Portal',
          url: 'https://myaadhaar.uidai.gov.in/',
          category: 'ID & Aadhaar',
          isPinned: true,
        ),
        ErpBookmark(
          id: 'bm_pan_nsdl',
          name: 'NSDL Protean PAN Services',
          url: 'https://www.onlineservices.nsdl.com/paam/endUserRegisterContact.html',
          category: 'PAN & Tax',
          isPinned: true,
        ),
        ErpBookmark(
          id: 'bm_pmjay',
          name: 'Ayushman Bharat (PMJAY)',
          url: 'https://beneficiary.nha.gov.in/',
          category: 'Health & Welfare',
          isPinned: true,
        ),
        ErpBookmark(
          id: 'bm_edistrict',
          name: 'e-District India / Services',
          url: 'https://services.india.gov.in/',
          category: 'Certificates',
          isPinned: false,
        ),
        ErpBookmark(
          id: 'bm_pmkisan',
          name: 'PM-KISAN Samman Nidhi',
          url: 'https://pmkisan.gov.in/',
          category: 'Farmer Schemes',
          isPinned: false,
        ),
        ErpBookmark(
          id: 'bm_parivahan',
          name: 'Parivahan Sewa (DL / RC)',
          url: 'https://parivahan.gov.in/',
          category: 'Transport',
          isPinned: false,
        ),
        ErpBookmark(
          id: 'bm_nfsa',
          name: 'NFSA Ration Card Portal',
          url: 'https://nfsa.gov.in/',
          category: 'Ration & Food',
          isPinned: false,
        ),
        ErpBookmark(
          id: 'bm_digilocker',
          name: 'DigiLocker Document Vault',
          url: 'https://www.digilocker.gov.in/',
          category: 'Certificates',
          isPinned: false,
        ),
        ErpBookmark(
          id: 'bm_epfo',
          name: 'EPFO Unified Member Portal',
          url: 'https://unifiedportal-mem.epfindia.gov.in/',
          category: 'PF & Banking',
          isPinned: false,
        ),
      ];
}
