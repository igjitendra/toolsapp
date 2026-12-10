import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';
import 'erp_sheets.dart';

// ── 1. Shop / Center Profile View (Logo <= 2MB, QR <= 2MB, 10-digit Mobile) ─

class ErpProfileView extends StatefulWidget {
  final AppState appState;
  const ErpProfileView({super.key, required this.appState});

  @override
  State<ErpProfileView> createState() => _ErpProfileViewState();
}

class _ErpProfileViewState extends State<ErpProfileView> {
  late final TextEditingController _centerCtrl;
  late final TextEditingController _vleCtrl;
  late final TextEditingController _cscCtrl;
  late final TextEditingController _mobileCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _addrCtrl;
  late final TextEditingController _upiCtrl;
  late final TextEditingController _gstCtrl;
  late final TextEditingController _footerCtrl;
  late String _logoPath;
  late String _qrPath;

  @override
  void initState() {
    super.initState();
    final p0 = widget.appState.erp.profile;
    _centerCtrl = TextEditingController(text: p0.shopName);
    _vleCtrl = TextEditingController(text: p0.operatorName);
    _cscCtrl = TextEditingController(text: p0.cscId);
    _mobileCtrl = TextEditingController(text: p0.phone);
    _emailCtrl = TextEditingController(text: p0.email);
    _addrCtrl = TextEditingController(text: p0.address);
    _upiCtrl = TextEditingController(text: p0.upiId);
    _gstCtrl = TextEditingController(text: p0.gstin);
    _footerCtrl = TextEditingController(text: p0.receiptFooter);
    _logoPath = p0.logoPath;
    _qrPath = p0.qrCodePath;
  }

  @override
  void dispose() {
    _centerCtrl.dispose();
    _vleCtrl.dispose();
    _cscCtrl.dispose();
    _mobileCtrl.dispose();
    _emailCtrl.dispose();
    _addrCtrl.dispose();
    _upiCtrl.dispose();
    _gstCtrl.dispose();
    _footerCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage({required bool isQr}) async {
    try {
      final picked = await PlatformFiles.pickImages(multi: false);
      if (picked.isEmpty) return;
      final item = picked.first;
      final src = File(item.path);
      if (!src.existsSync()) return;
      final sizeBytes = src.lengthSync();
      if (sizeBytes > 2 * 1024 * 1024) {
        if (mounted) {
          showErpToast(context, 'Image exceeds 2 MB limit. Choose a smaller image.', isError: true);
        }
        return;
      }
      final mediaDir = Directory(p.join(widget.appState.storage.baseDir.path, 'erp', 'media'));
      if (!mediaDir.existsSync()) mediaDir.createSync(recursive: true);
      final ext = p.extension(src.path).isNotEmpty ? p.extension(src.path) : '.png';
      final dest = File(p.join(mediaDir.path, isQr ? 'shop_qr$ext' : 'shop_logo$ext'));
      await src.copy(dest.path);
      setState(() {
        if (isQr) {
          _qrPath = dest.path;
        } else {
          _logoPath = dest.path;
        }
      });
      if (mounted) showErpToast(context, isQr ? 'UPI QR image updated' : 'Center logo updated');
    } catch (e) {
      if (mounted) showErpToast(context, 'Could not pick image: $e', isError: true);
    }
  }

  void _save() {
    final center = _centerCtrl.text.trim();
    final vle = _vleCtrl.text.trim();
    final cscId = _cscCtrl.text.trim();
    final mobileDigits = _mobileCtrl.text.replaceAll(RegExp(r'\D'), '');
    final addr = _addrCtrl.text.trim();

    if (center.isEmpty || vle.isEmpty || cscId.isEmpty || addr.isEmpty) {
      showErpToast(context, 'Center Name, VLE Name, CSC ID & Address are required.', isError: true);
      return;
    }
    if (mobileDigits.length != 10) {
      showErpToast(context, 'Enter a valid 10-digit mobile number.', isError: true);
      return;
    }

    widget.appState.erp.saveShopProfile(
      ErpShopProfile(
        shopName: center,
        operatorName: vle,
        cscId: cscId,
        phone: mobileDigits,
        email: _emailCtrl.text.trim(),
        address: addr,
        upiId: _upiCtrl.text.trim(),
        gstin: _gstCtrl.text.trim(),
        logoPath: _logoPath,
        qrCodePath: _qrPath,
        receiptFooter: _footerCtrl.text.trim(),
      ),
    );
    showErpToast(context, 'Center profile saved!');
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final hasLogo = _logoPath.isNotEmpty && File(_logoPath).existsSync();
    final hasQr = _qrPath.isNotEmpty && File(_qrPath).existsSync();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupLabel('Center Logo & UPI QR Image (<= 2 MB)', first: true),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: c.sunken,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: c.lineStrong),
                          ),
                          clipBehavior: Clip.antiAlias,
                          alignment: Alignment.center,
                          child: hasLogo
                              ? Image.file(File(_logoPath), fit: BoxFit.cover, width: 72, height: 72)
                              : MdiIcon(Mdi.storeOutline, size: 28, color: c.accent),
                        ),
                        const SizedBox(height: 8),
                        FilterChipPill(
                          hasLogo ? 'Change Logo' : '+ Upload Logo',
                          hasLogo,
                          onTap: () => _pickImage(isQr: false),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: c.sunken,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: c.lineStrong),
                          ),
                          clipBehavior: Clip.antiAlias,
                          alignment: Alignment.center,
                          child: hasQr
                              ? Image.file(File(_qrPath), fit: BoxFit.cover, width: 72, height: 72)
                              : MdiIcon(Mdi.qrcode, size: 28, color: c.accent),
                        ),
                        const SizedBox(height: 8),
                        FilterChipPill(
                          hasQr ? 'Change QR' : '+ Upload QR',
                          hasQr,
                          onTap: () => _pickImage(isQr: true),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        GlowSurface(
          colors: [c.accentSoft, c.accentSoft],
          radius: AppRadii.group,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                MdiIcon(Mdi.informationOutline, size: 20, color: c.accentInk),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Customers can pay instantly via QR. Your uploaded QR or UPI ID QR auto-appears on every generated bill.',
                    style: AppType.small(c.accentInk),
                  ),
                ),
              ],
            ),
          ),
        ),
        const GroupLabel('Center Details'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _field(c, _centerCtrl, 'Center Name *'),
                  _field(c, _vleCtrl, 'VLE Name *'),
                  Row(
                    children: [
                      Expanded(child: _field(c, _cscCtrl, 'CSC ID *')),
                      const SizedBox(width: 10),
                      Expanded(child: _field(c, _mobileCtrl, 'Mobile (10 digits) *', TextInputType.phone)),
                    ],
                  ),
                  _field(c, _emailCtrl, 'Email (optional)', TextInputType.emailAddress),
                  _field(c, _addrCtrl, 'Address *', TextInputType.streetAddress, 2),
                  Row(
                    children: [
                      Expanded(child: _field(c, _upiCtrl, 'UPI ID (auto-QR fallback)')),
                      const SizedBox(width: 10),
                      Expanded(child: _field(c, _gstCtrl, 'GSTIN (optional)')),
                    ],
                  ),
                  _field(c, _footerCtrl, 'Invoice Footer Note', TextInputType.text, 2),
                  AppBtn(
                    'Save Center Profile',
                    icon: Mdi.contentSaveOutline,
                    kind: BtnKind.accent,
                    onTap: _save,
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ── 2. Categorized Services Management View ──────────────────────────────────

class ErpServicesView extends StatefulWidget {
  final AppState appState;
  const ErpServicesView({super.key, required this.appState});

  @override
  State<ErpServicesView> createState() => _ErpServicesViewState();
}

class _ErpServicesViewState extends State<ErpServicesView> {
  final _searchCtrl = TextEditingController();
  String _cat = 'All';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final erp = widget.appState.erp;
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = erp.services.where((s) {
      if (_cat != 'All' && s.category != _cat) return false;
      if (q.isEmpty) return true;
      return s.nameEn.toLowerCase().contains(q) || s.category.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchBox(
          controller: _searchCtrl,
          hint: 'Search services...',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final cat in ['All', ...kErpServiceCategories]) ...[
                FilterChipPill(cat, _cat == cat, onTap: () => setState(() => _cat = cat)),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        GroupLabel(
          'CSC Services (${filtered.length})',
          actionLabel: '+ Add Service',
          onAction: () => showServiceRateSheet(context, widget.appState),
        ),
        if (filtered.isEmpty)
          EmptyState(
            graphic: const DocGlyph(),
            title: 'No matching services',
            subtitle: 'Add your custom CSC service prices for 1-tap billing.',
            actions: [
              AppBtn(
                '+ Add Service',
                icon: Mdi.plus,
                kind: BtnKind.accent,
                onTap: () => showServiceRateSheet(context, widget.appState),
              ),
            ],
          )
        else
          GroupCard(
            children: [
              for (final s in filtered)
                ListRow(
                  title: s.nameEn,
                  subtitle: s.category,
                  value: formatInr(s.totalChargePaise, compactWhole: true),
                  leading: MdiIcon(Mdi.receiptTextOutline, size: 20, color: c.accent),
                  trailing: IconButton(
                    icon: MdiIcon(Mdi.trashCanOutline, size: 18, color: c.sub),
                    onPressed: () async {
                      final ok = await showConfirmDialog(
                        context,
                        title: 'Delete Service?',
                        message: 'Remove "${s.nameEn}" from service rate card?',
                        confirmLabel: 'Delete',
                        danger: true,
                      );
                      if (ok) erp.deleteService(s.id);
                    },
                  ),
                  onTap: () => showServiceRateSheet(context, widget.appState, existing: s),
                ),
            ],
          ),
      ],
    );
  }
}

// ── 3. Customers View (Search + "Use for Bill" + Khata Sheet) ────────────────

class ErpCustomersView extends StatefulWidget {
  final AppState appState;
  final void Function(ErpCustomer cust) onUseForBill;

  const ErpCustomersView({
    super.key,
    required this.appState,
    required this.onUseForBill,
  });

  @override
  State<ErpCustomersView> createState() => _ErpCustomersViewState();
}

class _ErpCustomersViewState extends State<ErpCustomersView> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final erp = widget.appState.erp;
    final q = _searchCtrl.text.trim().toLowerCase();
    final list = erp.customers.where((e) {
      if (e.isArchived) return false;
      if (q.isEmpty) return true;
      return e.name.toLowerCase().contains(q) ||
          e.phone.toLowerCase().contains(q) ||
          e.villageWard.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchBox(
          controller: _searchCtrl,
          hint: 'Search customer by name or mobile...',
          onChanged: (_) => setState(() {}),
        ),
        GroupLabel(
          'Saved Customers (${list.length})',
          actionLabel: '+ Add Customer',
          onAction: () => showAddCustomerSheet(context, widget.appState),
        ),
        if (list.isEmpty)
          EmptyState(
            graphic: MdiIcon(Mdi.accountGroupOutline, size: 52, color: c.accent),
            title: 'No customers yet',
            subtitle: 'Add customers or type any 10-digit mobile in Billing to auto-save.',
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
              for (final cust in list)
                ListRow(
                  title: cust.name,
                  subtitle: [
                    if (cust.phone.isNotEmpty) cust.phone,
                    if (cust.balancePaise > 0) 'Udhar ${formatInr(cust.balancePaise, compactWhole: true)}',
                  ].join(' • '),
                  leading: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: c.accentSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      cust.name.isNotEmpty ? cust.name[0].toUpperCase() : 'C',
                      style: AppType.label(c.accentInk),
                    ),
                  ),
                  trailing: FilterChipPill(
                    'Use for Bill',
                    true,
                    onTap: () => widget.onUseForBill(cust),
                  ),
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
}

// ── 4. Invoice Theme Customizer View (4 Presets + Live Preview) ──────────────

class ErpInvoiceSettingsView extends StatefulWidget {
  final AppState appState;
  const ErpInvoiceSettingsView({super.key, required this.appState});

  @override
  State<ErpInvoiceSettingsView> createState() => _ErpInvoiceSettingsViewState();
}

class _ErpInvoiceSettingsViewState extends State<ErpInvoiceSettingsView> {
  late ErpInvoiceSettings _draft;

  static const _primarySwatches = [
    ('#AB183D', 'Crimson'),
    ('#059669', 'Emerald'),
    ('#DC2626', 'Red'),
    ('#7C3AED', 'Violet'),
    ('#EA580C', 'Orange'),
    ('#0891B2', 'Cyan'),
  ];

  static const _headerTints = [
    ('#F8FAFC', 'Slate'),
    ('#ECFDF5', 'Mint'),
    ('#FAF5FF', 'Lavender'),
    ('#FFF7ED', 'Peach'),
    ('#FEF2F2', 'Rose'),
    ('#EFF6FF', 'Ice'),
  ];

  @override
  void initState() {
    super.initState();
    _draft = widget.appState.erp.invoiceSettings;
  }

  ErpInvoice _sampleInvoice() => ErpInvoice(
        id: 'sample',
        receiptNo: 'CSC-0001',
        customerName: 'Ramesh Kumar',
        customerPhone: '9876543210',
        items: const [
          ErpInvoiceItem(id: '1', label: 'PAN Card Apply', qty: 1, unitPricePaise: 5000),
          ErpInvoiceItem(id: '2', label: 'Aadhaar Update', qty: 2, unitPricePaise: 3000),
        ],
        subtotalPaise: 11000,
        discountBps: 0,
        discountPaise: 0,
        gstBps: 1800,
        taxPaise: 1980,
        totalPaise: 12980,
        paidPaise: 12980,
        duePaise: 0,
        paymentMode: PaymentMode.upi,
        issuedAt: DateTime.now().millisecondsSinceEpoch,
      );

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupLabel('4 Quick Templates', first: true),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilterChipPill(
              '1. Professional',
              _draft.templateId == 1,
              onTap: () => setState(() => _draft = ErpInvoiceSettings.preset(1)),
            ),
            FilterChipPill(
              '2. Modern',
              _draft.templateId == 2,
              onTap: () => setState(() => _draft = ErpInvoiceSettings.preset(2)),
            ),
            FilterChipPill(
              '3. Elegant',
              _draft.templateId == 3,
              onTap: () => setState(() => _draft = ErpInvoiceSettings.preset(3)),
            ),
            FilterChipPill(
              '4. Classic',
              _draft.templateId == 4,
              onTap: () => setState(() => _draft = ErpInvoiceSettings.preset(4)),
            ),
          ],
        ),

        const GroupLabel('Customize Invoice Style'),
        GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Primary Invoice Color', style: AppType.caption(c.sub)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      for (final sw in _primarySwatches)
                        InkWell(
                          onTap: () => setState(() => _draft = _draft.copyWith(primaryColorHex: sw.$1)),
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: parseErpHexColor(sw.$1, c.accent),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _draft.primaryColorHex == sw.$1 ? c.ink : Colors.transparent,
                                width: 2.5,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: _draft.primaryColorHex == sw.$1
                                ? const MdiIcon(Mdi.check, size: 16, color: Colors.white)
                                : null,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Show Outer Border', style: AppType.item(c.ink)),
                    value: _draft.showBorder,
                    activeThumbColor: c.accent,
                    onChanged: (v) => setState(() => _draft = _draft.copyWith(showBorder: v)),
                  ),

                  Text('Border Width (${_draft.borderWidth}px)', style: AppType.caption(c.sub)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final w in const [1, 2, 3, 4])
                        FilterChipPill('${w}px', _draft.borderWidth == w, onTap: () => setState(() => _draft = _draft.copyWith(borderWidth: w))),
                    ],
                  ),
                  const SizedBox(height: 12),

                  Text('Corner Radius (${_draft.borderRadius}px)', style: AppType.caption(c.sub)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final r in const [0, 4, 8, 12, 16])
                        FilterChipPill('${r}px', _draft.borderRadius == r, onTap: () => setState(() => _draft = _draft.copyWith(borderRadius: r))),
                    ],
                  ),
                  const SizedBox(height: 12),

                  Text('Header Tint', style: AppType.caption(c.sub)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tint in _headerTints)
                        FilterChipPill(
                          tint.$2,
                          _draft.headerBgHex == tint.$1,
                          onTap: () => setState(() => _draft = _draft.copyWith(headerBgHex: tint.$1)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  Text('Font Size (${_draft.fontSize}px)', style: AppType.caption(c.sub)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final fs in const [12, 14, 16, 18])
                        FilterChipPill('${fs}px', _draft.fontSize == fs, onTap: () => setState(() => _draft = _draft.copyWith(fontSize: fs))),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),

        const GroupLabel('Live Mini Invoice Preview'),
        ErpInvoicePreviewCard(
          invoice: _sampleInvoice(),
          profile: widget.appState.erp.profile,
          settings: _draft,
        ),
        const SizedBox(height: 12),
        AppBtn(
          'Save Invoice Settings',
          icon: Mdi.contentSaveOutline,
          kind: BtnKind.accent,
          onTap: () {
            widget.appState.erp.saveInvoiceSettings(_draft);
            showErpToast(context, 'Invoice design settings saved!');
          },
        ),
      ],
    );
  }
}

// ── 5. Data Management & 4-in-1 Google Sheets Master Sync View ───────────────

class ErpDataSyncView extends StatefulWidget {
  final AppState appState;
  const ErpDataSyncView({super.key, required this.appState});

  @override
  State<ErpDataSyncView> createState() => _ErpDataSyncViewState();
}

class _ErpDataSyncViewState extends State<ErpDataSyncView> {
  late final TextEditingController _urlCtrl;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.appState.erp.sheetConfig.webAppUrl);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _exportJson() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final erp = widget.appState.erp;
      final stamp = erpDayKey(DateTime.now().millisecondsSinceEpoch);
      final name = 'smart_csc_backup_$stamp.json';
      final file = File(p.join(erp.receiptsFolder.path, name));
      await file.writeAsString(erp.exportBackupJson(), flush: true);
      await PlatformFiles.shareFile(file.path, title: name);
      if (mounted) showErpToast(context, 'Backup exported: $name');
    } catch (e) {
      if (mounted) showErpToast(context, 'Backup failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importJson() async {
    try {
      final picked = await FilePicker.pickFile(type: FileType.any);
      if (picked == null) return;
      final bytes = await picked.xFile.readAsBytes();
      final raw = bytes.isNotEmpty
          ? utf8.decode(bytes)
          : (picked.path != null ? await File(picked.path!).readAsString() : '');
      if (raw.isEmpty) {
        if (mounted) showErpToast(context, 'Empty file.', isError: true);
        return;
      }
      if (!mounted) return;
      final ok = await showConfirmDialog(
        context,
        title: 'Restore Backup?',
        message: 'Replace current bills, customers, services & settings with ${picked.name}?',
        confirmLabel: 'Restore',
      );
      if (!ok || !mounted) return;
      widget.appState.erp.importBackupJson(raw);
      showErpToast(context, 'Backup restored cleanly!');
    } catch (e) {
      if (mounted) showErpToast(context, 'Restore failed: $e', isError: true);
    }
  }

  Future<void> _clearAllDoubleConfirm() async {
    final first = await showConfirmDialog(
      context,
      title: 'Clear All Data?',
      message: 'This erases all bills, customers, services edits, khata and work orders.',
      confirmLabel: 'Continue',
      danger: true,
    );
    if (!first || !mounted) return;
    final second = await showConfirmDialog(
      context,
      title: 'Final Confirmation',
      message: 'Are you 100% sure? Export JSON backup first if needed. Center Profile will stay intact.',
      confirmLabel: 'Yes, Clear Everything',
      danger: true,
    );
    if (!second || !mounted) return;
    widget.appState.erp.resetAllData(keepProfile: true);
    showErpToast(context, 'All transaction data cleared');
  }

  Future<void> _showScriptModal() async {
    final c = PaletteScope.of(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.card)),
        title: Text('Google Apps Script (4-in-1 Sync)', style: AppType.title(c.ink).copyWith(fontSize: 18)),
        content: SizedBox(
          width: double.maxFinite,
          height: 320,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: c.sunken,
              borderRadius: BorderRadius.circular(10),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                kCscGoogleAppsScriptCode,
                style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: c.ink),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Close', style: AppType.label(c.sub)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.accent),
            onPressed: () async {
              await Clipboard.setData(const ClipboardData(text: kCscGoogleAppsScriptCode));
              if (ctx.mounted) {
                Navigator.pop(ctx);
                showErpToast(context, 'Apps Script copied! Paste in Extensions → Apps Script.');
              }
            },
            child: const Text('Copy Code', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _testAndCreateSheets() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final url = _urlCtrl.text.trim();
      final res = await ErpSheetsSyncService.testAndCreateSheets(url);
      widget.appState.erp.saveSheetConfig(
        widget.appState.erp.sheetConfig.copyWith(
          webAppUrl: url,
          isConnected: res.ok,
          lastSyncedAt: res.ok ? DateTime.now().millisecondsSinceEpoch : null,
        ),
      );
      if (mounted) showErpToast(context, res.message, isError: !res.ok);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _masterSyncAll() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final url = _urlCtrl.text.trim();
      final res = await ErpSheetsSyncService.masterSyncAll(url, widget.appState.erp);
      if (res.ok) {
        widget.appState.erp.saveSheetConfig(
          widget.appState.erp.sheetConfig.copyWith(
            webAppUrl: url,
            isConnected: true,
            lastSyncedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      }
      if (mounted) showErpToast(context, res.message, isError: !res.ok);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final erp = widget.appState.erp;
    final cfg = erp.sheetConfig;
    final statusText = cfg.isConnected
        ? 'Connected & Active'
        : cfg.webAppUrl.trim().isNotEmpty
            ? 'URL Saved (Test Pending)'
            : 'Not Connected';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupLabel('Google Sheets Live Sync (4-in-1 Master Sync)', first: true),
        GroupCard(
          children: [
            ListRow(
              title: 'Connection Status',
              subtitle: cfg.lastSyncedAt != null
                  ? 'Last sync: ${erpShortDateTime(cfg.lastSyncedAt!)}'
                  : 'Creates Bills_History, Customers, Services & Full_Backup tabs',
              value: statusText,
              leading: MdiIcon(Mdi.cloudSyncOutline, size: 22, color: c.accent),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: AppBtn(
                          'View & Copy Script',
                          icon: Mdi.codeTags,
                          kind: BtnKind.secondary,
                          height: 44,
                          onTap: _showScriptModal,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppBtn(
                          'Open sheets.new',
                          icon: Mdi.openInNew,
                          kind: BtnKind.secondary,
                          height: 44,
                          onTap: () => PlatformFiles.openUrl('https://sheets.new'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _field(
                    c,
                    _urlCtrl,
                    'Apps Script Web App URL (/exec)',
                    TextInputType.url,
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: AppBtn(
                          'Save URL',
                          kind: BtnKind.secondary,
                          height: 44,
                          onTap: () {
                            erp.saveSheetConfig(
                              cfg.copyWith(webAppUrl: _urlCtrl.text.trim()),
                            );
                            showErpToast(context, 'Web App URL saved');
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppBtn(
                          'Test & Create 4 Sheets',
                          kind: BtnKind.primary,
                          height: 44,
                          busy: _busy,
                          onTap: _testAndCreateSheets,
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Auto-Sync on Every New Bill', style: AppType.item(c.ink)),
                    value: cfg.autoSync,
                    activeThumbColor: c.accent,
                    onChanged: (v) => erp.saveSheetConfig(cfg.copyWith(autoSync: v)),
                  ),
                  AppBtn(
                    'Sync All 4 Sheets Now (${erp.invoices.length} Bills)',
                    icon: Mdi.cloudUploadOutline,
                    kind: BtnKind.accent,
                    busy: _busy,
                    onTap: _masterSyncAll,
                  ),
                ],
              ),
            ),
          ],
        ),

        const GroupLabel('Local JSON Backup & Restore'),
        GroupCard(
          children: [
            ListRow(
              title: 'Export JSON Backup',
              subtitle: 'smart_csc_backup_${erpDayKey(DateTime.now().millisecondsSinceEpoch)}.json',
              leading: MdiIcon(Mdi.downloadOutline, size: 21, color: c.accent),
              chevron: true,
              onTap: _exportJson,
            ),
            ListRow(
              title: 'Import / Restore JSON Backup',
              subtitle: 'Restore bills, customers, services & settings from .json',
              leading: MdiIcon(Mdi.restore, size: 21, color: c.accent),
              chevron: true,
              onTap: _importJson,
            ),
          ],
        ),

        const GroupLabel('Danger Zone'),
        GroupCard(
          children: [
            ListRow(
              title: 'Clear All Data',
              subtitle: 'Erases all bills, customers, khata & tokens (double confirmation)',
              leading: MdiIcon(Mdi.deleteOutline, size: 21, color: c.accent),
              danger: true,
              chevron: true,
              onTap: _clearAllDoubleConfirm,
            ),
          ],
        ),
      ],
    );
  }
}

// ── 6. Work Tokens (+ Naya Kaam), Cashbook & Govt Portals View ───────────────

class ErpWorkTokensView extends StatefulWidget {
  final AppState appState;
  final void Function(String path, String name) onOpenViewer;

  const ErpWorkTokensView({
    super.key,
    required this.appState,
    required this.onOpenViewer,
  });

  @override
  State<ErpWorkTokensView> createState() => _ErpWorkTokensViewState();
}

class _ErpWorkTokensViewState extends State<ErpWorkTokensView> {
  final _qCtrl = TextEditingController();

  @override
  void dispose() {
    _qCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final erp = widget.appState.erp;
    final summary = erp.dailySummary();
    final q = _qCtrl.text.trim().toLowerCase();
    final orders = erp.workOrders.where((o) {
      if (q.isEmpty) return true;
      return o.title.toLowerCase().contains(q) ||
          o.customerName.toLowerCase().contains(q) ||
          o.tokenNumber.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchBox(
          controller: _qCtrl,
          hint: 'Search token T-001, customer, ref...',
          onChanged: (_) => setState(() {}),
        ),
        GroupLabel(
          'Work Order Tokens (${orders.length})',
          actionLabel: '+ Naya Kaam',
          onAction: () => showNewWorkOrderSheet(context, widget.appState),
        ),
        if (orders.isEmpty)
          EmptyState(
            graphic: const DocGlyph(),
            title: 'No active work tokens',
            subtitle: 'Track Caste/Income/Domicile, PAN & portal applications with tokens.',
            actions: [
              AppBtn(
                '+ Naya Kaam',
                icon: Mdi.plus,
                kind: BtnKind.accent,
                onTap: () => showNewWorkOrderSheet(context, widget.appState),
              ),
            ],
          )
        else
          GroupCard(
            children: [
              for (final o in orders)
                ListRow(
                  title: '${o.tokenNumber} • ${o.title}',
                  subtitle: '${o.customerName} • ${workOrderStatusLabel(o.status)}',
                  value: o.duePaise > 0
                      ? 'Due ${formatInr(o.duePaise, compactWhole: true)}'
                      : formatInr(o.totalBillPaise, compactWhole: true),
                  chevron: true,
                  onTap: () => showWorkOrderDetailSheet(
                    context,
                    appState: widget.appState,
                    orderId: o.id,
                    onOpenViewer: widget.onOpenViewer,
                  ),
                ),
            ],
          ),

        GroupLabel(
          'Daily Cashbook (${formatInr(summary.netCashPaise, compactWhole: true)})',
          actionLabel: '+ Add Entry',
          onAction: () => showAddCashEntrySheet(context, widget.appState),
        ),
        GroupCard(
          children: [
            for (final ce in erp.cashEntries.take(8))
              ListRow(
                title: ce.title,
                subtitle: '${ce.category} • ${erpShortDateTime(ce.entryAt)}',
                value: formatInr(ce.amountPaise, compactWhole: true),
                trailing: IconButton(
                  icon: MdiIcon(Mdi.close, size: 17, color: c.sub),
                  onPressed: () => erp.deleteCashEntry(ce.id),
                ),
              ),
            if (erp.cashEntries.isEmpty)
              const ListRow(title: 'No cashbook entries today'),
          ],
        ),

        GroupLabel(
          'CSC / Govt Portals',
          actionLabel: '+ Add Portal',
          onAction: () => showAddBookmarkSheet(context, widget.appState),
        ),
        GroupCard(
          children: [
            for (final bm in erp.bookmarks.take(8))
              ListRow(
                title: bm.name,
                subtitle: bm.category,
                leading: MdiIcon(Mdi.web, size: 19, color: c.accent),
                onTap: () => PlatformFiles.openUrl(bm.url),
              ),
          ],
        ),
      ],
    );
  }
}

Widget _field(
  AppPalette c,
  TextEditingController ctrl,
  String label, [
  TextInputType type = TextInputType.text,
  int maxLines = 1,
]) =>
    Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: ctrl,
        keyboardType: type,
        maxLines: maxLines,
        style: AppType.body(c.ink),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: AppType.small(c.sub),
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
