import 'package:flutter/material.dart';
import 'package:pro_csc_core/pro_csc_core.dart';

import '../app/icons.dart';
import '../app/kit.dart';
import '../app/state.dart';
import '../app/theme.dart';
import '../engine/platform_services.dart';
import 'consent_screen.dart';

class SettingsScreen extends StatefulWidget {
  final AppState appState;
  final VoidCallback onOpenScanner;
  const SettingsScreen({
    super.key,
    required this.appState,
    required this.onOpenScanner,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _driveBusy = false;
  bool _wiping = false;
  String _driveError = '';

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final files = widget.appState.storage.listAllFiles();
    final totalBytes = files.fold<int>(0, (s, f) => s + f.size);
    final backup = widget.appState.backup;
    final bState = backup.state;

    final status = switch (bState.enabled) {
      false => 'Off',
      true when backup.syncing => 'Syncing…',
      true when bState.error != null => 'Needs attention',
      true when bState.lastSync != null => 'Synced · ${formatDate(bState.lastSync!)}',
      _ => 'Not synced yet',
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 140),
      children: [
        Row(
          children: [
            Expanded(child: Text('Settings', style: AppType.largeTitle(c.ink))),
            HeaderScanButton(onTap: widget.onOpenScanner),
          ],
        ),
        const GroupLabel('Appearance', first: true),
        Row(
          children: [
            for (final item in [
              (ThemePref.system, 'System'),
              (ThemePref.light, 'Light'),
              (ThemePref.dark, 'Dark'),
            ]) ...[
              Expanded(child: _themeCard(c, item.$1, item.$2)),
              if (item.$1 != ThemePref.dark) const SizedBox(width: 10),
            ],
          ],
        ),
        const GroupLabel('Storage'),
        GroupCard(
          children: [
            ListRow(
              title: 'Saved files',
              leading: MdiIcon(Mdi.folderOutline, size: 20, color: c.accent),
              value: '${files.length}',
            ),
            ListRow(
              title: 'Space used',
              leading: MdiIcon(Mdi.harddisk, size: 20, color: c.accent),
              value: formatSize(totalBytes).isEmpty ? '0 KB' : formatSize(totalBytes),
            ),
            ListRow(
              title: 'Delete all saved files',
              leading: MdiIcon(Mdi.trashCanOutline, size: 20, color: c.accent),
              danger: true,
              value: _wiping ? 'Deleting…' : null,
              onTap: (files.isEmpty || _wiping) ? null : () => _handleDeleteAll(files),
            ),
          ],
        ),
        const GroupLabel('Scanning'),
        GroupCard(
          children: [
            ListRow(
              title: 'Make scans searchable',
              subtitle:
                  'Reads text when saving a scan so it can be searched and copied offline.',
              leading: MdiIcon(Mdi.textRecognition, size: 20, color: c.accent),
              onTap: () => widget.appState.setScanSearchable(!widget.appState.scanSearchable),
              trailing: Switch(
                value: widget.appState.scanSearchable,
                activeThumbColor: c.accent,
                onChanged: widget.appState.setScanSearchable,
              ),
            ),
          ],
        ),
        const GroupLabel('Google Drive'),
        GroupCard(
          children: [
            ListRow(
              title: 'Sync PDFs with Google Drive',
              subtitle: bState.enabled
                  ? (bState.email ?? 'Signed in')
                  : 'Keeps your PDFs and folders synced across Android, iOS, Mac & Linux.',
              leading: MdiIcon(Mdi.googleDrive, size: 20, color: c.accent),
              trailing: _driveBusy
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                    )
                  : Switch(
                      value: bState.enabled,
                      activeThumbColor: c.accent,
                      onChanged: (on) {
                        if (on) {
                          _connectDrive();
                        } else {
                          _disableDrive();
                        }
                      },
                    ),
            ),
            if (bState.enabled) ...[
              ListRow(
                title: 'Status',
                leading: MdiIcon(Mdi.cloudSyncOutline, size: 20, color: c.accent),
                value: status,
              ),
              ListRow(
                title: 'Sync now',
                leading: MdiIcon(Mdi.sync, size: 20, color: c.accent),
                onTap: backup.syncing ? null : () => backup.syncNow(),
              ),
              ListRow(
                title: 'Change account',
                subtitle: 'Sync with a different Google account',
                leading: MdiIcon(Mdi.accountSwitchOutline, size: 20, color: c.accent),
                onTap: _driveBusy ? null : _connectDrive,
              ),
            ],
          ],
        ),
        if (_driveError.isNotEmpty || (!backup.syncing && (bState.error ?? '').isNotEmpty))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _driveError.isNotEmpty ? _driveError : (bState.error ?? ''),
              style: AppType.small(c.accent),
            ),
          ),
        const GroupLabel('Privacy'),
        GroupCard(
          children: [
            ListRow(
              title: 'Processed on your device',
              subtitle:
                  'Every tool runs locally on Android, iOS, macOS, and Linux. Files leave only if you enable Google Drive sync.',
              leading: MdiIcon(Mdi.cellphoneLock, size: 20, color: c.accent),
            ),
            ListRow(
              title: 'No account needed, no tracking',
              subtitle: 'No sign-up, no analytics, no ads.',
              leading: MdiIcon(Mdi.accountOffOutline, size: 20, color: c.accent),
            ),
            ListRow(
              title: 'Works offline',
              subtitle: 'All PDF tools work without an internet connection.',
              leading: MdiIcon(Mdi.airplane, size: 20, color: c.accent),
            ),
          ],
        ),
        const GroupLabel('About'),
        GroupCard(
          children: [
            ListRow(
              title: 'App',
              value: 'ProCscTools 3.0.0',
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: Image.asset(
                  'assets/icon/app_icon.jpg',
                  width: 24,
                  height: 24,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            ListRow(
              title: 'PDF engine',
              value: 'PDFium (pdfrx) + Dart PDF',
              leading: MdiIcon(Mdi.codeTags, size: 20, color: c.accent),
            ),
            ListRow(
              title: 'Privacy Policy & Terms',
              chevron: true,
              leading: MdiIcon(Mdi.shieldCheckOutline, size: 20, color: c.accent),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ConsentScreen(
                    appState: widget.appState,
                    onClose: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
            ),
            ListRow(
              title: 'Send feedback',
              subtitle: 'Tell us what to fix or add.',
              leading: MdiIcon(Mdi.messageTextOutline, size: 20, color: c.accent),
              trailing: MdiIcon(Mdi.openInNew, size: 18, color: c.faint),
              onTap: () =>
                  PlatformFiles.openUrl('https://forms.gle/Fc3RHMTXAiA8fT5VA'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _themeCard(AppPalette c, ThemePref pref, String label) {
    final on = widget.appState.themePref == pref;
    return TapBounce(
      scaleTo: 0.95,
      onTap: () => widget.appState.setTheme(pref),
      child: Column(
        children: [
          Container(
            height: 84,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.control),
              border: Border.all(
                color: on ? c.accent : c.lineStrong,
                width: on ? 2.5 : 1,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.control - 2),
              child: pref == ThemePref.system
                  ? Row(
                      children: [
                        Expanded(child: _miniPreview(lightPalette)),
                        Expanded(child: _miniPreview(darkPalette)),
                      ],
                    )
                  : _miniPreview(
                      pref == ThemePref.light ? lightPalette : darkPalette,
                    ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: on ? AppType.label(c.ink) : AppType.small(c.sub),
          ),
        ],
      ),
    );
  }

  Widget _miniPreview(AppPalette p) {
    return Container(
      color: p.bg,
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 6,
            width: 44,
            decoration: BoxDecoration(
              color: p.ink,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 5),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: p.hero,
                ),
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Center(
            child: Container(
              height: 7,
              width: 52,
              decoration: BoxDecoration(
                color: p.panel,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _connectDrive() async {
    setState(() {
      _driveBusy = true;
      _driveError = '';
    });
    try {
      await widget.appState.backup.connect();
    } catch (e) {
      setState(() => _driveError = e.toString());
    } finally {
      if (mounted) setState(() => _driveBusy = false);
    }
  }

  Future<void> _disableDrive() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Turn off Drive sync?',
      message:
          'ProCscTools signs out of Google Drive. Your files stay on this device and in Drive, but stop syncing.',
      confirmLabel: 'Turn off',
    );
    if (!ok) return;
    setState(() => _driveBusy = true);
    await widget.appState.backup.disable();
    if (mounted) setState(() => _driveBusy = false);
  }

  Future<void> _handleDeleteAll(List<SavedFile> files) async {
    final backup = widget.appState.backup;
    final paths = files.map((f) => f.path).toList();
    if (backup.hasDriveCopies(paths)) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete all saved files?'),
          content: Text(
            '${pluralize(files.length, 'file')} in ProCscTools. They are also in your Google Drive.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                backup.keepInDriveOnly(paths);
                widget.appState.storage.clearFiles();
              },
              child: const Text('Delete from device only'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                final ok = await showConfirmDialog(
                  context,
                  title: 'Delete from device and Drive?',
                  message:
                      'All saved files and Drive copies will move to Drive Trash for 30 days.',
                  confirmLabel: 'Delete all',
                  danger: true,
                  requireTyping: 'confirm',
                );
                if (!ok) return;
                setState(() => _wiping = true);
                try {
                  await backup.deleteEverything();
                } catch (e) {
                  backup.updateState((s) => s.copyWith(error: backup.describeError(e)));
                } finally {
                  if (mounted) setState(() => _wiping = false);
                }
              },
              child: const Text('Delete from both'),
            ),
          ],
        ),
      );
      return;
    }

    final ok = await showConfirmDialog(
      context,
      title: 'Delete all saved files?',
      message: '${pluralize(files.length, 'file')} made in ProCscTools will be removed.',
      confirmLabel: 'Delete all',
      danger: true,
      requireTyping: 'confirm',
    );
    if (ok) widget.appState.storage.clearFiles();
  }
}
