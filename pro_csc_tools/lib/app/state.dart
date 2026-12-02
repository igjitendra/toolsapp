import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../engine/pdfrx_backend.dart';
import '../engine/platform_services.dart';

enum AppTab { tools, erp, allTools, files, settings }

class AppState extends ChangeNotifier {
  late final StorageManager storage;
  late final ErpStore erp;
  late final OcrService ocr;
  late final PdfrxBackend backend;
  late final DriveSyncManager backup;

  AppTab activeTab = AppTab.tools;
  ThemePref themePref = ThemePref.system;
  bool agreed = false;
  List<String> pinnedIds = const [];
  ToolDraft? currentDraft;
  bool scanSearchable = true;
  bool initialized = false;

  Future<void> init() async {
    final supportDir = await getApplicationSupportDirectory();
    final appDir = Directory('${supportDir.path}/ProCscTools');
    if (!appDir.existsSync()) appDir.createSync(recursive: true);

    storage = StorageManager(appDir);
    erp = ErpStore(storage);
    ocr = OcrService();
    backend = PdfrxBackend(ocr: ocr);
    backup = DriveSyncManager(
      storage: storage,
      api: HttpDriveApi(),
      auth: PlatformDriveAuth(),
    );

    storage.onChanged = () {
      backup.syncSoon();
      notifyListeners();
    };
    backup.onStateChanged = notifyListeners;

    themePref = storage.readThemePref();
    agreed = storage.termsAccepted();
    pinnedIds = storage.readPins();
    currentDraft = storage.readDraft();
    scanSearchable = storage.readScanSearchable();
    initialized = true;
    notifyListeners();
  }

  void setTab(AppTab tab) {
    if (activeTab == tab) return;
    activeTab = tab;
    notifyListeners();
  }

  void acceptTerms() {
    storage.acceptTerms();
    agreed = true;
    notifyListeners();
  }

  void setTheme(ThemePref pref) {
    themePref = pref;
    storage.writeThemePref(pref);
    notifyListeners();
  }

  void togglePin(String id) {
    pinnedIds = storage.togglePin(pinnedIds, id);
    notifyListeners();
  }

  void setDraft(ToolDraft? draft) {
    currentDraft = draft;
    storage.writeDraft(draft);
    notifyListeners();
  }

  void setScanSearchable(bool value) {
    scanSearchable = value;
    storage.writeScanSearchable(value);
    notifyListeners();
  }

  void refresh() => notifyListeners();
}
