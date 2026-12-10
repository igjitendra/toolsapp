import 'package:crypto/crypto.dart';

/// Pure-Dart domain models and integer-paise financial helpers for ProCscTools ERP.

enum WorkOrderStatus {
  queued,
  inProgress,
  submitted,
  portalHold,
  readyForPickup,
  delivered,
  cancelled,
}

enum KhataEntryType { debitDue, creditPaid }

enum CashEntryType { expense, manualIncome, walletTopup }

enum PaymentMode { cash, upi, card, bank, udhar }

enum ReceiptFormat { a4, thermal80, thermal58 }

/// Formats integer [paise] using Indian digit grouping (`₹1,25,000.50`) without
/// any floating-point arithmetic.
String formatInr(
  int paise, {
  bool compactWhole = false,
  bool showSign = false,
  String symbol = '₹',
}) {
  final neg = paise < 0;
  final abs = paise.abs();
  final rupees = abs ~/ 100;
  final pRem = abs % 100;

  final s = rupees.toString();
  final grouped = _groupIndianDigits(s);
  final dec = (compactWhole && pRem == 0)
      ? ''
      : '.${pRem.toString().padLeft(2, '0')}';

  final prefix = neg
      ? '-'
      : (showSign && paise > 0)
          ? '+'
          : '';
  return '$prefix$symbol$grouped$dec';
}

String _groupIndianDigits(String digits) {
  if (digits.length <= 3) return digits;
  final last3 = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.add(rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.add(rest);
  return '${parts.reversed.join(',')},$last3';
}

/// Exact integer conversion of UPI amount string (`150.50`) from [paise].
String paiseToDecimalString(int paise) {
  final abs = paise.abs();
  final r = abs ~/ 100;
  final p = abs % 100;
  final sign = paise < 0 ? '-' : '';
  return '$sign$r.${p.toString().padLeft(2, '0')}';
}

/// Strictly parses user rupee strings (`"150"`, `"1,250.5"`, `"₹49.99"`) into
/// integer paise without floating-point rounding drift.
int parseRupeesToPaise(String raw) {
  final cleaned = raw.replaceAll(RegExp(r'[^0-9.]'), '');
  if (cleaned.isEmpty) return 0;
  final parts = cleaned.split('.');
  final wholeStr = parts.first.isEmpty ? '0' : parts.first;
  final whole = int.tryParse(wholeStr) ?? 0;
  var frac = 0;
  if (parts.length > 1) {
    final f = parts[1].replaceAll(RegExp(r'[^0-9]'), '');
    if (f.length == 1) {
      frac = (int.tryParse(f) ?? 0) * 10;
    } else if (f.length >= 2) {
      frac = int.tryParse(f.substring(0, 2)) ?? 0;
    }
  }
  return whole * 100 + frac;
}

/// Half-up integer basis-points GST calculation (`18%` = `1800` bps).
int computeTaxPaise(int taxablePaise, int gstBps) {
  if (taxablePaise <= 0 || gstBps <= 0) return 0;
  return (taxablePaise * gstBps + 5000) ~/ 10000;
}

/// Exact CGST + SGST split ensuring `cgst + sgst == taxPaise`.
(int cgst, int sgst) splitCgstSgst(int taxPaise) {
  final cgst = taxPaise ~/ 2;
  return (cgst, taxPaise - cgst);
}

/// Masks 12-digit Aadhaar numbers cleanly as `XXXX-XXXX-1234` in notes/ID refs.
String maskAadhaarText(String input) {
  return input.replaceAllMapped(
    RegExp(r'\b(\d{4})[\s-]?(\d{4})[\s-]?(\d{4})\b'),
    (m) => 'XXXX-XXXX-${m.group(3)}',
  );
}

/// Format `YYYY-MM-DD` for [epochMs] in local time.
String erpDayKey(int epochMs) {
  final d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '${d.year}-$m-$day';
}

String erpShortDateTime(int epochMs) {
  final d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final day = d.day.toString().padLeft(2, '0');
  final mon = d.month.toString().padLeft(2, '0');
  final hh = d.hour.toString().padLeft(2, '0');
  final mm = d.minute.toString().padLeft(2, '0');
  return '$day/$mon/${d.year} $hh:$mm';
}

String erpShortDate(int epochMs) {
  final d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final day = d.day.toString().padLeft(2, '0');
  final mon = d.month.toString().padLeft(2, '0');
  return '$day/$mon/${d.year}';
}

String newErpId(String prefix, int counter) {
  final now = DateTime.now().microsecondsSinceEpoch;
  final raw = '$prefix-$now-$counter';
  final digest = md5.convert(raw.codeUnits).toString().substring(0, 10);
  return '${prefix}_$digest';
}

/// Status transition guard matching `docs/DOMAIN_RULES.md`.
bool isValidWorkTransition(WorkOrderStatus from, WorkOrderStatus to) {
  if (from == to) return true;
  return switch (from) {
    WorkOrderStatus.queued => to == WorkOrderStatus.inProgress ||
        to == WorkOrderStatus.submitted ||
        to == WorkOrderStatus.readyForPickup ||
        to == WorkOrderStatus.delivered ||
        to == WorkOrderStatus.cancelled,
    WorkOrderStatus.inProgress => to == WorkOrderStatus.submitted ||
        to == WorkOrderStatus.portalHold ||
        to == WorkOrderStatus.readyForPickup ||
        to == WorkOrderStatus.delivered ||
        to == WorkOrderStatus.cancelled,
    WorkOrderStatus.submitted => to == WorkOrderStatus.portalHold ||
        to == WorkOrderStatus.readyForPickup ||
        to == WorkOrderStatus.delivered ||
        to == WorkOrderStatus.cancelled,
    WorkOrderStatus.portalHold => to == WorkOrderStatus.submitted ||
        to == WorkOrderStatus.readyForPickup ||
        to == WorkOrderStatus.delivered ||
        to == WorkOrderStatus.cancelled,
    WorkOrderStatus.readyForPickup =>
      to == WorkOrderStatus.delivered || to == WorkOrderStatus.cancelled,
    WorkOrderStatus.delivered => to == WorkOrderStatus.readyForPickup,
    WorkOrderStatus.cancelled => to == WorkOrderStatus.queued,
  };
}

String workOrderStatusLabel(WorkOrderStatus s) => switch (s) {
      WorkOrderStatus.queued => 'Queued',
      WorkOrderStatus.inProgress => 'In Progress',
      WorkOrderStatus.submitted => 'Submitted',
      WorkOrderStatus.portalHold => 'Portal Hold',
      WorkOrderStatus.readyForPickup => 'Ready',
      WorkOrderStatus.delivered => 'Delivered',
      WorkOrderStatus.cancelled => 'Cancelled',
    };

String paymentModeLabel(PaymentMode m) => switch (m) {
      PaymentMode.cash => 'Cash',
      PaymentMode.upi => 'UPI',
      PaymentMode.card => 'Card',
      PaymentMode.bank => 'Bank',
      PaymentMode.udhar => 'Udhar',
    };

class ErpShopProfile {
  final String shopName;
  final String operatorName;
  final String cscId;
  final String phone;
  final String email;
  final String address;
  final String gstin;
  final String upiId;
  final String logoPath;
  final String qrCodePath;
  final String receiptFooter;

  const ErpShopProfile({
    this.shopName = 'Jan Seva Kendra / CSC',
    this.operatorName = '',
    this.cscId = '',
    this.phone = '',
    this.email = '',
    this.address = '',
    this.gstin = '',
    this.upiId = '',
    this.logoPath = '',
    this.qrCodePath = '',
    this.receiptFooter = 'Thank you for visiting! Please retain receipt for status check.',
  });

  ErpShopProfile copyWith({
    String? shopName,
    String? operatorName,
    String? cscId,
    String? phone,
    String? email,
    String? address,
    String? gstin,
    String? upiId,
    String? logoPath,
    String? qrCodePath,
    String? receiptFooter,
  }) =>
      ErpShopProfile(
        shopName: shopName ?? this.shopName,
        operatorName: operatorName ?? this.operatorName,
        cscId: cscId ?? this.cscId,
        phone: phone ?? this.phone,
        email: email ?? this.email,
        address: address ?? this.address,
        gstin: gstin ?? this.gstin,
        upiId: upiId ?? this.upiId,
        logoPath: logoPath ?? this.logoPath,
        qrCodePath: qrCodePath ?? this.qrCodePath,
        receiptFooter: receiptFooter ?? this.receiptFooter,
      );

  Map<String, Object?> toJson() => {
        'shopName': shopName,
        'operatorName': operatorName,
        'cscId': cscId,
        'phone': phone,
        'email': email,
        'address': address,
        'gstin': gstin,
        'upiId': upiId,
        'logoPath': logoPath,
        'qrCodePath': qrCodePath,
        'receiptFooter': receiptFooter,
      };

  static ErpShopProfile fromJson(Map<String, Object?> j) => ErpShopProfile(
        shopName: (j['shopName'] as String?) ?? 'Jan Seva Kendra / CSC',
        operatorName: (j['operatorName'] as String?) ?? '',
        cscId: (j['cscId'] as String?) ?? '',
        phone: (j['phone'] as String?) ?? '',
        email: (j['email'] as String?) ?? '',
        address: (j['address'] as String?) ?? '',
        gstin: (j['gstin'] as String?) ?? '',
        upiId: (j['upiId'] as String?) ?? '',
        logoPath: (j['logoPath'] as String?) ?? '',
        qrCodePath: (j['qrCodePath'] as String?) ?? '',
        receiptFooter: (j['receiptFooter'] as String?) ??
            'Thank you for visiting! Please retain receipt for status check.',
      );
}

class ErpInvoiceSettings {
  final String primaryColorHex;
  final bool showBorder;
  final int borderWidth;
  final int borderRadius;
  final String headerBgHex;
  final int fontSize;
  final int templateId;

  const ErpInvoiceSettings({
    this.primaryColorHex = '#AB183D',
    this.showBorder = true,
    this.borderWidth = 2,
    this.borderRadius = 12,
    this.headerBgHex = '#F8FAFC',
    this.fontSize = 14,
    this.templateId = 1,
  });

  factory ErpInvoiceSettings.preset(int id) => switch (id) {
        2 => const ErpInvoiceSettings(
            primaryColorHex: '#059669',
            showBorder: false,
            borderWidth: 2,
            borderRadius: 8,
            headerBgHex: '#ECFDF5',
            fontSize: 14,
            templateId: 2,
          ),
        3 => const ErpInvoiceSettings(
            primaryColorHex: '#7C3AED',
            showBorder: true,
            borderWidth: 2,
            borderRadius: 16,
            headerBgHex: '#FAF5FF',
            fontSize: 14,
            templateId: 3,
          ),
        4 => const ErpInvoiceSettings(
            primaryColorHex: '#EA580C',
            showBorder: true,
            borderWidth: 3,
            borderRadius: 4,
            headerBgHex: '#FFF7ED',
            fontSize: 14,
            templateId: 4,
          ),
        _ => const ErpInvoiceSettings(
            primaryColorHex: '#AB183D',
            showBorder: true,
            borderWidth: 2,
            borderRadius: 12,
            headerBgHex: '#F8FAFC',
            fontSize: 14,
            templateId: 1,
          ),
      };

  ErpInvoiceSettings copyWith({
    String? primaryColorHex,
    bool? showBorder,
    int? borderWidth,
    int? borderRadius,
    String? headerBgHex,
    int? fontSize,
    int? templateId,
  }) =>
      ErpInvoiceSettings(
        primaryColorHex: primaryColorHex ?? this.primaryColorHex,
        showBorder: showBorder ?? this.showBorder,
        borderWidth: borderWidth ?? this.borderWidth,
        borderRadius: borderRadius ?? this.borderRadius,
        headerBgHex: headerBgHex ?? this.headerBgHex,
        fontSize: fontSize ?? this.fontSize,
        templateId: templateId ?? this.templateId,
      );

  Map<String, Object?> toJson() => {
        'primaryColorHex': primaryColorHex,
        'showBorder': showBorder,
        'borderWidth': borderWidth,
        'borderRadius': borderRadius,
        'headerBgHex': headerBgHex,
        'fontSize': fontSize,
        'templateId': templateId,
      };

  static ErpInvoiceSettings fromJson(Map<String, Object?> j) => ErpInvoiceSettings(
        primaryColorHex: (j['primaryColorHex'] as String?) ?? '#AB183D',
        showBorder: (j['showBorder'] as bool?) ?? true,
        borderWidth: ((j['borderWidth'] as num?)?.toInt() ?? 2).clamp(1, 4).toInt(),
        borderRadius: ((j['borderRadius'] as num?)?.toInt() ?? 12).clamp(0, 16).toInt(),
        headerBgHex: (j['headerBgHex'] as String?) ?? '#F8FAFC',
        fontSize: ((j['fontSize'] as num?)?.toInt() ?? 14).clamp(12, 18).toInt(),
        templateId: ((j['templateId'] as num?)?.toInt() ?? 1).clamp(1, 4).toInt(),
      );
}

class ErpGoogleSheetConfig {
  final String webAppUrl;
  final bool autoSync;
  final bool isConnected;
  final int? lastSyncedAt;

  const ErpGoogleSheetConfig({
    this.webAppUrl = '',
    this.autoSync = false,
    this.isConnected = false,
    this.lastSyncedAt,
  });

  ErpGoogleSheetConfig copyWith({
    String? webAppUrl,
    bool? autoSync,
    bool? isConnected,
    int? lastSyncedAt,
  }) =>
      ErpGoogleSheetConfig(
        webAppUrl: webAppUrl ?? this.webAppUrl,
        autoSync: autoSync ?? this.autoSync,
        isConnected: isConnected ?? this.isConnected,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      );

  Map<String, Object?> toJson() => {
        'webAppUrl': webAppUrl,
        'autoSync': autoSync,
        'isConnected': isConnected,
        'lastSyncedAt': lastSyncedAt,
      };

  static ErpGoogleSheetConfig fromJson(Map<String, Object?> j) => ErpGoogleSheetConfig(
        webAppUrl: (j['webAppUrl'] as String?) ?? '',
        autoSync: (j['autoSync'] as bool?) ?? false,
        isConnected: (j['isConnected'] as bool?) ?? false,
        lastSyncedAt: (j['lastSyncedAt'] as num?)?.toInt(),
      );
}

class ErpCustomer {
  final String id;
  final String name;
  final String phone;
  final String villageWard;
  final String maskedIdRef;
  final int balancePaise;
  final bool isArchived;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;

  const ErpCustomer({
    required this.id,
    required this.name,
    required this.phone,
    this.villageWard = '',
    this.maskedIdRef = '',
    this.balancePaise = 0,
    this.isArchived = false,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  ErpCustomer copyWith({
    String? name,
    String? phone,
    String? villageWard,
    String? maskedIdRef,
    int? balancePaise,
    bool? isArchived,
    int? updatedAt,
    int? deletedAt,
    bool clearDeletedAt = false,
  }) =>
      ErpCustomer(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        villageWard: villageWard ?? this.villageWard,
        maskedIdRef: maskedIdRef ?? this.maskedIdRef,
        balancePaise: balancePaise ?? this.balancePaise,
        isArchived: isArchived ?? this.isArchived,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'villageWard': villageWard,
        'maskedIdRef': maskedIdRef,
        'balancePaise': balancePaise,
        'isArchived': isArchived,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'deletedAt': deletedAt,
      };

  static ErpCustomer fromJson(Map<String, Object?> j) => ErpCustomer(
        id: j['id'] as String,
        name: (j['name'] as String?) ?? '',
        phone: (j['phone'] as String?) ?? '',
        villageWard: (j['villageWard'] as String?) ?? '',
        maskedIdRef: (j['maskedIdRef'] as String?) ?? '',
        balancePaise: (j['balancePaise'] as num?)?.toInt() ?? 0,
        isArchived: (j['isArchived'] as bool?) ?? false,
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
        updatedAt: (j['updatedAt'] as num?)?.toInt() ?? 0,
        deletedAt: (j['deletedAt'] as num?)?.toInt(),
      );
}

const List<String> kErpServiceCategories = [
  'Government',
  'Banking',
  'Insurance',
  'Recharge',
  'Other',
];

class ErpServiceItem {
  final String id;
  final String code;
  final String nameEn;
  final String nameHi;
  final String category;
  final int defaultFeePaise;
  final int govtChallanPaise;
  final int gstBps;
  final bool isActive;

  const ErpServiceItem({
    required this.id,
    required this.code,
    required this.nameEn,
    this.nameHi = '',
    this.category = 'Government',
    required this.defaultFeePaise,
    this.govtChallanPaise = 0,
    this.gstBps = 0,
    this.isActive = true,
  });

  int get totalChargePaise => defaultFeePaise + govtChallanPaise;

  ErpServiceItem copyWith({
    String? code,
    String? nameEn,
    String? nameHi,
    String? category,
    int? defaultFeePaise,
    int? govtChallanPaise,
    int? gstBps,
    bool? isActive,
  }) =>
      ErpServiceItem(
        id: id,
        code: code ?? this.code,
        nameEn: nameEn ?? this.nameEn,
        nameHi: nameHi ?? this.nameHi,
        category: category ?? this.category,
        defaultFeePaise: defaultFeePaise ?? this.defaultFeePaise,
        govtChallanPaise: govtChallanPaise ?? this.govtChallanPaise,
        gstBps: gstBps ?? this.gstBps,
        isActive: isActive ?? this.isActive,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'code': code,
        'nameEn': nameEn,
        'nameHi': nameHi,
        'category': category,
        'defaultFeePaise': defaultFeePaise,
        'govtChallanPaise': govtChallanPaise,
        'gstBps': gstBps,
        'isActive': isActive,
      };

  static ErpServiceItem fromJson(Map<String, Object?> j) => ErpServiceItem(
        id: j['id'] as String,
        code: (j['code'] as String?) ?? '',
        nameEn: (j['nameEn'] as String?) ?? '',
        nameHi: (j['nameHi'] as String?) ?? '',
        category: (j['category'] as String?)?.isNotEmpty == true
            ? (j['category'] as String)
            : 'Government',
        defaultFeePaise: (j['defaultFeePaise'] as num?)?.toInt() ?? 0,
        govtChallanPaise: (j['govtChallanPaise'] as num?)?.toInt() ?? 0,
        gstBps: (j['gstBps'] as num?)?.toInt() ?? 0,
        isActive: (j['isActive'] as bool?) ?? true,
      );
}

class ErpWorkOrder {
  final String id;
  final String tokenNumber;
  final String tokenDate;
  final String? customerId;
  final String customerName;
  final String customerPhone;
  final String? serviceId;
  final String title;
  final String portalRefNo;
  final WorkOrderStatus status;
  final int feePaise;
  final int govtCostPaise;
  final int paidPaise;
  final PaymentMode paymentMode;
  final int? dueAt;
  final String notes;
  final List<String> attachedFiles;
  final String? invoiceId;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;

  const ErpWorkOrder({
    required this.id,
    required this.tokenNumber,
    required this.tokenDate,
    this.customerId,
    required this.customerName,
    this.customerPhone = '',
    this.serviceId,
    required this.title,
    this.portalRefNo = '',
    this.status = WorkOrderStatus.queued,
    required this.feePaise,
    this.govtCostPaise = 0,
    this.paidPaise = 0,
    this.paymentMode = PaymentMode.cash,
    this.dueAt,
    this.notes = '',
    this.attachedFiles = const [],
    this.invoiceId,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  int get totalBillPaise => feePaise + govtCostPaise;
  int get duePaise => (totalBillPaise - paidPaise) < 0 ? 0 : (totalBillPaise - paidPaise);
  bool get isTerminal =>
      status == WorkOrderStatus.delivered || status == WorkOrderStatus.cancelled;

  ErpWorkOrder copyWith({
    String? customerId,
    String? customerName,
    String? customerPhone,
    String? serviceId,
    String? title,
    String? portalRefNo,
    WorkOrderStatus? status,
    int? feePaise,
    int? govtCostPaise,
    int? paidPaise,
    PaymentMode? paymentMode,
    int? dueAt,
    bool clearDueAt = false,
    String? notes,
    List<String>? attachedFiles,
    String? invoiceId,
    int? updatedAt,
    int? deletedAt,
  }) =>
      ErpWorkOrder(
        id: id,
        tokenNumber: tokenNumber,
        tokenDate: tokenDate,
        customerId: customerId ?? this.customerId,
        customerName: customerName ?? this.customerName,
        customerPhone: customerPhone ?? this.customerPhone,
        serviceId: serviceId ?? this.serviceId,
        title: title ?? this.title,
        portalRefNo: portalRefNo ?? this.portalRefNo,
        status: status ?? this.status,
        feePaise: feePaise ?? this.feePaise,
        govtCostPaise: govtCostPaise ?? this.govtCostPaise,
        paidPaise: paidPaise ?? this.paidPaise,
        paymentMode: paymentMode ?? this.paymentMode,
        dueAt: clearDueAt ? null : (dueAt ?? this.dueAt),
        notes: notes ?? this.notes,
        attachedFiles: attachedFiles ?? this.attachedFiles,
        invoiceId: invoiceId ?? this.invoiceId,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt ?? this.deletedAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'tokenNumber': tokenNumber,
        'tokenDate': tokenDate,
        'customerId': customerId,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'serviceId': serviceId,
        'title': title,
        'portalRefNo': portalRefNo,
        'status': status.name,
        'feePaise': feePaise,
        'govtCostPaise': govtCostPaise,
        'paidPaise': paidPaise,
        'paymentMode': paymentMode.name,
        'dueAt': dueAt,
        'notes': notes,
        'attachedFiles': attachedFiles,
        'invoiceId': invoiceId,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'deletedAt': deletedAt,
      };

  static ErpWorkOrder fromJson(Map<String, Object?> j) => ErpWorkOrder(
        id: j['id'] as String,
        tokenNumber: (j['tokenNumber'] as String?) ?? 'T-001',
        tokenDate: (j['tokenDate'] as String?) ?? erpDayKey(0),
        customerId: j['customerId'] as String?,
        customerName: (j['customerName'] as String?) ?? 'Walk-in',
        customerPhone: (j['customerPhone'] as String?) ?? '',
        serviceId: j['serviceId'] as String?,
        title: (j['title'] as String?) ?? '',
        portalRefNo: (j['portalRefNo'] as String?) ?? '',
        status: WorkOrderStatus.values.firstWhere(
          (e) => e.name == j['status'],
          orElse: () => WorkOrderStatus.queued,
        ),
        feePaise: (j['feePaise'] as num?)?.toInt() ?? 0,
        govtCostPaise: (j['govtCostPaise'] as num?)?.toInt() ?? 0,
        paidPaise: (j['paidPaise'] as num?)?.toInt() ?? 0,
        paymentMode: PaymentMode.values.firstWhere(
          (e) => e.name == j['paymentMode'],
          orElse: () => PaymentMode.cash,
        ),
        dueAt: (j['dueAt'] as num?)?.toInt(),
        notes: (j['notes'] as String?) ?? '',
        attachedFiles: ((j['attachedFiles'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        invoiceId: j['invoiceId'] as String?,
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
        updatedAt: (j['updatedAt'] as num?)?.toInt() ?? 0,
        deletedAt: (j['deletedAt'] as num?)?.toInt(),
      );
}

class ErpKhataEntry {
  final String id;
  final String customerId;
  final String? workOrderId;
  final String? invoiceId;
  final KhataEntryType entryType;
  final int amountPaise;
  final PaymentMode paymentMode;
  final String note;
  final int entryAt;
  final int? deletedAt;

  const ErpKhataEntry({
    required this.id,
    required this.customerId,
    this.workOrderId,
    this.invoiceId,
    required this.entryType,
    required this.amountPaise,
    this.paymentMode = PaymentMode.cash,
    this.note = '',
    required this.entryAt,
    this.deletedAt,
  });

  ErpKhataEntry copyWith({int? deletedAt}) => ErpKhataEntry(
        id: id,
        customerId: customerId,
        workOrderId: workOrderId,
        invoiceId: invoiceId,
        entryType: entryType,
        amountPaise: amountPaise,
        paymentMode: paymentMode,
        note: note,
        entryAt: entryAt,
        deletedAt: deletedAt ?? this.deletedAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'customerId': customerId,
        'workOrderId': workOrderId,
        'invoiceId': invoiceId,
        'entryType': entryType.name,
        'amountPaise': amountPaise,
        'paymentMode': paymentMode.name,
        'note': note,
        'entryAt': entryAt,
        'deletedAt': deletedAt,
      };

  static ErpKhataEntry fromJson(Map<String, Object?> j) => ErpKhataEntry(
        id: j['id'] as String,
        customerId: j['customerId'] as String,
        workOrderId: j['workOrderId'] as String?,
        invoiceId: j['invoiceId'] as String?,
        entryType: KhataEntryType.values.firstWhere(
          (e) => e.name == j['entryType'],
          orElse: () => KhataEntryType.debitDue,
        ),
        amountPaise: (j['amountPaise'] as num?)?.toInt() ?? 0,
        paymentMode: PaymentMode.values.firstWhere(
          (e) => e.name == j['paymentMode'],
          orElse: () => PaymentMode.cash,
        ),
        note: (j['note'] as String?) ?? '',
        entryAt: (j['entryAt'] as num?)?.toInt() ?? 0,
        deletedAt: (j['deletedAt'] as num?)?.toInt(),
      );
}

class ErpInvoiceItem {
  final String id;
  final String label;
  final int qty;
  final int unitPricePaise;
  final int govtChallanPaise;
  final int gstBps;

  const ErpInvoiceItem({
    required this.id,
    required this.label,
    this.qty = 1,
    required this.unitPricePaise,
    this.govtChallanPaise = 0,
    this.gstBps = 0,
  });

  int get lineServicePaise => qty * unitPricePaise;
  int get lineGovtPaise => qty * govtChallanPaise;
  int get lineSubtotalPaise => lineServicePaise + lineGovtPaise;
  int get lineTaxPaise => computeTaxPaise(lineServicePaise, gstBps);
  int get lineTotalPaise => lineSubtotalPaise + lineTaxPaise;

  Map<String, Object?> toJson() => {
        'id': id,
        'label': label,
        'qty': qty,
        'unitPricePaise': unitPricePaise,
        'govtChallanPaise': govtChallanPaise,
        'gstBps': gstBps,
      };

  static ErpInvoiceItem fromJson(Map<String, Object?> j) => ErpInvoiceItem(
        id: (j['id'] as String?) ?? '',
        label: (j['label'] as String?) ?? '',
        qty: (j['qty'] as num?)?.toInt() ?? 1,
        unitPricePaise: (j['unitPricePaise'] as num?)?.toInt() ?? 0,
        govtChallanPaise: (j['govtChallanPaise'] as num?)?.toInt() ?? 0,
        gstBps: (j['gstBps'] as num?)?.toInt() ?? 0,
      );
}

class ErpInvoice {
  final String id;
  final String receiptNo;
  final String? customerId;
  final String customerName;
  final String customerPhone;
  final String? workOrderId;
  final List<ErpInvoiceItem> items;
  final int subtotalPaise;
  final int discountBps;
  final int discountPaise;
  final int gstBps;
  final int taxPaise;
  final int totalPaise;
  final int initialPaidPaise;
  final int paidPaise;
  final int duePaise;
  final PaymentMode paymentMode;
  final String? pdfPath;
  final int issuedAt;
  final int? deletedAt;

  const ErpInvoice({
    required this.id,
    required this.receiptNo,
    this.customerId,
    required this.customerName,
    this.customerPhone = '',
    this.workOrderId,
    required this.items,
    required this.subtotalPaise,
    this.discountBps = 0,
    this.discountPaise = 0,
    this.gstBps = 0,
    this.taxPaise = 0,
    required this.totalPaise,
    int? initialPaidPaise,
    required this.paidPaise,
    required this.duePaise,
    this.paymentMode = PaymentMode.cash,
    this.pdfPath,
    required this.issuedAt,
    this.deletedAt,
  }) : initialPaidPaise = initialPaidPaise ?? paidPaise;

  ErpInvoice copyWith({String? pdfPath, int? deletedAt}) => ErpInvoice(
        id: id,
        receiptNo: receiptNo,
        customerId: customerId,
        customerName: customerName,
        customerPhone: customerPhone,
        workOrderId: workOrderId,
        items: items,
        subtotalPaise: subtotalPaise,
        discountBps: discountBps,
        discountPaise: discountPaise,
        gstBps: gstBps,
        taxPaise: taxPaise,
        totalPaise: totalPaise,
        initialPaidPaise: initialPaidPaise,
        paidPaise: paidPaise,
        duePaise: duePaise,
        paymentMode: paymentMode,
        pdfPath: pdfPath ?? this.pdfPath,
        issuedAt: issuedAt,
        deletedAt: deletedAt ?? this.deletedAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'receiptNo': receiptNo,
        'customerId': customerId,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'workOrderId': workOrderId,
        'items': items.map((e) => e.toJson()).toList(),
        'subtotalPaise': subtotalPaise,
        'discountBps': discountBps,
        'discountPaise': discountPaise,
        'gstBps': gstBps,
        'taxPaise': taxPaise,
        'totalPaise': totalPaise,
        'initialPaidPaise': initialPaidPaise,
        'paidPaise': paidPaise,
        'duePaise': duePaise,
        'paymentMode': paymentMode.name,
        'pdfPath': pdfPath,
        'issuedAt': issuedAt,
        'deletedAt': deletedAt,
      };

  static ErpInvoice fromJson(Map<String, Object?> j) {
    final paid = (j['paidPaise'] as num?)?.toInt() ?? 0;
    return ErpInvoice(
      id: j['id'] as String,
      receiptNo: (j['receiptNo'] as String?) ?? '',
      customerId: j['customerId'] as String?,
      customerName: (j['customerName'] as String?) ?? 'Walk-in',
      customerPhone: (j['customerPhone'] as String?) ?? '',
      workOrderId: j['workOrderId'] as String?,
      items: ((j['items'] as List?) ?? const [])
          .map((e) => ErpInvoiceItem.fromJson((e as Map).cast<String, Object?>()))
          .toList(),
      subtotalPaise: (j['subtotalPaise'] as num?)?.toInt() ?? 0,
      discountBps: (j['discountBps'] as num?)?.toInt() ?? 0,
      discountPaise: (j['discountPaise'] as num?)?.toInt() ?? 0,
      gstBps: (j['gstBps'] as num?)?.toInt() ?? 0,
      taxPaise: (j['taxPaise'] as num?)?.toInt() ?? 0,
      totalPaise: (j['totalPaise'] as num?)?.toInt() ?? 0,
      initialPaidPaise: (j['initialPaidPaise'] as num?)?.toInt() ?? paid,
      paidPaise: paid,
      duePaise: (j['duePaise'] as num?)?.toInt() ?? 0,
      paymentMode: PaymentMode.values.firstWhere(
        (e) => e.name == j['paymentMode'],
        orElse: () => PaymentMode.cash,
      ),
      pdfPath: j['pdfPath'] as String?,
      issuedAt: (j['issuedAt'] as num?)?.toInt() ?? 0,
      deletedAt: (j['deletedAt'] as num?)?.toInt(),
    );
  }
}

class ErpCashEntry {
  final String id;
  final CashEntryType entryType;
  final String category;
  final String title;
  final int amountPaise;
  final PaymentMode paymentMode;
  final String note;
  final int entryAt;
  final int? deletedAt;

  const ErpCashEntry({
    required this.id,
    required this.entryType,
    required this.category,
    required this.title,
    required this.amountPaise,
    this.paymentMode = PaymentMode.cash,
    this.note = '',
    required this.entryAt,
    this.deletedAt,
  });

  ErpCashEntry copyWith({int? deletedAt}) => ErpCashEntry(
        id: id,
        entryType: entryType,
        category: category,
        title: title,
        amountPaise: amountPaise,
        paymentMode: paymentMode,
        note: note,
        entryAt: entryAt,
        deletedAt: deletedAt ?? this.deletedAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'entryType': entryType.name,
        'category': category,
        'title': title,
        'amountPaise': amountPaise,
        'paymentMode': paymentMode.name,
        'note': note,
        'entryAt': entryAt,
        'deletedAt': deletedAt,
      };

  static ErpCashEntry fromJson(Map<String, Object?> j) => ErpCashEntry(
        id: j['id'] as String,
        entryType: CashEntryType.values.firstWhere(
          (e) => e.name == j['entryType'],
          orElse: () => CashEntryType.expense,
        ),
        category: (j['category'] as String?) ?? 'Shop',
        title: (j['title'] as String?) ?? '',
        amountPaise: (j['amountPaise'] as num?)?.toInt() ?? 0,
        paymentMode: PaymentMode.values.firstWhere(
          (e) => e.name == j['paymentMode'],
          orElse: () => PaymentMode.cash,
        ),
        note: (j['note'] as String?) ?? '',
        entryAt: (j['entryAt'] as num?)?.toInt() ?? 0,
        deletedAt: (j['deletedAt'] as num?)?.toInt(),
      );
}

class ErpReminder {
  final String id;
  final String? customerId;
  final String? workOrderId;
  final String title;
  final String note;
  final int remindAt;
  final bool isDone;
  final int createdAt;

  const ErpReminder({
    required this.id,
    this.customerId,
    this.workOrderId,
    required this.title,
    this.note = '',
    required this.remindAt,
    this.isDone = false,
    required this.createdAt,
  });

  ErpReminder copyWith({bool? isDone}) => ErpReminder(
        id: id,
        customerId: customerId,
        workOrderId: workOrderId,
        title: title,
        note: note,
        remindAt: remindAt,
        isDone: isDone ?? this.isDone,
        createdAt: createdAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'customerId': customerId,
        'workOrderId': workOrderId,
        'title': title,
        'note': note,
        'remindAt': remindAt,
        'isDone': isDone,
        'createdAt': createdAt,
      };

  static ErpReminder fromJson(Map<String, Object?> j) => ErpReminder(
        id: j['id'] as String,
        customerId: j['customerId'] as String?,
        workOrderId: j['workOrderId'] as String?,
        title: (j['title'] as String?) ?? '',
        note: (j['note'] as String?) ?? '',
        remindAt: (j['remindAt'] as num?)?.toInt() ?? 0,
        isDone: (j['isDone'] as bool?) ?? false,
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
      );
}

class ErpBookmark {
  final String id;
  final String name;
  final String url;
  final String category;
  final bool isPinned;

  const ErpBookmark({
    required this.id,
    required this.name,
    required this.url,
    required this.category,
    this.isPinned = false,
  });

  ErpBookmark copyWith({bool? isPinned}) => ErpBookmark(
        id: id,
        name: name,
        url: url,
        category: category,
        isPinned: isPinned ?? this.isPinned,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'category': category,
        'isPinned': isPinned,
      };

  static ErpBookmark fromJson(Map<String, Object?> j) => ErpBookmark(
        id: j['id'] as String,
        name: (j['name'] as String?) ?? '',
        url: (j['url'] as String?) ?? '',
        category: (j['category'] as String?) ?? 'Govt',
        isPinned: (j['isPinned'] as bool?) ?? false,
      );
}

class ErpDailySummary {
  final String dayKey;
  final int ordersCount;
  final int activeQueueCount;
  final int readyCount;
  final int deliveredCount;
  final int serviceRevenuePaise;
  final int govtChallanPaise;
  final int collectedPaise;
  final int expensePaise;
  final int manualIncomePaise;
  final int walletTopupPaise;
  final int netCashPaise;
  final int totalOutstandingUdharPaise;
  final int pendingRemindersCount;

  const ErpDailySummary({
    required this.dayKey,
    required this.ordersCount,
    required this.activeQueueCount,
    required this.readyCount,
    required this.deliveredCount,
    required this.serviceRevenuePaise,
    required this.govtChallanPaise,
    required this.collectedPaise,
    required this.expensePaise,
    required this.manualIncomePaise,
    required this.walletTopupPaise,
    required this.netCashPaise,
    required this.totalOutstandingUdharPaise,
    required this.pendingRemindersCount,
  });
}

class ErpServiceUsageStat {
  final String label;
  final int count;
  final int revenuePaise;

  const ErpServiceUsageStat({
    required this.label,
    required this.count,
    required this.revenuePaise,
  });
}

class ErpDailyIncomePoint {
  final String dayKey;
  final int billsCount;
  final int billedPaise;
  final int collectedPaise;

  const ErpDailyIncomePoint({
    required this.dayKey,
    required this.billsCount,
    required this.billedPaise,
    required this.collectedPaise,
  });
}

class ErpPeriodReport {
  final int startMs;
  final int endMs;
  final int billsCount;
  final int totalBilledPaise;
  final int totalCollectedPaise;
  final int totalDuePaise;
  final int discountPaise;
  final int taxPaise;
  final int cashPaise;
  final int upiPaise;
  final int cardPaise;
  final int bankPaise;
  final int udharPaise;
  final int expensePaise;
  final int manualIncomePaise;
  final int walletTopupPaise;
  final int netCashPaise;
  final List<ErpServiceUsageStat> topServices;
  final List<ErpDailyIncomePoint> dailyPoints;

  const ErpPeriodReport({
    required this.startMs,
    required this.endMs,
    required this.billsCount,
    required this.totalBilledPaise,
    required this.totalCollectedPaise,
    required this.totalDuePaise,
    required this.discountPaise,
    required this.taxPaise,
    required this.cashPaise,
    required this.upiPaise,
    this.cardPaise = 0,
    required this.bankPaise,
    required this.udharPaise,
    required this.expensePaise,
    required this.manualIncomePaise,
    required this.walletTopupPaise,
    required this.netCashPaise,
    required this.topServices,
    this.dailyPoints = const [],
  });
}

/// Pure integer-paise CSC POS billing breakdown matching:
/// `discount = subtotal * (discountBps / 10000)`
/// `afterDiscount = subtotal - discount`
/// `gst = afterDiscount * (gstBps / 10000)`
/// `grandTotal = afterDiscount + gst`
class ErpBillBreakdown {
  final int subtotalPaise;
  final int discountPaise;
  final int afterDiscountPaise;
  final int gstPaise;
  final int totalPaise;

  const ErpBillBreakdown({
    required this.subtotalPaise,
    required this.discountPaise,
    required this.afterDiscountPaise,
    required this.gstPaise,
    required this.totalPaise,
  });
}

ErpBillBreakdown computeCscBillBreakdown({
  required List<ErpInvoiceItem> items,
  int discountBps = 0,
  int? discountPaiseOverride,
  int gstBps = 0,
}) {
  var subtotal = 0;
  for (final it in items) {
    subtotal += it.lineSubtotalPaise;
  }
  final disc = discountPaiseOverride != null
      ? discountPaiseOverride.clamp(0, subtotal).toInt()
      : computeTaxPaise(subtotal, discountBps.clamp(0, 10000).toInt()).clamp(0, subtotal).toInt();
  final afterDisc = subtotal - disc;
  final gst = computeTaxPaise(afterDisc, gstBps.clamp(0, 10000).toInt());
  return ErpBillBreakdown(
    subtotalPaise: subtotal,
    discountPaise: disc,
    afterDiscountPaise: afterDisc,
    gstPaise: gst,
    totalPaise: afterDisc + gst,
  );
}

String formatErpBillText(ErpInvoice inv, ErpShopProfile profile) {
  final b = StringBuffer()
    ..writeln('*${profile.shopName}*');
  if (profile.cscId.trim().isNotEmpty) b.writeln('CSC ID: ${profile.cscId.trim()}');
  if (profile.phone.trim().isNotEmpty) b.writeln('Phone: ${profile.phone.trim()}');
  b
    ..writeln('Bill No: *${inv.receiptNo}*')
    ..writeln('Date: ${erpShortDateTime(inv.issuedAt)}')
    ..writeln('Customer: ${inv.customerName}${inv.customerPhone.isNotEmpty ? ' (${inv.customerPhone})' : ''}')
    ..writeln('---');
  for (final it in inv.items) {
    b.writeln('• ${it.label} × ${it.qty} = ${formatInr(it.lineSubtotalPaise, compactWhole: true)}');
  }
  b
    ..writeln('---')
    ..writeln('Subtotal: ${formatInr(inv.subtotalPaise, compactWhole: true)}');
  if (inv.discountPaise > 0) {
    b.writeln('Discount: -${formatInr(inv.discountPaise, compactWhole: true)}');
  }
  if (inv.taxPaise > 0) {
    b.writeln('GST: +${formatInr(inv.taxPaise, compactWhole: true)}');
  }
  b
    ..writeln('Grand Total: *${formatInr(inv.totalPaise, compactWhole: true)}*')
    ..writeln('Payment Mode: ${paymentModeLabel(inv.paymentMode)}')
    ..writeln('Paid: ${formatInr(inv.paidPaise, compactWhole: true)}');
  if (inv.duePaise > 0) {
    b.writeln('Balance Due: *${formatInr(inv.duePaise, compactWhole: true)}*');
  }
  b.writeln('Generated by Pro CSC Tools');
  return b.toString();
}
