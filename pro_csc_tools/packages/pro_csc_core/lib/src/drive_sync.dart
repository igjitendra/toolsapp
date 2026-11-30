import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'geometry.dart';
import 'models.dart';
import 'pure_ops.dart';
import 'storage.dart';

const String driveRootFolderName = 'ProCscTools';
const String driveFolderMime = 'application/vnd.google-apps.folder';

class DriveError implements Exception {
  final int status;
  final String body;
  const DriveError(this.status, this.body);
  @override
  String toString() => 'Google Drive error $status: ${body.substring(0, math.min(200, body.length))}';
}

class DriveItem {
  final String id;
  final String name;
  final String mime;
  final int size;
  final String? md5;
  final String modifiedTime;
  const DriveItem({
    required this.id,
    required this.name,
    required this.mime,
    required this.size,
    this.md5,
    required this.modifiedTime,
  });
}

abstract class DriveApi {
  Future<String> ensureRoot(String token, String? knownId);
  Future<List<DriveItem>> listChildren(String token, String parentId);
  Future<String> createFolder(String token, String parentId, String name);
  Future<(String id, String modifiedTime)> uploadFile(
    String token,
    File file,
    String name,
    String parentId, {
    String? existingId,
    String mime = 'application/pdf',
  });
  Future<Uint8List> downloadBytes(String token, String fileId);
  Future<(String id, String modifiedTime)> moveAndRename(
    String token,
    String fileId,
    String newName,
    String addParent,
    String removeParent,
  );
  Future<void> renameItem(String token, String itemId, String newName);
  Future<void> trashItem(String token, String itemId);
}

class HttpDriveApi implements DriveApi {
  static const _api = 'https://www.googleapis.com/drive/v3';
  static const _upload = 'https://www.googleapis.com/upload/drive/v3';
  final http.Client _client;

  HttpDriveApi([http.Client? client]) : _client = client ?? http.Client();

  Map<String, String> _headers(String token, [String? contentType]) => {
        'Authorization': 'Bearer $token',
        if (contentType != null) 'Content-Type': contentType,
      };

  Map<String, Object?> _decodeJson(http.Response res) {
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw DriveError(res.statusCode, res.body);
    }
    if (res.body.trim().isEmpty) return const {};
    return (jsonDecode(res.body) as Map).cast<String, Object?>();
  }

  @override
  Future<String> ensureRoot(String token, String? knownId) async {
    if (knownId != null) {
      try {
        final res = await _client.get(
          Uri.parse('$_api/files/$knownId?fields=id,trashed'),
          headers: _headers(token),
        );
        final json = _decodeJson(res);
        if (json['trashed'] != true) return knownId;
      } on DriveError catch (e) {
        if (e.status != 404) rethrow;
      }
    }
    final q = Uri.encodeQueryComponent(
      "name='$driveRootFolderName' and mimeType='$driveFolderMime' and 'root' in parents and trashed=false",
    );
    final searchRes = await _client.get(
      Uri.parse('$_api/files?q=$q&fields=files(id)'),
      headers: _headers(token),
    );
    final files = (_decodeJson(searchRes)['files'] as List?) ?? const [];
    if (files.isNotEmpty) {
      return ((files.first as Map)['id'] as String);
    }
    final createRes = await _client.post(
      Uri.parse('$_api/files?fields=id'),
      headers: _headers(token, 'application/json'),
      body: jsonEncode({'name': driveRootFolderName, 'mimeType': driveFolderMime}),
    );
    return _decodeJson(createRes)['id'] as String;
  }

  @override
  Future<List<DriveItem>> listChildren(String token, String parentId) async {
    final q = Uri.encodeQueryComponent("'$parentId' in parents and trashed=false");
    final out = <DriveItem>[];
    var page = '';
    do {
      final url =
          '$_api/files?q=$q&pageSize=1000&fields=nextPageToken,files(id,name,mimeType,size,md5Checksum,modifiedTime)'
          '${page.isNotEmpty ? '&pageToken=$page' : ''}';
      final res = await _client.get(Uri.parse(url), headers: _headers(token));
      final json = _decodeJson(res);
      final files = (json['files'] as List?) ?? const [];
      for (final raw in files) {
        final f = (raw as Map).cast<String, Object?>();
        out.add(
          DriveItem(
            id: (f['id'] as String?) ?? '',
            name: (f['name'] as String?) ?? '',
            mime: (f['mimeType'] as String?) ?? '',
            size: int.tryParse('${f['size'] ?? 0}') ?? 0,
            md5: (f['md5Checksum'] as String?)?.isNotEmpty == true
                ? f['md5Checksum'] as String
                : null,
            modifiedTime: (f['modifiedTime'] as String?) ?? '',
          ),
        );
      }
      page = (json['nextPageToken'] as String?) ?? '';
    } while (page.isNotEmpty);
    return out;
  }

  @override
  Future<String> createFolder(String token, String parentId, String name) async {
    final res = await _client.post(
      Uri.parse('$_api/files?fields=id'),
      headers: _headers(token, 'application/json'),
      body: jsonEncode({
        'name': name,
        'mimeType': driveFolderMime,
        'parents': [parentId],
      }),
    );
    return _decodeJson(res)['id'] as String;
  }

  @override
  Future<(String, String)> uploadFile(
    String token,
    File file,
    String name,
    String parentId, {
    String? existingId,
    String mime = 'application/pdf',
  }) async {
    var id = existingId;
    if (id == null) {
      final metaRes = await _client.post(
        Uri.parse('$_api/files?fields=id'),
        headers: _headers(token, 'application/json'),
        body: jsonEncode({
          'name': name,
          'mimeType': mime,
          'parents': [parentId],
        }),
      );
      id = _decodeJson(metaRes)['id'] as String;
    }
    final bytes = await file.readAsBytes();
    final uploadRes = await _client.patch(
      Uri.parse('$_upload/files/$id?uploadType=media&fields=id,modifiedTime,size'),
      headers: _headers(token, mime),
      body: bytes,
    );
    final json = _decodeJson(uploadRes);
    return (json['id'] as String, json['modifiedTime'] as String);
  }

  @override
  Future<Uint8List> downloadBytes(String token, String fileId) async {
    final res = await _client.get(
      Uri.parse('$_api/files/$fileId?alt=media'),
      headers: _headers(token),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw DriveError(res.statusCode, res.body);
    }
    return res.bodyBytes;
  }

  @override
  Future<(String, String)> moveAndRename(
    String token,
    String fileId,
    String newName,
    String addParent,
    String removeParent,
  ) async {
    final res = await _client.patch(
      Uri.parse(
        '$_api/files/$fileId?fields=id,modifiedTime&addParents=$addParent&removeParents=$removeParent',
      ),
      headers: _headers(token, 'application/json'),
      body: jsonEncode({'name': newName}),
    );
    final json = _decodeJson(res);
    return (json['id'] as String, json['modifiedTime'] as String);
  }

  @override
  Future<void> renameItem(String token, String itemId, String newName) async {
    final res = await _client.patch(
      Uri.parse('$_api/files/$itemId'),
      headers: _headers(token, 'application/json'),
      body: jsonEncode({'name': newName}),
    );
    _decodeJson(res);
  }

  @override
  Future<void> trashItem(String token, String itemId) async {
    try {
      final res = await _client.patch(
        Uri.parse('$_api/files/$itemId'),
        headers: _headers(token, 'application/json'),
        body: jsonEncode({'trashed': true}),
      );
      _decodeJson(res);
    } on DriveError catch (e) {
      if (e.status != 404) rethrow;
    }
  }
}

abstract class DriveTokenProvider {
  Future<String> chooseAccount();
  Future<String> getToken(String email, {required bool interactive});
  Future<void> revokeAndClear(String email);
}

class _RemoteEntry {
  final String id;
  final int size;
  final String? md5;
  final String modified;
  final String parent;
  _RemoteEntry(this.id, this.size, this.md5, this.modified, this.parent);
}

class _LocalEntry {
  final File file;
  final int size;
  final int modified;
  _LocalEntry(this.file, this.size, this.modified);
}

/// Three-way Google Drive sync manager (phone <-> Drive <-> last-sync state).
class DriveSyncManager {
  final StorageManager storage;
  final DriveApi api;
  final DriveTokenProvider auth;
  void Function()? onStateChanged;

  BackupState state = const BackupState();
  bool syncing = false;
  (String email, DriveListing listing)? _cachedListing;
  Future<void>? _running;
  bool _again = false;
  Timer? _debounce;
  final Map<String, SyncedEntry> _justDownloaded = {};

  DriveSyncManager({
    required this.storage,
    required this.api,
    required this.auth,
  }) {
    state = _readState();
  }

  File get _stateFile => File(p.join(storage.baseDir.path, 'drive-backup.json'));

  BackupState _readState() {
    try {
      if (!_stateFile.existsSync()) return const BackupState();
      return BackupState.fromJson(
        (jsonDecode(_stateFile.readAsStringSync()) as Map).cast<String, Object?>(),
      );
    } catch (_) {
      return const BackupState();
    }
  }

  void updateState(BackupState Function(BackupState) fn) {
    state = fn(state);
    try {
      _stateFile.writeAsStringSync(jsonEncode(state.toJson()));
    } catch (_) {}
    onStateChanged?.call();
  }

  static bool isPdfName(String name) => name.toLowerCase().endsWith('.pdf');

  static (String, String) splitRel(String rel) {
    final idx = rel.indexOf('/');
    return idx < 0 ? ('', rel) : (rel.substring(0, idx), rel.substring(idx + 1));
  }

  File _localFile(String rel) {
    final (dir, name) = splitRel(rel);
    return dir.isEmpty
        ? File(p.join(storage.rootFolder.path, name))
        : File(p.join(storage.rootFolder.path, dir, name));
  }

  String _relOf(String path) {
    final root = storage.rootFolder.path + Platform.pathSeparator;
    if (!path.startsWith(root)) return '';
    return path.substring(root.length).replaceAll(Platform.pathSeparator, '/');
  }

  String _relOfDrive(DriveFile f) =>
      f.folder.isNotEmpty ? '${f.folder}/${f.name}' : f.name;

  bool hasDriveCopies(List<String> paths) =>
      state.enabled && paths.any((p) => state.entries.containsKey(_relOf(p)));

  void keepInDriveOnly(List<String> paths) {
    updateState((x) {
      final entries = Map<String, SyncedEntry>.from(x.entries);
      final driveOnly = Map<String, bool>.from(x.driveOnly);
      for (final rel in paths.map(_relOf)) {
        if (entries.remove(rel) != null) driveOnly[rel] = true;
      }
      return x.copyWith(entries: entries, driveOnly: driveOnly);
    });
  }

  bool isOnPhone(DriveFile f) => state.entries.containsKey(_relOfDrive(f));

  bool isWaitingUpload(String path, String name) =>
      state.enabled && isPdfName(name) && !state.entries.containsKey(_relOf(path));

  DriveListing? cachedListing() =>
      (state.enabled && _cachedListing?.$1 == state.email)
          ? _cachedListing?.$2
          : null;

  void syncSoon() {
    if (!state.enabled) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () {
      syncNow();
    });
  }

  Future<void> syncNow() {
    final existing = _running;
    if (existing != null) {
      _again = true;
      return existing;
    }
    final fut = _runLoop();
    _running = fut;
    return fut;
  }

  Future<void> _runLoop() async {
    try {
      do {
        _again = false;
        await _syncOnce();
      } while (_again);
    } finally {
      _running = null;
      syncing = false;
      onStateChanged?.call();
    }
  }

  Future<void> _syncOnce() async {
    final email = state.email;
    if (!state.enabled || email == null) return;
    syncing = true;
    onStateChanged?.call();

    void mine(BackupState Function(BackupState) fn) {
      updateState((x) => x.email == email ? fn(x) : x);
    }

    try {
      final token = await auth.getToken(email, interactive: false);
      await _reconcile(token, email, mine);
      mine(
        (x) => x.copyWith(
          lastSync: DateTime.now().millisecondsSinceEpoch,
          clearError: true,
        ),
      );
    } catch (e) {
      mine((x) => x.copyWith(error: describeError(e)));
    }
    storage.refreshOnly();
  }

  Future<void> _reconcile(
    String token,
    String email,
    void Function(BackupState Function(BackupState)) mine,
  ) async {
    _justDownloaded.clear();
    final s = state;
    final rootId = await api.ensureRoot(token, s.folderId);
    final fresh = rootId != s.folderId;
    if (fresh) {
      mine(
        (x) => x.copyWith(
          folderId: rootId,
          entries: const {},
          folders: const {},
          driveOnly: const {},
        ),
      );
    }

    final entries = fresh ? <String, SyncedEntry>{} : Map<String, SyncedEntry>.from(s.entries);
    final syncedFolders = fresh ? <String, String>{} : Map<String, String>.from(s.folders);
    final driveOnly = fresh ? <String, bool>{} : Map<String, bool>.from(s.driveOnly);
    final cleared = <String>{};

    void save() {
      mine((x) {
        _justDownloaded.forEach((rel, link) {
          entries[rel] = link;
          driveOnly.remove(rel);
        });
        for (final rel in x.driveOnly.keys) {
          if (_justDownloaded.containsKey(rel) || cleared.contains(rel)) continue;
          driveOnly[rel] = true;
          entries.remove(rel);
        }
        return x.copyWith(
          entries: Map<String, SyncedEntry>.from(entries),
          folders: Map<String, String>.from(syncedFolders),
          driveOnly: Map<String, bool>.from(driveOnly),
        );
      });
    }

    final remote = <String, _RemoteEntry>{};
    final remoteFolders = <String, String>{};
    for (final item in await api.listChildren(token, rootId)) {
      if (item.mime == driveFolderMime) {
        remoteFolders.putIfAbsent(item.name, () => item.id);
      } else if (isPdfName(item.name) && !remote.containsKey(item.name)) {
        remote[item.name] =
            _RemoteEntry(item.id, item.size, item.md5, item.modifiedTime, rootId);
      }
    }
    for (final entry in remoteFolders.entries.toList()) {
      for (final item in await api.listChildren(token, entry.value)) {
        final rel = '${entry.key}/${item.name}';
        if (item.mime != driveFolderMime && isPdfName(item.name) && !remote.containsKey(rel)) {
          remote[rel] =
              _RemoteEntry(item.id, item.size, item.md5, item.modifiedTime, entry.value);
        }
      }
    }

    final (localFiles, localFolders) = _scanLocal();

    for (final folder in {...localFolders, ...remoteFolders.keys, ...syncedFolders.keys}) {
      final onPhone = localFolders.contains(folder);
      final inDrive = remoteFolders.containsKey(folder);
      if (onPhone && !inDrive && !syncedFolders.containsKey(folder)) {
        final id = await api.createFolder(token, rootId, folder);
        remoteFolders[folder] = id;
        syncedFolders[folder] = id;
      } else if (onPhone && inDrive) {
        syncedFolders[folder] = remoteFolders[folder]!;
      }
    }
    save();

    Future<String> parentFor(String rel) async {
      final folder = splitRel(rel).$1;
      if (folder.isEmpty) return rootId;
      if (remoteFolders.containsKey(folder)) return remoteFolders[folder]!;
      final id = await api.createFolder(token, rootId, folder);
      remoteFolders[folder] = id;
      syncedFolders[folder] = id;
      return id;
    }

    void record(String rel, String id, String driveModified, File f) {
      final st = f.statSync();
      entries[rel] = SyncedEntry(
        id: id,
        driveModified: driveModified,
        localModified: st.modified.millisecondsSinceEpoch,
        size: st.size,
      );
      final prev = remote[rel];
      remote[rel] = _RemoteEntry(id, st.size, prev?.md5, driveModified, prev?.parent ?? '');
      save();
    }

    bool localChanged(String rel) {
      final l = localFiles[rel]!;
      final e = entries[rel]!;
      return l.modified != e.localModified || l.size != e.size;
    }

    // Drive-side renames/moves.
    final remoteById = {for (final kv in remote.entries) kv.value.id: kv.key};
    for (final kv in entries.entries.toList()) {
      final rel = kv.key;
      final e = kv.value;
      final now = remoteById[e.id];
      if (now == null ||
          now == rel ||
          remote.containsKey(rel) ||
          localFiles.containsKey(now) ||
          !localFiles.containsKey(rel) ||
          localChanged(rel)) {
        continue;
      }
      final src = localFiles[rel]!.file;
      final dest = _localFile(now);
      dest.parent.createSync(recursive: true);
      src.renameSync(dest.path);
      final st = dest.statSync();
      localFiles.remove(rel);
      localFiles[now] = _LocalEntry(dest, st.size, st.modified.millisecondsSinceEpoch);
      entries.remove(rel);
      record(now, e.id, remote[now]!.modified, dest);
    }

    // Phone-side renames/moves matched by MD5 + size.
    final gone = entries.entries
        .where((kv) =>
            !localFiles.containsKey(kv.key) &&
            !_justDownloaded.containsKey(kv.key) &&
            remote[kv.key]?.md5 != null)
        .toList();
    for (final kv in localFiles.entries.toList()) {
      final rel = kv.key;
      final l = kv.value;
      if (entries.containsKey(rel) || remote.containsKey(rel)) continue;
      final sum = md5Hex(l.file.readAsBytesSync());
      final same = gone
          .where((g) => g.value.size == l.size && remote[g.key]?.md5 == sum)
          .toList();
      if (same.isEmpty) continue;
      final match = same.firstWhere(
        (g) => splitRel(g.key).$2 == splitRel(rel).$2,
        orElse: () => same.first,
      );
      gone.remove(match);
      final oldRel = match.key;
      final e = match.value;
      final parent = await parentFor(rel);
      final oldParent = remote[oldRel]!.parent;
      final (_, mod) = await api.moveAndRename(
        token,
        e.id,
        splitRel(rel).$2,
        parent,
        oldParent,
      );
      remote.remove(oldRel);
      remote[rel] = _RemoteEntry(e.id, l.size, null, mod, parent);
      entries.remove(oldRel);
      record(rel, e.id, mod, l.file);
    }

    final missingInDrive =
        entries.keys.where((k) => !remote.containsKey(k) && localFiles.containsKey(k)).toList();
    final allowDriveDeletes = missingInDrive.length <= math.max(5, entries.length ~/ 2);

    final allKeys = {
      ...localFiles.keys,
      ...remote.keys,
      ...entries.keys,
      ...driveOnly.keys,
    };

    for (final rel in allKeys) {
      if (state.email != email) return;
      if (_justDownloaded.containsKey(rel)) continue;
      final l = localFiles[rel];
      final r = remote[rel];
      final e = entries[rel];

      if (driveOnly[rel] == true) {
        if (l != null || r == null) {
          driveOnly.remove(rel);
          cleared.add(rel);
        }
        if (l == null) {
          save();
          continue;
        }
      }

      if (l != null && r != null && e != null) {
        final phoneEdit = localChanged(rel);
        final driveEdit = r.modified != e.driveModified;
        if (phoneEdit && driveEdit) {
          await _downloadTo(
            token,
            r.id,
            _localFile(_conflictName(rel, localFiles.keys.toSet())),
            r.modified,
          );
          final (id, mod) = await api.uploadFile(
            token,
            l.file,
            splitRel(rel).$2,
            r.parent,
            existingId: r.id,
          );
          record(rel, id, mod, l.file);
        } else if (phoneEdit) {
          final (id, mod) = await api.uploadFile(
            token,
            l.file,
            splitRel(rel).$2,
            r.parent,
            existingId: r.id,
          );
          record(rel, id, mod, l.file);
        } else if (driveEdit) {
          await _downloadTo(token, r.id, l.file, r.modified);
          record(rel, r.id, r.modified, _localFile(rel));
        }
      } else if (l != null && r != null) {
        if (l.size == r.size &&
            (r.md5 == null || r.md5 == md5Hex(l.file.readAsBytesSync()))) {
          record(rel, r.id, r.modified, l.file);
        } else {
          await _downloadTo(
            token,
            r.id,
            _localFile(_conflictName(rel, localFiles.keys.toSet())),
            r.modified,
          );
          final (id, mod) = await api.uploadFile(
            token,
            l.file,
            splitRel(rel).$2,
            r.parent,
            existingId: r.id,
          );
          record(rel, id, mod, l.file);
        }
      } else if (l != null && e != null) {
        if (!allowDriveDeletes) continue;
        if (localChanged(rel)) {
          final (id, mod) = await api.uploadFile(
            token,
            l.file,
            splitRel(rel).$2,
            await parentFor(rel),
          );
          record(rel, id, mod, l.file);
        } else {
          l.file.deleteSync();
          entries.remove(rel);
          save();
        }
      } else if (l != null) {
        final (id, mod) = await api.uploadFile(
          token,
          l.file,
          splitRel(rel).$2,
          await parentFor(rel),
        );
        record(rel, id, mod, l.file);
      } else if (r != null && e != null) {
        if (state.driveOnly[rel] == true) {
          driveOnly[rel] = true;
          entries.remove(rel);
          save();
        } else if (r.modified != e.driveModified) {
          await _downloadTo(token, r.id, _localFile(rel), r.modified);
          record(rel, r.id, r.modified, _localFile(rel));
        } else {
          await api.trashItem(token, r.id);
          remote.remove(rel);
          entries.remove(rel);
          save();
        }
      } else if (r != null) {
        driveOnly[rel] = true;
        save();
      } else {
        entries.remove(rel);
        save();
      }
    }

    final (afterFiles, afterFolders) = _scanLocal();
    for (final kv in syncedFolders.entries.toList()) {
      final folder = kv.key;
      final id = kv.value;
      final onPhone = afterFolders.contains(folder);
      final inDrive = remoteFolders.containsKey(folder);
      final hasFiles = afterFiles.keys.any((rel) => splitRel(rel).$1 == folder);
      if (onPhone && !inDrive && !hasFiles) {
        final dir = Directory(p.join(storage.rootFolder.path, folder));
        if (dir.existsSync()) dir.deleteSync(recursive: true);
        syncedFolders.remove(folder);
      } else if (!onPhone && inDrive && !hasFiles) {
        final tracked = {...entries.keys, ...driveOnly.keys}
            .any((rel) => splitRel(rel).$1 == folder);
        if (!tracked) {
          await api.trashItem(token, id);
          remoteFolders.remove(folder);
          syncedFolders.remove(folder);
        }
      } else if (!onPhone && !inDrive) {
        syncedFolders.remove(folder);
      }
    }

    _remember(
      email,
      DriveListing(
        remoteFolders.keys.toList(),
        remote.entries.map((kv) {
          final (folder, name) = splitRel(kv.key);
          final r = kv.value;
          return DriveFile(
            id: r.id,
            name: name,
            folder: folder,
            size: r.size,
            modified: _parseTime(r.modified),
            modifiedTime: r.modified,
          );
        }).toList(),
      ),
    );

    if (!allowDriveDeletes) {
      throw UserError(
        '${missingInDrive.length} PDFs are missing from Google Drive, so they were kept locally. Restore them from Drive Trash or delete them here to finish syncing.',
      );
    }
    save();
  }

  (Map<String, _LocalEntry>, Set<String>) _scanLocal() {
    final files = <String, _LocalEntry>{};
    final folders = <String>{};
    for (final entity in storage.rootFolder.listSync()) {
      if (entity is File && isPdfName(p.basename(entity.path))) {
        final st = entity.statSync();
        files[p.basename(entity.path)] = _LocalEntry(
          entity,
          st.size,
          st.modified.millisecondsSinceEpoch,
        );
      } else if (entity is Directory) {
        final folder = p.basename(entity.path);
        folders.add(folder);
        for (final f in entity.listSync().whereType<File>()) {
          if (isPdfName(p.basename(f.path))) {
            final st = f.statSync();
            files['$folder/${p.basename(f.path)}'] = _LocalEntry(
              f,
              st.size,
              st.modified.millisecondsSinceEpoch,
            );
          }
        }
      }
    }
    return (files, folders);
  }

  Future<void> _downloadTo(
    String token,
    String id,
    File dest,
    String modifiedIso,
  ) async {
    dest.parent.createSync(recursive: true);
    final bytes = await api.downloadBytes(token, id);
    await dest.writeAsBytes(bytes);
    final ms = _parseTime(modifiedIso);
    if (ms > 0) {
      try {
        dest.setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(ms));
      } catch (_) {}
    }
  }

  String _conflictName(String rel, Set<String> taken) {
    final base = stripPdfExt(rel);
    var i = 1;
    while (true) {
      final candidate = '$base (Drive copy${i > 1 ? ' $i' : ''}).pdf';
      if (!taken.contains(candidate) && !_localFile(candidate).existsSync()) {
        return candidate;
      }
      i++;
    }
  }

  int _parseTime(String iso) =>
      DateTime.tryParse(iso)?.millisecondsSinceEpoch ?? 0;

  void _remember(String email, DriveListing data) {
    final folders = data.folders.toSet().toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final files = [...data.files]..sort((a, b) => b.modified.compareTo(a.modified));
    _cachedListing = (email, DriveListing(folders, files));
  }

  Future<void> connect() async {
    final email = await auth.chooseAccount();
    await auth.getToken(email, interactive: true);
    final prev = state;
    final same = prev.enabled && prev.email?.toLowerCase() == email.toLowerCase();
    if (prev.email != null && !same) {
      await auth.revokeAndClear(prev.email!);
    }
    updateState(
      (_) => same
          ? prev.copyWith(clearError: true)
          : BackupState(enabled: true, email: email),
    );
    await syncNow();
  }

  Future<void> disable() async {
    final email = state.email;
    updateState((_) => const BackupState());
    _cachedListing = null;
    if (email != null) await auth.revokeAndClear(email);
  }

  Future<DriveListing> list() async {
    final email = state.email;
    if (!state.enabled || email == null) {
      failUser('Google Drive sync is off.');
    }
    final token = await auth.getToken(email, interactive: false);
    final rootId = await api.ensureRoot(token, state.folderId);
    final files = <DriveFile>[];
    final folders = <String>[];
    for (final item in await api.listChildren(token, rootId)) {
      if (item.mime == driveFolderMime) {
        folders.add(item.name);
        for (final f in await api.listChildren(token, item.id)) {
          if (f.mime != driveFolderMime && isPdfName(f.name)) {
            files.add(
              DriveFile(
                id: f.id,
                name: f.name,
                folder: item.name,
                size: f.size,
                modified: _parseTime(f.modifiedTime),
                modifiedTime: f.modifiedTime,
              ),
            );
          }
        }
      } else if (isPdfName(item.name)) {
        files.add(
          DriveFile(
            id: item.id,
            name: item.name,
            folder: '',
            size: item.size,
            modified: _parseTime(item.modifiedTime),
            modifiedTime: item.modifiedTime,
          ),
        );
      }
    }
    _remember(email, DriveListing(folders, files));
    return _cachedListing!.$2;
  }

  Future<void> downloadToPhone(
    List<DriveFile> files,
    void Function(int done) onProgress,
  ) async {
    final email = state.email;
    if (!state.enabled || email == null) {
      failUser('Google Drive sync is off.');
    }
    final token = await auth.getToken(email, interactive: false);
    var done = 0;
    for (final f in files) {
      final rel = _relOfDrive(f);
      final dest = _localFile(rel);
      if (!dest.existsSync()) {
        await _downloadTo(token, f.id, dest, f.modifiedTime);
        final st = dest.statSync();
        final link = SyncedEntry(
          id: f.id,
          driveModified: f.modifiedTime,
          localModified: st.modified.millisecondsSinceEpoch,
          size: st.size,
        );
        updateState(
          (x) => x.email != email
              ? x
              : x.copyWith(
                  driveOnly: Map<String, bool>.from(x.driveOnly)..remove(rel),
                  entries: {...x.entries, rel: link},
                ),
        );
        _justDownloaded[rel] = link;
      }
      onProgress(++done);
    }
    storage.refreshOnly();
  }

  Future<PickedFile> fetchTemp(DriveFile f) async {
    final email = state.email;
    if (!state.enabled || email == null) {
      failUser('Google Drive sync is off.');
    }
    final token = await auth.getToken(email, interactive: false);
    final dest = File(
      p.join(storage.cacheDir.path, 'drive', f.id, cleanFileName(f.name)),
    );
    final stale = !dest.existsSync() ||
        dest.lengthSync() != f.size ||
        (dest.lastModifiedSync().millisecondsSinceEpoch - f.modified).abs() > 1000;
    if (stale) await _downloadTo(token, f.id, dest, f.modifiedTime);
    return PickedFile(name: f.name, path: dest.path, size: dest.lengthSync());
  }

  Future<void> saveCopy(SavedFile f, String mime) async {
    final email = state.email;
    if (!state.enabled || email == null) {
      failUser('Google Drive sync is off.');
    }
    final token = await auth.getToken(email, interactive: false);
    final rootId = await api.ensureRoot(token, state.folderId);
    await api.uploadFile(token, File(f.path), f.name, rootId, mime: mime);
  }

  Future<void> renameFolder(String oldName, String typed) async {
    final email = state.email;
    if (!state.enabled || email == null) failUser('Google Drive sync is off.');
    final name = cleanFileName(typed);
    if (name.isEmpty || name == oldName) return;
    final token = await auth.getToken(email, interactive: false);
    final rootId = await api.ensureRoot(token, state.folderId);
    final children = await api.listChildren(token, rootId);
    final driveFolders = {
      for (final c in children)
        if (c.mime == driveFolderMime) c.name: c.id,
    };
    if (driveFolders.containsKey(name)) {
      failUser('A folder named "$name" already exists.');
    }
    final id = driveFolders[oldName];
    if (id == null) failUser('This folder is no longer in Drive.');
    await api.renameItem(token, id, name);
    final oldDir = Directory(p.join(storage.rootFolder.path, oldName));
    final newDir = Directory(p.join(storage.rootFolder.path, name));
    if (oldDir.existsSync() && !newDir.existsSync()) {
      oldDir.renameSync(newDir.path);
      storage.relinkScanFolder(oldDir.path, newDir.path);
    }
    String moveKey(String rel) {
      final (dir, file) = splitRel(rel);
      return dir == oldName ? '$name/$file' : rel;
    }

    updateState(
      (x) => x.email != email
          ? x
          : x.copyWith(
              entries: x.entries.map((k, v) => MapEntry(moveKey(k), v)),
              driveOnly: x.driveOnly.map((k, v) => MapEntry(moveKey(k), v)),
              folders: x.folders.map((k, v) => MapEntry(k == oldName ? name : k, v)),
            ),
    );
    storage.refreshOnly();
  }

  Future<void> deleteFolder(String name) async {
    final email = state.email;
    if (!state.enabled || email == null) failUser('Google Drive sync is off.');
    final token = await auth.getToken(email, interactive: false);
    final rootId = await api.ensureRoot(token, state.folderId);
    for (final c in await api.listChildren(token, rootId)) {
      if (c.mime == driveFolderMime && c.name == name) {
        await api.trashItem(token, c.id);
      }
    }
    final localDir = Directory(p.join(storage.rootFolder.path, name));
    if (localDir.existsSync()) localDir.deleteSync(recursive: true);
    updateState((x) {
      if (x.email != email) return x;
      return x.copyWith(
        entries: Map.fromEntries(
          x.entries.entries.where((kv) => splitRel(kv.key).$1 != name),
        ),
        driveOnly: Map.fromEntries(
          x.driveOnly.entries.where((kv) => splitRel(kv.key).$1 != name),
        ),
        folders: Map<String, String>.from(x.folders)..remove(name),
      );
    });
    storage.refreshOnly();
  }

  Future<void> deleteEverything() async {
    final email = state.email;
    if (!state.enabled || email == null) failUser('Google Drive sync is off.');
    final token = await auth.getToken(email, interactive: false);
    final rootId = await api.ensureRoot(token, state.folderId);
    for (final item in await api.listChildren(token, rootId)) {
      await api.trashItem(token, item.id);
    }
    updateState(
      (x) => x.email != email
          ? x
          : x.copyWith(entries: const {}, driveOnly: const {}, folders: const {}),
    );
    _cachedListing = (email, const DriveListing([], []));
    storage.clearFiles();
  }

  String describeError(Object e) {
    if (e is DriveError && e.status == 401) {
      return 'Google sign-in expired. Turn sync off and on again in Settings.';
    }
    if (e is DriveError && (e.status == 403 || e.status == 429)) {
      return 'Google Drive is limiting requests right now. Sync will try again later.';
    }
    if (e is DriveError) {
      return 'Google Drive had a problem (error ${e.status}). Sync will try again later.';
    }
    if (e is SocketException || e is http.ClientException) {
      return 'Could not reach Google Drive. Check your connection.';
    }
    return e.toString();
  }
}
