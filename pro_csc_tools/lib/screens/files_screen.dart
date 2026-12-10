import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';

enum _Place { saved, device, drive }

enum _SavedFilter { all, pdf, zip, recent }

enum _DriveFilter { all, recent, onPhone, driveOnly }

class FilesScreen extends StatefulWidget {
  final AppState appState;
  final void Function(String path, String name) onOpenViewer;
  final void Function(String scanId) onEditScan;
  final VoidCallback onOpenScanner;

  const FilesScreen({
    super.key,
    required this.appState,
    required this.onOpenViewer,
    required this.onEditScan,
    required this.onOpenScanner,
  });

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  _Place _place = _Place.saved;
  _SavedFilter _savedFilter = _SavedFilter.all;
  _DriveFilter _driveFilter = _DriveFilter.all;
  String? _folderPath;
  String? _driveFolder;
  final _searchCtrl = TextEditingController();

  List<SavedFile>? _deviceFiles;
  bool _scanningDevice = false;
  String? _deviceCustomFolder;

  final Set<String> _driveSelected = {};
  String _driveDownloading = '';
  String _driveError = '';

  @override
  void initState() {
    super.initState();
    if (widget.appState.backup.state.enabled) {
      widget.appState.backup.syncNow();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanDevice({String? folder}) async {
    setState(() => _scanningDevice = true);
    final found = await PlatformFiles.scanDevicePdfs(
      customFolder: folder ?? _deviceCustomFolder,
    );
    if (mounted) {
      setState(() {
        _deviceFiles = found;
        _scanningDevice = false;
      });
    }
  }

  void _openFile(String path, String name) {
    if (name.toLowerCase().endsWith('.pdf')) {
      widget.onOpenViewer(path, name);
    } else {
      PlatformFiles.openExternally(path);
    }
  }

  Future<void> _refreshFiles() async {
    if (_place == _Place.device) {
      await _scanDevice();
      return;
    }
    if (_place == _Place.drive && widget.appState.backup.state.enabled) {
      try {
        await widget.appState.backup.syncNow();
        await widget.appState.backup.list();
      } catch (e) {
        if (mounted) setState(() => _driveError = e.toString());
      }
      return;
    }
    await widget.appState.reloadWorkspace(syncDrive: false);
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final storage = widget.appState.storage;
    final folders = storage.listFolders();
    final folder = folders.where((f) => f.path == _folderPath).firstOrNull;
    final files = storage.listFiles(_folderPath);
    final all = storage.listAllFiles();
    final scans = {
      for (final d in storage.listScanDocs())
        if (d.pdf != null) d.pdf!.name: d.id,
    };

    final activeFolderName =
        _place == _Place.drive ? _driveFolder : (_place == _Place.device ? null : folder?.name);
    final reloading = widget.appState.refreshing ||
        _scanningDevice ||
        widget.appState.backup.syncing;

    return AppRefreshIndicator(
      onRefresh: _refreshFiles,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 140),
        children: [
        if (activeFolderName != null) ...[
          TapBounce(
            onTap: () => setState(() {
              _folderPath = null;
              _driveFolder = null;
              _searchCtrl.clear();
              _savedFilter = _SavedFilter.all;
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MdiIcon(Mdi.arrowLeft, size: 20, color: c.ink),
                  const SizedBox(width: 6),
                  Text('All Files', style: AppType.med(c.sub)),
                ],
              ),
            ),
          ),
          Text(activeFolderName, style: AppType.largeTitle(c.ink)),
        ] else ...[
          Row(
            children: [
              Expanded(child: Text('Files', style: AppType.largeTitle(c.ink))),
              HeaderReloadButton(
                onReload: _refreshFiles,
                busy: reloading,
                tooltip: 'Refresh Files',
              ),
              const SizedBox(width: 8),
              HeaderScanButton(onTap: widget.onOpenScanner),
            ],
          ),
          Text(
            switch (_place) {
              _Place.saved => all.isEmpty
                  ? 'Saved PDFs & exports'
                  : '${pluralize(all.length, 'file')} · ${formatSize(all.fold<int>(0, (s, f) => s + f.size))}',
              _Place.device => 'PDFs on this device',
              _Place.drive => 'Synced with Google Drive',
            },
            style: AppType.small(c.sub),
          ),
          const SizedBox(height: 12),
          SegmentedPill<_Place>(
            items: const [
              (_Place.saved, 'Saved'),
              (_Place.device, 'Device'),
              (_Place.drive, 'Drive'),
            ],
            icons: const [Mdi.folderOutline, Mdi.cellphone, Mdi.googleDrive],
            value: _place,
            onChanged: (p) {
              setState(() {
                _place = p;
                _searchCtrl.clear();
              });
              if (p == _Place.device && _deviceFiles == null) {
                _scanDevice();
              }
              if (p == _Place.drive &&
                  widget.appState.backup.state.enabled &&
                  widget.appState.backup.cachedListing() == null) {
                widget.appState.backup.list().then((_) {
                  if (mounted) setState(() {});
                }).catchError((Object e) {
                  if (mounted) setState(() => _driveError = e.toString());
                });
              }
            },
          ),
        ],
        const SizedBox(height: 12),
        AnimatedReloadBanner(
          visible: reloading,
          label: _place == _Place.device
              ? 'Scanning device PDFs…'
              : (_place == _Place.drive
                  ? 'Syncing Google Drive files…'
                  : 'Refreshing saved files…'),
        ),
        SearchBox(
          controller: _searchCtrl,
          hint: _place == _Place.device ? 'Search PDFs on device…' : 'Search files…',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        if (_place == _Place.saved)
          _buildSavedBody(c, storage, folders, folder, files, scans)
        else if (_place == _Place.device)
          _buildDeviceBody(c)
        else
          _buildDriveBody(c),
        ],
      ),
    );
  }

  Widget _buildSavedBody(
    AppPalette c,
    StorageManager storage,
    List<SavedFolder> folders,
    SavedFolder? currentFolder,
    List<SavedFile> files,
    Map<String, String> scans,
  ) {
    final needle = _searchCtrl.text.trim().toLowerCase();
    final filtered = files.where((f) {
      final matchesFilter = switch (_savedFilter) {
        _SavedFilter.all => true,
        _SavedFilter.pdf => f.name.toLowerCase().endsWith('.pdf'),
        _SavedFilter.zip => f.name.toLowerCase().endsWith('.zip'),
        _SavedFilter.recent =>
          DateTime.now().millisecondsSinceEpoch - f.modified < 7 * 86400000,
      };
      return matchesFilter &&
          (needle.isEmpty || f.name.toLowerCase().contains(needle));
    }).toList();

    final showFolders =
        currentFolder == null && needle.isEmpty && (folders.isNotEmpty || files.isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showFolders) ...[
          GroupLabel(
            folders.isEmpty ? 'Folders' : 'Folders · ${folders.length}',
            first: true,
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                TapBounce(
                  scaleTo: 0.95,
                  onTap: () async {
                    final name = await showPromptDialog(
                      context,
                      title: 'New Folder',
                      subtitle: 'Enter a name for this folder',
                      placeholder: 'Folder name',
                      submitLabel: 'Create',
                    );
                    if (name != null && name.trim().isNotEmpty) {
                      storage.createFolder(name);
                    }
                  },
                  child: Container(
                    width: 124,
                    height: 108,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.accentSoft,
                      borderRadius: BorderRadius.circular(AppRadii.group),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: c.surface,
                            shape: BoxShape.circle,
                          ),
                          child: MdiIcon(Mdi.plus, size: 18, color: c.accent),
                        ),
                        Text('New folder', style: AppType.bold(c.accent)),
                      ],
                    ),
                  ),
                ),
                for (final f in folders) ...[
                  const SizedBox(width: 10),
                  TapBounce(
                    scaleTo: 0.95,
                    onTap: () => setState(() {
                      _folderPath = f.path;
                      _searchCtrl.clear();
                      _savedFilter = _SavedFilter.all;
                    }),
                    onLongPress: () => _showFolderMenu(storage, f),
                    child: Container(
                      width: 128,
                      height: 108,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(AppRadii.group),
                        border: Border.all(color: c.lineStrong, width: 0.7),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const FolderGlyph(size: 36),
                              const Spacer(),
                              GestureDetector(
                                onTap: () => _showFolderMenu(storage, f),
                                child: MdiIcon(Mdi.dotsVertical, size: 18, color: c.sub),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                f.name,
                                style: AppType.bold(c.ink),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                pluralize(storage.listFiles(f.path).length, 'file'),
                                style: AppType.small(c.sub),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (files.isEmpty && needle.isEmpty && !showFolders)
          EmptyState(
            graphic: const ToolArtTile('files', size: 88),
            title: currentFolder != null ? 'This folder is empty' : 'No files yet',
            subtitle: currentFolder != null
                ? 'Move files into this folder or save new PDFs.'
                : 'PDFs you merge, split, compress, or scan appear here.',
            actions: [
              if (currentFolder != null)
                AppBtn(
                  'Back to All Files',
                  kind: BtnKind.secondary,
                  onTap: () => setState(() => _folderPath = null),
                )
              else ...[
                AppBtn(
                  'Scan a document',
                  icon: Mdi.cameraOutline,
                  onTap: widget.onOpenScanner,
                ),
                AppBtn(
                  'Browse tools',
                  kind: BtnKind.secondary,
                  onTap: () => widget.appState.setTab(AppTab.allTools),
                ),
              ],
            ],
          )
        else ...[
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in [
                  (_SavedFilter.all, 'All'),
                  (_SavedFilter.pdf, 'PDF'),
                  (_SavedFilter.zip, 'ZIP'),
                  (_SavedFilter.recent, 'Recent'),
                ]) ...[
                  FilterChipPill(
                    item.$2,
                    _savedFilter == item.$1,
                    onTap: () => setState(() => _savedFilter = item.$1),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 28),
              child: Center(
                child: Text('No matching files.', style: AppType.body(c.sub)),
              ),
            )
          else
            for (final group in groupByDay(filtered, (f) => f.modified)) ...[
              GroupLabel(group.$1),
              GroupCard(
                children: [
                  for (final f in group.$2)
                    ListRow(
                      title: stemName(f.name),
                      subtitle: '${formatSize(f.size)} · ${formatTime(f.modified)}',
                      leading: DocGlyph(docKindOf(f.name)),
                      onTap: () => _openFile(f.path, f.name),
                      onLongPress: () => _showFileMenu(storage, f, folders, currentFolder, scans),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.appState.backup.isWaitingUpload(f.path, f.name))
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: MdiIcon(Mdi.cloudUploadOutline, size: 17, color: c.accent),
                            ),
                          IconButton(
                            icon: MdiIcon(Mdi.dotsVertical, size: 20, color: c.sub),
                            onPressed: () =>
                                _showFileMenu(storage, f, folders, currentFolder, scans),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
        ],
      ],
    );
  }

  Widget _buildDeviceBody(AppPalette c) {
    if (_scanningDevice && _deviceFiles == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 40),
        child: Center(child: CircularProgressIndicator(color: c.accent)),
      );
    }
    final list = _deviceFiles ?? const [];
    final needle = _searchCtrl.text.trim().toLowerCase();
    final hits = list
        .where((f) => needle.isEmpty || f.name.toLowerCase().contains(needle))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: AppBtn(
                _scanningDevice ? 'Scanning…' : 'Rescan',
                icon: Mdi.sync,
                kind: BtnKind.secondary,
                height: 44,
                onTap: _scanningDevice ? null : () => _scanDevice(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppBtn(
                'Pick folder',
                icon: Mdi.folderOutline,
                kind: BtnKind.secondary,
                height: 44,
                onTap: () async {
                  final files = await PlatformFiles.pickPdfs(multi: false);
                  if (files.isNotEmpty) {
                    _openFile(files.first.path, files.first.name);
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (hits.isEmpty)
          EmptyState(
            graphic: const ToolArtTile('files', size: 80),
            title: 'No device PDFs found',
            subtitle:
                'Tap "Pick folder" to open any PDF from Downloads, Documents, or external drives.',
          )
        else
          for (final group in groupByDay(hits.take(150).toList(), (f) => f.modified)) ...[
            GroupLabel(group.$1),
            GroupCard(
              children: [
                for (final f in group.$2)
                  ListRow(
                    title: stemName(f.name),
                    subtitle: '${p.basename(p.dirname(f.path))} · ${formatSize(f.size)}',
                    leading: const DocGlyph(DocKind.pdf),
                    onTap: () => _openFile(f.path, f.name),
                  ),
              ],
            ),
          ],
      ],
    );
  }

  Widget _buildDriveBody(AppPalette c) {
    final backup = widget.appState.backup;
    if (!backup.state.enabled) {
      return EmptyState(
        graphic: MdiIcon(Mdi.googleDrive, size: 54, color: c.faint),
        title: 'Google Drive sync is off',
        subtitle:
            'Turn it on in Settings to sync your PDFs across Android, iOS, macOS, and Linux.',
        actions: [
          AppBtn(
            'Turn on in Settings',
            icon: Mdi.cogOutline,
            onTap: () => widget.appState.setTab(AppTab.settings),
          ),
        ],
      );
    }

    final data = backup.cachedListing();
    final all = data?.files ?? const [];
    final needle = _searchCtrl.text.trim().toLowerCase();
    final matches = needle.isNotEmpty
        ? all
            .where((f) =>
                (_driveFolder == null || f.folder == _driveFolder) &&
                '${f.folder}/${f.name}'.toLowerCase().contains(needle))
            .toList()
        : all.where((f) => f.folder == (_driveFolder ?? '')).toList();
    final shown = matches.where((f) {
      return switch (_driveFilter) {
        _DriveFilter.all => true,
        _DriveFilter.recent =>
          DateTime.now().millisecondsSinceEpoch - f.modified < 7 * 86400000,
        _DriveFilter.onPhone => backup.isOnPhone(f),
        _DriveFilter.driveOnly => !backup.isOnPhone(f),
      };
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GroupLabel(
          backup.state.email ?? 'Google Drive',
          actionLabel: backup.syncing ? 'Syncing…' : 'Sync now',
          onAction: backup.syncing ? null : () => backup.syncNow(),
          first: true,
          caps: false,
        ),
        if (_driveError.isNotEmpty || (backup.state.error ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _driveError.isNotEmpty ? _driveError : (backup.state.error ?? ''),
              style: AppType.small(c.accent),
            ),
          ),
        if (data == null)
          Padding(
            padding: const EdgeInsets.only(top: 32),
            child: Center(child: CircularProgressIndicator(color: c.accent)),
          )
        else ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in [
                  (_DriveFilter.all, 'All'),
                  (_DriveFilter.recent, 'Recent'),
                  (_DriveFilter.onPhone, 'On device'),
                  (_DriveFilter.driveOnly, 'Only in Drive'),
                ]) ...[
                  FilterChipPill(
                    item.$2,
                    _driveFilter == item.$1,
                    onTap: () => setState(() => _driveFilter = item.$1),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          if (_driveSelected.isNotEmpty) ...[
            const SizedBox(height: 10),
            AppBtn(
              _driveDownloading.isNotEmpty
                  ? _driveDownloading
                  : 'Download selected (${_driveSelected.length})',
              icon: Mdi.downloadOutline,
              kind: BtnKind.accent,
              onTap: () async {
                final chosen = all.where((f) => _driveSelected.contains(f.id)).toList();
                setState(() => _driveDownloading = 'Downloading…');
                try {
                  await backup.downloadToPhone(
                    chosen,
                    (n) => setState(() => _driveDownloading = 'Downloaded $n of ${chosen.length}'),
                  );
                  _driveSelected.clear();
                } catch (e) {
                  _driveError = backup.describeError(e);
                } finally {
                  if (mounted) setState(() => _driveDownloading = '');
                }
              },
            ),
          ],
          if (_driveFolder == null && needle.isEmpty && _driveFilter == _DriveFilter.all && data.folders.isNotEmpty) ...[
            const GroupLabel('Folders'),
            GroupCard(
              children: [
                for (final name in data.folders)
                  ListRow(
                    title: name,
                    subtitle: pluralize(all.where((f) => f.folder == name).length, 'file'),
                    leading: const FolderGlyph(),
                    onTap: () => setState(() => _driveFolder = name),
                  ),
              ],
            ),
          ],
          for (final group in groupByDay(shown, (f) => f.modified)) ...[
            GroupLabel(group.$1),
            GroupCard(
              children: [
                for (final f in group.$2)
                  ListRow(
                    title: stemName(f.name),
                    subtitle:
                        '${formatSize(f.size)} · ${formatTime(f.modified)}${backup.isOnPhone(f) ? ' · On device' : ''}',
                    leading: _driveSelected.isNotEmpty
                        ? Checkbox(
                            value: _driveSelected.contains(f.id),
                            onChanged: (_) => setState(() {
                              if (_driveSelected.contains(f.id)) {
                                _driveSelected.remove(f.id);
                              } else {
                                _driveSelected.add(f.id);
                              }
                            }),
                          )
                        : const DocGlyph(DocKind.pdf),
                    onLongPress: () => setState(() {
                      if (_driveSelected.contains(f.id)) {
                        _driveSelected.remove(f.id);
                      } else {
                        _driveSelected.add(f.id);
                      }
                    }),
                    onTap: () async {
                      try {
                        final temp = await backup.fetchTemp(f);
                        _openFile(temp.path, temp.name);
                      } catch (e) {
                        setState(() => _driveError = backup.describeError(e));
                      }
                    },
                    trailing: backup.isOnPhone(f)
                        ? null
                        : IconButton(
                            icon: MdiIcon(Mdi.downloadOutline, size: 20, color: c.ink),
                            onPressed: () async {
                              try {
                                await backup.downloadToPhone([f], (_) {});
                                if (mounted) setState(() {});
                              } catch (e) {
                                setState(() => _driveError = backup.describeError(e));
                              }
                            },
                          ),
                  ),
              ],
            ),
          ],
        ],
      ],
    );
  }

  void _showFolderMenu(StorageManager storage, SavedFolder folder) {
    final c = PaletteScope.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: MdiIcon(Mdi.pencilOutline, color: c.ink),
              title: Text('Rename', style: AppType.item(c.ink)),
              onTap: () async {
                Navigator.of(ctx).pop();
                final name = await showPromptDialog(
                  context,
                  title: 'Rename Folder',
                  initial: folder.name,
                );
                if (name != null) storage.renameFolder(folder.path, name);
              },
            ),
            ListTile(
              leading: MdiIcon(Mdi.deleteOutline, color: c.accent),
              title: Text('Delete', style: AppType.item(c.accent)),
              onTap: () async {
                Navigator.of(ctx).pop();
                final ok = await showConfirmDialog(
                  context,
                  title: 'Delete folder?',
                  message: '"${folder.name}" and its files will be deleted.',
                  confirmLabel: 'Delete',
                  danger: true,
                );
                if (ok) storage.removeFolder(folder.path);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showFileMenu(
    StorageManager storage,
    SavedFile f,
    List<SavedFolder> folders,
    SavedFolder? currentFolder,
    Map<String, String> scans,
  ) {
    final c = PaletteScope.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (scans.containsKey(f.name))
              ListTile(
                leading: MdiIcon(Mdi.fileDocumentEditOutline, color: c.ink),
                title: Text('Edit scan', style: AppType.item(c.ink)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  widget.onEditScan(scans[f.name]!);
                },
              ),
            ListTile(
              leading: MdiIcon(Mdi.shareVariantOutline, color: c.ink),
              title: Text('Share', style: AppType.item(c.ink)),
              onTap: () {
                Navigator.of(ctx).pop();
                PlatformFiles.shareFile(f.path, title: f.name);
              },
            ),
            ListTile(
              leading: MdiIcon(Mdi.cellphoneArrowDown, color: c.ink),
              title: Text('Save to device folder', style: AppType.item(c.ink)),
              onTap: () async {
                Navigator.of(ctx).pop();
                await PlatformFiles.saveToDevice(f);
              },
            ),
            ListTile(
              leading: MdiIcon(Mdi.pencilOutline, color: c.ink),
              title: Text('Rename', style: AppType.item(c.ink)),
              onTap: () async {
                Navigator.of(ctx).pop();
                final typed = await showPromptDialog(
                  context,
                  title: 'Rename File',
                  initial: stemName(f.name),
                );
                if (typed != null) storage.renameFile(f, typed);
              },
            ),
            if (folders.isNotEmpty || currentFolder != null)
              ListTile(
                leading: MdiIcon(Mdi.folderMoveOutline, color: c.ink),
                title: Text('Move to folder', style: AppType.item(c.ink)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _showMoveDialog(storage, f, folders, currentFolder);
                },
              ),
            ListTile(
              leading: MdiIcon(Mdi.deleteOutline, color: c.accent),
              title: Text('Delete', style: AppType.item(c.accent)),
              onTap: () async {
                Navigator.of(ctx).pop();
                final ok = await showConfirmDialog(
                  context,
                  title: 'Delete this file?',
                  message: '"${f.name}" will be removed from this device.',
                  confirmLabel: 'Delete',
                  danger: true,
                );
                if (ok) storage.removeFile(f.path);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showMoveDialog(
    StorageManager storage,
    SavedFile f,
    List<SavedFolder> folders,
    SavedFolder? currentFolder,
  ) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Move File'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (currentFolder != null)
              ListTile(
                leading: const MdiIcon(Mdi.homeOutline),
                title: const Text('All Files (Root)'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  storage.moveFileToRoot(f.path);
                },
              ),
            for (final fld in folders.where((x) => x.path != currentFolder?.path))
              ListTile(
                leading: const FolderGlyph(size: 28),
                title: Text(fld.name),
                onTap: () {
                  Navigator.of(ctx).pop();
                  storage.moveFile(f.path, fld.path);
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Modal picker for choosing PDFs saved inside ProCscTools or synced on Drive.
Future<List<PickedFile>> showAppFilesPicker(
  BuildContext context,
  AppState appState, {
  required bool multi,
}) async {
  final saved = appState.storage
      .listAllFiles()
      .where((f) => f.name.toLowerCase().endsWith('.pdf'))
      .toList();
  final picked = <String, PickedFile>{};

  final res = await showModalBottomSheet<List<PickedFile>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: PaletteScope.of(context).bg,
    builder: (ctx) {
      final c = PaletteScope.of(ctx);
      return StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.78,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 10, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          multi ? 'Select Saved PDFs' : 'Select a Saved PDF',
                          style: AppType.title(c.ink).copyWith(fontSize: 20),
                        ),
                      ),
                      IconButton(
                        icon: MdiIcon(Mdi.close, color: c.ink),
                        onPressed: () => Navigator.of(ctx).pop(const []),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: saved.isEmpty
                      ? Center(
                          child: Text(
                            'No saved PDFs yet.',
                            style: AppType.body(c.sub),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: saved.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 6),
                          itemBuilder: (_, i) {
                            final f = saved[i];
                            final on = picked.containsKey(f.path);
                            return Container(
                              decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: on ? c.accent : c.lineStrong,
                                ),
                              ),
                              child: ListRow(
                                title: stemName(f.name),
                                subtitle:
                                    '${formatSize(f.size)} · ${formatDate(f.modified)}',
                                leading: const DocGlyph(DocKind.pdf),
                                onTap: () {
                                  final item = PickedFile(
                                    name: f.name,
                                    path: f.path,
                                    size: f.size,
                                  );
                                  if (!multi) {
                                    Navigator.of(ctx).pop([item]);
                                    return;
                                  }
                                  setLocal(() {
                                    if (on) {
                                      picked.remove(f.path);
                                    } else {
                                      picked[f.path] = item;
                                    }
                                  });
                                },
                              ),
                            );
                          },
                        ),
                ),
                if (multi)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: AppBtn(
                      picked.isEmpty ? 'Select PDFs' : 'Add (${picked.length})',
                      enabled: picked.isNotEmpty,
                      onTap: () => Navigator.of(ctx).pop(picked.values.toList()),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
  return res ?? const [];
}
