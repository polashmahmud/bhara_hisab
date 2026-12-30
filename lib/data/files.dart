import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'api.dart';

/// Tenants' photos and papers, kept on the phone after the first look so they
/// open with no internet.
class FileBox {
  final Directory _dir;
  final Api _api;
  final _fetching = <String, Future<File>>{};

  FileBox(this._dir, this._api);

  File _at(String id) => File(p.join(_dir.path, id));

  Future<void> put(String id, Uint8List bytes) async {
    await _dir.create(recursive: true);
    // Under another name first, so that a half-written file is never used.
    final part = File('${_at(id).path}.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(_at(id).path);
  }

  Future<File> get(String id) async {
    if (await _at(id).exists()) return _at(id);
    return _fetching[id] ??= _fetch(id).whenComplete(() {
      _fetching.remove(id);
    });
  }

  Future<File> _fetch(String id) async {
    final Uint8List bytes;
    try {
      bytes = await _api.download('rent/files/$id');
    } on ApiException catch (e) {
      if (e.status != 404) rethrow;
      throw const ApiException(404, 'ফাইলটি এখনো সার্ভারে আসেনি।');
    }
    await put(id, bytes);
    return _at(id);
  }

  /// False when the file is no longer on this phone to send.
  Future<bool> upload(String id) async {
    if (!await _at(id).exists()) return false;
    await _api.upload('rent/files/$id', id, await _at(id).readAsBytes());
    return true;
  }

  Future<void> clear() async {
    if (await _dir.exists()) await _dir.delete(recursive: true);
  }
}
