// Live2D pack storage for Tavern characters: a zip with the Live2D runtime
// (`runtime/`) and one character (`character/`), or a bare model folder zipped.
//
// `runtime/` is code, so it must match the pinned digest below; `character/` is
// data only (allow-listed extensions, no scripts or HTML), with bounded size
// and safe relative paths.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../pets/pet_name_alias.dart';

/// Pinned Live2D runtime digest (`runtime/live2dcubismcore.min.js` + framework).
const live2dRuntimeDigest = '20e4e35ce1de09bd9017197363a96afdb4d9fc045d574fb669ebf21b4bc92e81';

/// Optional bundled Live2D pack asset path when built with a bundled runtime.
const live2dBundledPack = 'assets/live2d/runtime.zip';

Future<bool> hasBundledLive2dPack([AssetBundle? bundle]) async {
  try {
    final manifest = await AssetManifest.loadFromAssetBundle(bundle ?? rootBundle);
    return manifest.listAssets().contains(live2dBundledPack);
  } on Object {
    return false;
  }
}

Future<Uint8List?> loadBundledLive2dPack([AssetBundle? bundle]) async {
  final assets = bundle ?? rootBundle;
  try {
    if (!await hasBundledLive2dPack(assets)) return null;
    final data = await assets.load(live2dBundledPack);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } on Object {
    return null;
  }
}

enum Live2dPackProblem {
  notAPack,
  unsafePath,
  tooLarge,
  forbiddenFile,
  runtimeMismatch,
  noRuntime,
  noModel,
  legacyModel,
  storage,
}

class Live2dPackException implements Exception {
  const Live2dPackException(this.problem, [this.detail, this.osErrorCode]);
  final Live2dPackProblem problem;
  final String? detail;
  final int? osErrorCode;

  @override
  String toString() => 'Live2dPackException(${problem.name}${detail == null ? '' : ': $detail'})';
}

const _maxBytes = 400 * 1024 * 1024;
const _maxFiles = 4000;
const _dataExtensions = {'.json', '.moc3', '.png', '.jpg', '.jpeg', '.webp', '.wav', '.mp3', '.txt', '.md'};

/// Over sorted `name\0sha256hex\n`.
String runtimeDigest(Map<String, String> sha256ByName) {
  final names = sha256ByName.keys.toList()..sort();
  return sha256.convert(utf8.encode([for (final n in names) '$n\u0000${sha256ByName[n]}\n'].join())).toString();
}

/// Whether [path] is a plain relative path with no way out of its folder.
bool isSafePackPath(String path) {
  if (path.isEmpty || path.contains('\\') || path.startsWith('/') || path.contains('\u0000')) return false;
  return path.split('/').every((part) => part.isNotEmpty && part != '.' && part != '..');
}

class Live2dPackStore {
  Live2dPackStore(this.root, {this.expectedRuntime = live2dRuntimeDigest});

  final Directory root;
  final String expectedRuntime;

  static final _roots = <String, _RootState>{};
  _RootState get _state => _roots.putIfAbsent(root.absolute.uri.normalizePath().toString(), _RootState.new);

  void Function() beforeChanges(Future<void> Function() stopReaders) {
    final state = _state;
    state.before.add(stopReaders);
    return () => state.before.remove(stopReaders);
  }

  Future<T> _exclusive<T>(Future<T> Function() body) {
    final state = _state;
    final run = state.queue.then((_) async {
      await _recover();
      return body();
    });
    state.queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<T> _change<T>(Future<T> Function() body) async {
    for (final hook in [..._state.before]) {
      try {
        await hook();
      } on Object {
        throw const Live2dPackException(Live2dPackProblem.storage, 'live2d_readers_busy');
      }
    }
    return body();
  }

  Future<void> _recover() async {
    final previous = Directory('${root.path}/pack.previous');
    if (await previous.exists()) {
      if (!await pack.exists()) {
        await _change(() => previous.rename(pack.path));
      } else {
        await _forget(previous);
      }
    }
    await _forget(Directory('${root.path}/pack.staging'));
    await _forget(Directory('${root.path}/pack.trash'));
  }

  Directory get pack => Directory('${root.path}/pack');

  Future<bool> installed() => _exclusive(
    () async =>
        await File('${pack.path}/runtime/live2dcubismcore.min.js').exists() &&
        await File('${pack.path}/character/index.json').exists(),
  );

  Future<void> install(String zip) => _exclusive(
    () => _change(() => compute(_install, (zip, root.path, expectedRuntime))),
  );

  Future<void> remove() => _exclusive(
    () => _change(() async {
      final trash = Directory('${root.path}/pack.trash');
      if (await trash.exists()) await trash.delete(recursive: true);
      final previous = Directory('${root.path}/pack.previous');
      if (await previous.exists()) await previous.delete(recursive: true);
      if (await pack.exists()) await pack.rename(trash.path);
      await _forget(trash);
    }),
  );
}

class _RootState {
  Future<void> queue = Future.value();
  final before = <Future<void> Function()>[];
}

Future<void> _install((String, String, String) args) async {
  final (zipPath, rootPath, expected) = args;
  final staging = Directory('$rootPath/pack.staging');
  final previous = Directory('$rootPath/pack.previous');
  final live = Directory('$rootPath/pack');
  InputFileStream? input;
  var succeeded = false;
  try {
    input = InputFileStream(zipPath);
    if (await staging.exists()) await staging.delete(recursive: true);
    await staging.create(recursive: true);

    final Archive archive;
    try {
      archive = ZipDecoder().decodeStream(input);
    } on Object {
      throw const Live2dPackException(Live2dPackProblem.notAPack);
    }

    bool junk(String name) => name.startsWith('__MACOSX/') || name.split('/').last == '.DS_Store';
    final files = archive.files.where((f) => f.isFile && !junk(f.name)).toList();
    if (files.isEmpty) throw const Live2dPackException(Live2dPackProblem.notAPack);
    if (files.length > _maxFiles) throw const Live2dPackException(Live2dPackProblem.tooLarge);

    final isPack = files.any((f) => f.name.startsWith('runtime/') || f.name.startsWith('character/'));
    final targets = <(ArchiveFile, String)>[];
    if (isPack) {
      for (final file in files) {
        targets.add((file, file.name));
      }
    } else {
      if (!files.any((f) => f.name.toLowerCase().endsWith('.model3.json'))) {
        final legacy = files.any((f) => f.name.toLowerCase().endsWith('.moc'));
        throw Live2dPackException(legacy ? Live2dPackProblem.legacyModel : Live2dPackProblem.noModel);
      }
      final tops = {for (final f in files) f.name.split('/').first};
      final strip = tops.length == 1 && files.every((f) => f.name.contains('/')) ? '${tops.single}/' : '';
      for (final file in files) {
        final name = file.name.substring(strip.length);
        if (!_dataExtensions.contains(_extension(name))) continue;
        targets.add((file, 'character/$name'));
      }
    }

    var declared = 0;
    final aliases = <String>{};
    final generatedNames = {
      for (final name in ['character/character.json', 'character/index.json']) petNameAlias(name): name,
    };
    for (final (file, name) in targets) {
      if (!isSafePackPath(name) || (!name.startsWith('runtime/') && !name.startsWith('character/'))) {
        throw Live2dPackException(Live2dPackProblem.unsafePath, file.name);
      }
      if (file.isSymbolicLink) throw Live2dPackException(Live2dPackProblem.forbiddenFile, file.name);
      final alias = petNameAlias(name);
      final generatedName = generatedNames[alias];
      if ((generatedName != null && name != generatedName) || !aliases.add(alias)) {
        throw const Live2dPackException(Live2dPackProblem.unsafePath);
      }
      if (name.startsWith('character/') && !_dataExtensions.contains(_extension(name))) {
        throw Live2dPackException(Live2dPackProblem.forbiddenFile, file.name);
      }
      declared += file.size;
      if (declared > _maxBytes) throw const Live2dPackException(Live2dPackProblem.tooLarge);
    }

    final runtimeHashes = <String, String>{};
    final characterFiles = <String>[];
    var written = 0;
    for (final (file, name) in targets) {
      final target = File('${staging.path}/$name');
      await target.parent.create(recursive: true);
      final output = OutputFileStream(target.path);
      try {
        file.writeContent(output);
      } on Object catch (error, stack) {
        try {
          await output.close();
        } on Object {
          // Best-effort cleanup after failed archive extraction.
        }
        if (error is FileSystemException) rethrow;
        Error.throwWithStackTrace(Live2dPackException(Live2dPackProblem.notAPack, file.name), stack);
      }
      await output.close();
      written += await target.length();
      if (written > _maxBytes) throw const Live2dPackException(Live2dPackProblem.tooLarge);
      if (name.startsWith('runtime/')) {
        runtimeHashes[name] = (await sha256.bind(target.openRead()).first).toString();
      } else {
        characterFiles.add(name.substring('character/'.length));
      }
    }

    if (runtimeHashes.isNotEmpty) {
      if (runtimeDigest(runtimeHashes) != expected) {
        throw const Live2dPackException(Live2dPackProblem.runtimeMismatch);
      }
    } else {
      final current = Directory('${live.path}/runtime');
      if (!await current.exists()) throw const Live2dPackException(Live2dPackProblem.noRuntime);
      await _copy(current, Directory('${staging.path}/runtime'));
    }
    if (!characterFiles.any((f) => f.toLowerCase().endsWith('.model3.json'))) {
      throw const Live2dPackException(Live2dPackProblem.noModel);
    }
    if (!characterFiles.contains('character.json')) {
      final model = characterFiles.where((f) => f.toLowerCase().endsWith('.model3.json')).toList()
        ..sort((a, b) => '/'.allMatches(a).length.compareTo('/'.allMatches(b).length));
      final name = model.first.split('/').last.replaceFirst(RegExp(r'\.model3\.json$', caseSensitive: false), '');
      await File('${staging.path}/character/character.json')
          .writeAsString(jsonEncode({'schema': 1, 'name': name, 'model': model.first}));
      characterFiles.add('character.json');
    }
    await File('${staging.path}/character/index.json').writeAsString(jsonEncode(characterFiles));

    await _forget(previous);
    final hadLive = await live.exists();
    if (hadLive) await live.rename(previous.path);
    try {
      await staging.rename(live.path);
    } on FileSystemException {
      if (hadLive) await previous.rename(live.path);
      rethrow;
    }
    await _forget(previous);
    succeeded = true;
  } on Live2dPackException {
    await _forget(staging);
    rethrow;
  } on FileSystemException catch (error, stack) {
    await _forget(staging);
    Error.throwWithStackTrace(
      Live2dPackException(Live2dPackProblem.storage, error.osError?.message, error.osError?.errorCode),
      stack,
    );
  } finally {
    try {
      await input?.close();
    } on Object {
      if (succeeded) rethrow;
    }
  }
}

String _extension(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot).toLowerCase();
}

Future<void> _copy(Directory from, Directory to) async {
  await for (final entity in from.list(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final target = File('${to.path}/${entity.path.substring(from.path.length + 1)}');
    await target.parent.create(recursive: true);
    await entity.copy(target.path);
  }
}

Future<void> _forget(Directory staging) async {
  try {
    if (await staging.exists()) await staging.delete(recursive: true);
  } on FileSystemException {
    // Staging cleanup is best-effort.
  }
}
