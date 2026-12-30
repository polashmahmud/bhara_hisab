import 'dart:convert';
import 'dart:io';

import 'package:bhara_hisab/data/api.dart';
import 'package:bhara_hisab/data/device_io.dart';
import 'package:bhara_hisab/data/files.dart';
import 'package:bhara_hisab/data/local_db.dart';
import 'package:bhara_hisab/data/session.dart';
import 'package:bhara_hisab/data/store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MemorySecrets implements SecretStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async =>
      value == null ? values.remove(key) : values[key] = value;
}

/// core-api in miniature: the same sync rules, held in memory.
class FakeServer {
  final rows = <String, Map<String, Map<String, dynamic>>>{};
  int rev = 0;
  bool offline = false;
  bool revoked = false;
  final refuse = <String>{};
  int userId = 1;

  /// File id to its bytes, and what to answer instead of taking one.
  final files = <String, List<int>>{};
  int? refuseFiles;

  /// Runs while a sync request is in the air.
  Future<void> Function()? during;

  http.Client get client => MockClient((req) async {
    if (offline) throw http.ClientException('offline');
    final path = req.url.path.replaceFirst('/api/v1/', '');
    if (path.startsWith('rent/files/') && !revoked) {
      final id = path.split('/').last;
      if (req.method == 'POST') {
        if (refuseFiles case final status?) {
          return _json({
            'message': 'ফাইলটি বড়',
            'errors': {
              'file': ['ফাইলটি বড়'],
            },
          }, status);
        }
        files[id] = _fileIn(req.bodyBytes);
        return _json({'id': id}, 201);
      }
      final bytes = files[id];
      return bytes == null
          ? _json({'message': 'Not found'}, 404)
          : http.Response.bytes(bytes, 200);
    }
    final body = req.body.isEmpty ? null : jsonDecode(req.body);
    if (path.startsWith('auth/log') || path == 'auth/register') {
      return _json({
        'token': 't',
        'user': {'id': userId, 'phone': '01712345678', 'name': null},
      });
    }
    if (revoked) return _json({'message': 'Unauthenticated.'}, 401);
    if (path == 'rent/sync') {
      final res = _sync(body as Map<String, dynamic>);
      final d = during;
      during = null;
      await d?.call();
      return _json(res);
    }
    return _json({'message': 'Not found'}, 404);
  });

  Map<String, dynamic> _sync(Map<String, dynamic> body) {
    final rejected = [];
    (body['changes'] as Map).forEach((type, list) {
      for (final r in list as List) {
        if (refuse.contains(r['id'])) {
          rejected.add({'type': type, 'id': r['id'], 'message': 'না'});
          continue;
        }
        final t = rows[type as String] ??= {};
        final old = t[r['id']];
        if (old != null && r['updated_at'] <= old['updated_at']) {
          if (r['updated_at'] < old['updated_at']) old['_rev'] = ++rev;
          continue;
        }
        t[r['id'] as String] = {...?old, ...r as Map, '_rev': ++rev};
      }
    });
    final out = <String, List<Object?>>{};
    rows.forEach((type, t) {
      for (final r in t.values) {
        if (r['_rev'] > body['since']) {
          (out[type] ??= []).add({...r}..remove('_rev'));
        }
      }
    });
    return {
      'cursor': rev,
      'has_more': false,
      'changes': out,
      'rejected': rejected,
    };
  }

  /// What is between the part's headers and the closing boundary.
  static List<int> _fileIn(List<int> body) {
    final text = latin1.decode(body);
    final start = text.indexOf('\r\n\r\n') + 4;
    return body.sublist(start, text.lastIndexOf('\r\n--'));
  }

  static http.Response _json(Object body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);
}

/// One phone: its own database and sign-in.
class Phone {
  final Session session;
  final LocalDb db;
  final Store store;

  Phone._(this.session, this.db, this.store);

  static Future<Phone> start(
    http.Client client, {
    String url = 'http://test',
    MemorySecrets? secrets,
    LocalDb? db,
  }) async {
    sqfliteFfiInit();
    final session = Session(
      Api(url, client: client),
      secrets ?? MemorySecrets(),
    );
    await session.load();
    final dir = Directory.systemTemp.createTempSync('bhara');
    final base =
        db ??
        await LocalDb.open(
          factory: databaseFactoryFfiNoIsolate,
          // A file each: phones opened at one in-memory path share it.
          path: '${dir.path}/t.db',
        );
    final store = Store(
      base,
      session,
      FileBox(FolderStore(Directory('${dir.path}/files')), session.api),
    );
    await store.load();
    return Phone._(session, base, store);
  }

  Future<void> login() async {
    await session.login('01712345678', '482915');
    await store.attach();
    await store.sync();
  }
}
