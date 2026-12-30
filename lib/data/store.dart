import 'dart:async';
import 'dart:convert';
import 'dart:math' show max;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import 'api.dart';
import 'files.dart';
import 'local_db.dart';
import 'session.dart';

enum SyncStatus { idle, syncing, offline, failed }

/// What the signed-in person should see: a wait for their data, the first
/// steps, or the app.
enum Stage { loading, setup, ready }

/// How far a new landlord has said they are; kept on this device.
enum SetupMark { started, charged, done }

/// The step to do next, in order.
enum SetupStep { building, charges, tenant, done }

/// All of the app's data. Every change lands here first and is sent
/// to the server when it can be reached.
class Store extends ChangeNotifier {
  /// Synced types, parents first: a tenant must arrive before a payment.
  static const _types = [
    'properties',
    'tenants',
    'rent_changes',
    'charges',
    'readings',
    'payments',
    'advances',
    'documents',
    'charge_templates',
    'settings',
  ];

  /// What belongs to a tenant and goes with them.
  static const _ofTenant = [
    'rent_changes',
    'charges',
    'payments',
    'advances',
    'documents',
  ];
  static const _pushLimit = 400;

  final LocalDb _db;
  final Session session;
  final FileBox files;
  Api get _api => session.api;

  Map<String, Map<String, Row>> _rows = {};
  Map<String, String> _meta = {};

  /// By name.
  List<Property> properties = [];

  /// Every tenant with their records, by building and flat; those who left
  /// come last, the latest first.
  List<Book> books = [];
  List<ChargeTemplate> templates = [];

  /// The day of the month rent is asked for.
  int dueDay = 5;

  SyncStatus status = SyncStatus.idle;
  String? syncError;
  Future<void>? _running;
  Timer? _timer;
  bool _disposed = false;

  /// A sync has ended since sign-in, well or not.
  bool _tried = false;

  /// There was something here, so an empty app is not a new one.
  bool _used = false;

  Store(this._db, this.session, this.files);

  static final _uuid = const Uuid();
  static String newId() => _uuid.v4();

  Future<void> load() async {
    _rows = await _db.loadRows();
    _meta = await _db.loadMeta();
    _rebuild();
  }

  /// After sign-in: another person's data never mixes with what is here.
  Future<void> attach() async {
    final id = '${session.account!.id}';
    if (_meta['user'] != id) {
      await _wipe();
      _meta['user'] = id;
      await _db.save(meta: {'user': id});
    }
    unawaited(sync());
  }

  /// Leaves nothing behind.
  Future<void> detach() async {
    _timer?.cancel();
    await _running;
    await _wipe();
    notifyListeners();
  }

  Future<void> _wipe() async {
    await _db.clear();
    await files.clear();
    _rows = {};
    _meta = {};
    status = SyncStatus.idle;
    syncError = null;
    _tried = false;
    _used = false;
    _rebuild();
  }

  // ── Reading the data ────────────────────────────────────────────────────

  String get today => todayStr();

  /// Has everything look again, for when the day may have changed.
  void touch() => notifyListeners();

  Book? book(String id) => books.where((b) => b.id == id).firstOrNull;

  /// Null for none, and for one deleted since.
  Property? property(String? id) =>
      properties.where((p) => p.id == id).firstOrNull;

  Iterable<Book> get active => books.where((b) => b.tenant.active);
  Iterable<Book> get gone => books.where((b) => !b.tenant.active);

  /// Who lives in the flat already, other than [except].
  Tenant? livingIn(String? propertyId, String unit, {String? except}) => active
      .map((b) => b.tenant)
      .where(
        (t) =>
            t.id != except &&
            property(t.propertyId)?.id == property(propertyId)?.id &&
            unitKey(t.unit) == unitKey(unit),
      )
      .firstOrNull;

  /// Changes not on the server yet, and those it refused.
  int get pending => _pendingRows + _uploads.length;
  int get _pendingRows => _all.where((r) => r.dirty && r.error == null).length;
  int get refused =>
      _all.where((r) => r.error != null).length + _refusedUploads.length;

  /// Why a file did not reach the server, if it did not.
  bool waiting(String fileId) => _uploads.contains(fileId);
  String? refusal(String fileId) => _refusedUploads[fileId];

  Iterable<Row> get _all => _rows.values.expand((m) => m.values);

  void _rebuild() {
    List<T> live<T>(
      String type,
      T Function(String id, Map<String, dynamic> j) make,
    ) => [
      for (final r
          in (_rows[type] ?? const <String, Row>{}).values.toList()
            ..sort((a, b) => a.updatedAt.compareTo(b.updatedAt)))
        if (!r.deleted) make(r.id, r.data),
    ];

    Map<String, List<T>> group<T>(List<T> all, String Function(T) of) {
      final out = <String, List<T>>{};
      for (final x in all) {
        (out[of(x)] ??= []).add(x);
      }
      return out;
    }

    int newest(String dateA, String idA, String dateB, String idB) {
      final byDate = dateB.compareTo(dateA);
      return byDate != 0 ? byDate : idB.compareTo(idA);
    }

    // Two devices may each have written the same month while offline; the
    // later one stands. Rows come out in the order they were edited.
    List<T> last<T>(List<T> all, String Function(T) key) =>
        {for (final x in all) key(x): x}.values.toList();

    properties = live('properties', Property.fromJson)
      ..sort((a, b) => a.name.compareTo(b.name));
    templates = live('charge_templates', ChargeTemplate.fromJson)
      ..sort((a, b) => a.info.name.compareTo(b.info.name));
    dueDay = 5;
    for (final d in live('settings', (_, j) => j['due_day'] as int)) {
      dueDay = d;
    }

    final changes = group(
      last(
        live('rent_changes', RentChange.fromJson),
        (c) => '${c.tenantId} ${c.month}',
      )..sort((a, b) => a.month.compareTo(b.month)),
      (c) => c.tenantId,
    );
    final charges = group(
      live('charges', Charge.fromJson)..sort((a, b) {
        final byName = a.info.name.compareTo(b.info.name);
        return byName != 0 ? byName : a.id.compareTo(b.id);
      }),
      (c) => c.tenantId,
    );
    final readings = group(
      last(
        live('readings', Reading.fromJson),
        (r) => '${r.chargeId} ${r.month}',
      )..sort((a, b) => a.month.compareTo(b.month)),
      (r) => r.chargeId,
    );
    final payments = group(
      live('payments', Payment.fromJson)
        ..sort((a, b) => newest(a.date, a.id, b.date, b.id)),
      (p) => p.tenantId,
    );
    final advances = group(
      live('advances', Advance.fromJson)
        ..sort((a, b) => newest(a.date, a.id, b.date, b.id)),
      (a) => a.tenantId,
    );
    final documents = group(
      live('documents', Document.fromJson)
        ..sort((a, b) => a.name.compareTo(b.name)),
      (d) => d.tenantId,
    );

    // What belongs to a tenant deleted elsewhere is simply never shown.
    books = [
      for (final t in live('tenants', Tenant.fromJson))
        Book(
          t,
          changes: changes[t.id] ?? const [],
          charges: charges[t.id] ?? const [],
          readings: [
            for (final c in charges[t.id] ?? const <Charge>[])
              ...?readings[c.id],
          ],
          payments: payments[t.id] ?? const [],
          advances: advances[t.id] ?? const [],
          documents: documents[t.id] ?? const [],
        ),
    ];
    final order = {for (final (i, p) in properties.indexed) p.id: i};
    int place(Book b) => order[b.tenant.propertyId] ?? order.length;
    books.sort((a, b) {
      if (a.tenant.active != b.tenant.active) return a.tenant.active ? -1 : 1;
      if (!a.tenant.active) {
        return newest(a.tenant.leftDate!, a.id, b.tenant.leftDate!, b.id);
      }
      final byPlace = place(a).compareTo(place(b));
      if (byPlace != 0) return byPlace;
      final byUnit = unitKey(a.tenant.unit).compareTo(unitKey(b.tenant.unit));
      return byUnit != 0 ? byUnit : a.id.compareTo(b.id);
    });
    if (properties.isNotEmpty || books.isNotEmpty || templates.isNotEmpty) {
      _used = true;
    }
  }

  // ── Changing it ─────────────────────────────────────────────────────────

  Future<void> saveProperty(Property p) =>
      _change('properties', p.id, p.toJson());

  /// With the charges chosen for a new tenant.
  Future<void> saveTenant(Tenant t, {List<ChargeInfo> charges = const []}) =>
      _changeAll([
        ('tenants', t.id, t.toJson()),
        for (final c in charges)
          (
            'charges',
            newId(),
            Charge(id: '', tenantId: t.id, info: c, since: t.since).toJson(),
          ),
      ]);

  /// Marks a tenant as gone, giving back [refund] from their pot. Returns how
  /// to take it back.
  Future<Future<void> Function()> moveOut(
    Tenant t,
    String date, {
    double refund = 0,
  }) async {
    final refundId = newId();
    await _changeAll([
      ('tenants', t.id, t.withLeft(date).toJson()),
      if (refund > 0)
        (
          'advances',
          refundId,
          Advance(
            id: '',
            tenantId: t.id,
            refund: true,
            date: date,
            amount: refund,
            note: 'যাওয়ার সময় ফেরত',
          ).toJson(),
        ),
    ]);
    return () async {
      if (refund > 0) await _remove([('advances', refundId)]);
      await _change('tenants', t.id, t.toJson());
    };
  }

  Future<void> saveRentChange(RentChange c) =>
      _change('rent_changes', c.id, c.toJson());
  Future<void> saveCharge(Charge c) => _change('charges', c.id, c.toJson());
  Future<void> saveReading(Reading r) => _change('readings', r.id, r.toJson());
  Future<void> saveAdvance(Advance a) => _change('advances', a.id, a.toJson());
  Future<void> saveDocument(Document d) =>
      _change('documents', d.id, d.toJson());
  Future<void> saveTemplate(ChargeTemplate t) =>
      _change('charge_templates', t.id, t.toJson());

  /// Returns how to take them back.
  Future<Future<void> Function()> savePayments(List<Payment> all) async {
    await _changeAll([for (final p in all) ('payments', p.id, p.toJson())]);
    return () async {
      await _remove([for (final p in all) ('payments', p.id)]);
    };
  }

  Future<void> saveDueDay(int day) {
    final old = (_rows['settings'] ?? const <String, Row>{}).values
        .where((r) => !r.deleted)
        .firstOrNull;
    return _put('settings', old?.id ?? newId(), {'due_day': day});
  }

  /// Keeps a picture or PDF here and lines it up for the server.
  Future<String> addFile(Uint8List bytes) async {
    final id = newId();
    await files.put(id, bytes);
    await _saveUploads({..._uploads, id});
    return id;
  }

  /// An edit, after which what was refused is worth another try: a payment
  /// may have been refused only because its tenant was.
  Future<void> _change(String type, String id, Map<String, dynamic> data) =>
      _changeAll([(type, id, data)]);

  Future<void> _changeAll(
    List<(String, String, Map<String, dynamic>)> all,
  ) async {
    await _write([
      for (final (type, id, data) in all) (type, _edited(type, id, data)),
    ]);
    if (_all.any((r) => r.error != null)) await retryRefused();
  }

  /// Sends the rows the server refused once more.
  Future<void> retryRefused() async {
    final again = [
      for (final MapEntry(key: type, value: rows) in _rows.entries)
        for (final r in rows.values)
          if (r.error != null)
            (type, _edited(type, r.id, r.data, deleted: r.deleted)),
    ];
    if (again.isNotEmpty) await _write(again);
    if (_refusedUploads.isNotEmpty) {
      await _saveUploads({..._uploads, ..._refusedUploads.keys}, {});
      notifyListeners();
      _schedule(const Duration(seconds: 2));
    }
  }

  /// Each delete returns how to take it back. A building's tenants stay, and
  /// find it again if it returns.
  Future<Future<void> Function()> delete(String type, String id) =>
      _remove([(type, id)]);

  /// Deletes tenants with everything recorded about them.
  Future<Future<void> Function()> deleteTenants(Set<String> ids) => _remove([
    for (final b in books.where((b) => ids.contains(b.id)))
      for (final r in b.readings) ('readings', r.id),
    for (final type in _ofTenant)
      for (final r in (_rows[type] ?? const <String, Row>{}).values)
        if (ids.contains(r.data['tenant_id'])) (type, r.id),
    for (final id in ids) ('tenants', id),
  ]);

  /// A charge takes its readings along.
  Future<Future<void> Function()> deleteCharge(String id) => _remove([
    for (final r in (_rows['readings'] ?? const <String, Row>{}).values)
      if (r.data['charge_id'] == id) ('readings', r.id),
    ('charges', id),
  ]);

  Future<void> _put(String type, String id, Map<String, dynamic> data) =>
      _write([(type, _edited(type, id, data))]);

  Future<Future<void> Function()> _remove(List<(String, String)> keys) async {
    final gone = [
      for (final (type, id) in keys)
        if (_rows[type]?[id] case final r? when !r.deleted) (type, r),
    ];
    await _write([
      for (final (type, r) in gone)
        (type, _edited(type, r.id, r.data, deleted: true)),
    ]);
    return () => _write([
      for (final (type, r) in gone) (type, _edited(type, r.id, r.data)),
    ]);
  }

  /// Always later than the copy it replaces, even if this device's clock is
  /// behind the one that wrote it.
  Row _edited(
    String type,
    String id,
    Map<String, dynamic> data, {
    bool deleted = false,
  }) {
    final now = clock.now().millisecondsSinceEpoch;
    final old = _rows[type]?[id]?.updatedAt ?? 0;
    return Row(
      id: id,
      data: data,
      updatedAt: now > old ? now : old + 1,
      deleted: deleted,
      dirty: true,
    );
  }

  Future<void> _write(List<(String, Row)> rows) async {
    for (final (type, r) in rows) {
      (_rows[type] ??= {})[r.id] = r;
    }
    _rebuild();
    notifyListeners();
    await _db.save(rows: rows);
    _schedule(const Duration(seconds: 2));
  }

  // ── Sync ────────────────────────────────────────────────────────────────

  void _schedule(Duration after) {
    _timer?.cancel();
    if (_disposed) return;
    _timer = Timer(after, sync);
  }

  /// Sends what changed here and brings what changed elsewhere. Safe to call
  /// at any time; a call during a sync waits for that one.
  Future<void> sync() => _running ??= _sync().whenComplete(() {
    _running = null;
  });

  Future<void> _sync() async {
    _timer?.cancel();
    if (!session.signedIn) return;
    _setStatus(SyncStatus.syncing);
    try {
      var more = true;
      while (more) {
        more = await _exchange();
      }
      _meta['synced_at'] = '${clock.now().millisecondsSinceEpoch}';
      await _db.save(meta: {'synced_at': _meta['synced_at']!});
      await _sendFiles();
      _setStatus(SyncStatus.idle);
    } on ApiException catch (e) {
      if (e.signedOut) {
        _setStatus(SyncStatus.failed, e.message);
        await session.expire();
        return;
      }
      _setStatus(e.offline ? SyncStatus.offline : SyncStatus.failed, e.message);
      _schedule(const Duration(minutes: 1));
    } catch (e, st) {
      debugPrint('sync: $e\n$st');
      _setStatus(SyncStatus.failed, 'সিঙ্ক করতে সমস্যা হয়েছে।');
      _schedule(const Duration(minutes: 5));
    }
  }

  /// One round trip; true when there is more to send or fetch.
  Future<bool> _exchange() async {
    final sent = <(String, Row)>[];
    for (final type in _types) {
      for (final r in (_rows[type] ?? const <String, Row>{}).values) {
        if (r.dirty && r.error == null && sent.length < _pushLimit) {
          sent.add((type, r));
        }
      }
    }
    final changes = <String, List<Map<String, dynamic>>>{};
    for (final (type, r) in sent) {
      (changes[type] ??= []).add({
        'id': r.id,
        'updated_at': r.updatedAt,
        'deleted': r.deleted,
        if (!r.deleted) ...r.data,
      });
    }

    final res = await _api.post('rent/sync', {
      'since': int.parse(_meta['cursor'] ?? '0'),
      'changes': changes,
    });

    final refusals = {
      for (final x in res['rejected'] as List)
        (x['type'] as String, x['id'] as String): '${x['message']}',
    };
    final touched = <(String, Row)>[];
    void set(String type, Row r) {
      (_rows[type] ??= {})[r.id] = r;
      touched.add((type, r));
    }

    for (final (type, r) in sent) {
      // Edited again while the request was on its way: still to be sent.
      if (!identical(_rows[type]?[r.id], r)) continue;
      final why = refusals[(type, r.id)];
      set(type, why == null ? r.synced() : r.refused(why));
    }

    final incoming = res['changes'];
    if (incoming is Map<String, dynamic>) {
      for (final MapEntry(key: type, value: list) in incoming.entries) {
        for (final j in list as List) {
          final data = Map<String, dynamic>.of(j as Map<String, dynamic>);
          final row = Row(
            id: data.remove('id') as String,
            updatedAt: data.remove('updated_at') as int,
            deleted: data.remove('deleted') as bool,
            data: data,
          );
          final mine = _rows[type]?[row.id];
          if (mine != null && mine.dirty && mine.updatedAt >= row.updatedAt) {
            continue;
          }
          set(type, row);
        }
      }
    }

    _meta['cursor'] = '${res['cursor']}';
    _rebuild();
    notifyListeners();
    await _db.save(rows: touched, meta: {'cursor': _meta['cursor']!});
    return res['has_more'] == true || _pendingRows > 0;
  }

  // ── Starting over ───────────────────────────────────────────────────────

  /// Deletes everything this account has in the app, on the server and so on
  /// its other devices too, then leaves this one as after a first sign-in.
  /// [onProgress] is told how far it is, 0 to 1.
  ///
  /// Nothing is deleted unless the server answers first. Cut short after
  /// that, the deletes still to be sent go with the next sync, and calling
  /// this again finishes the work.
  Future<void> reset(void Function(double) onProgress) async {
    while (_running != null) {
      await _running;
    }
    final work = _reset(onProgress);
    // A sync asked for meanwhile waits for this and is not told of its errors.
    _running = work.then((_) {}, onError: (_) {}).whenComplete(() {
      _running = null;
    });
    await work;
  }

  Future<void> _reset(void Function(double) onProgress) async {
    _timer?.cancel();
    onProgress(0);
    _setStatus(SyncStatus.syncing);
    try {
      // Records another device added must go as well, so fetch them first.
      while (await _exchange()) {}
      onProgress(0.1);

      var total = 0;
      while (true) {
        final gone = [
          for (final MapEntry(key: type, value: rows) in _rows.entries)
            for (final r in rows.values)
              if (!r.deleted)
                (type, _edited(type, r.id, r.data, deleted: true)),
        ];
        if (gone.isEmpty && _pendingRows == 0) break;
        await _write(gone);
        _timer?.cancel();
        total += gone.length;
        var more = true;
        while (more) {
          more = await _exchange();
          onProgress(0.1 + 0.8 * (1 - _pendingRows / max(total, 1)));
        }
      }

      // The cursor stays: there is no need to fetch what was just deleted.
      final keep = {
        for (final k in ['user', 'cursor']) k: ?_meta[k],
        'synced_at': '${clock.now().millisecondsSinceEpoch}',
      };
      await _wipe();
      _meta = keep;
      await _db.save(meta: keep);
      onProgress(1);
      _setStatus(SyncStatus.idle);
    } on ApiException catch (e) {
      _setStatus(e.offline ? SyncStatus.offline : SyncStatus.failed, e.message);
      if (e.signedOut) {
        await session.expire();
      } else {
        _schedule(const Duration(minutes: 1));
      }
      rethrow;
    } catch (e, st) {
      debugPrint('reset: $e\n$st');
      _setStatus(SyncStatus.failed, 'রিসেট করতে সমস্যা হয়েছে।');
      _schedule(const Duration(minutes: 5));
      rethrow;
    }
  }

  // ── Files ───────────────────────────────────────────────────────────────

  Set<String> get _uploads => {
    ...?(jsonDecode(_meta['uploads'] ?? '[]') as List?)?.cast<String>(),
  };

  /// File id to the server's reason.
  Map<String, String> get _refusedUploads => {
    ...?(jsonDecode(_meta['refused_uploads'] ?? '{}') as Map?)
        ?.cast<String, String>(),
  };

  Future<void> _saveUploads(
    Set<String> waiting, [
    Map<String, String>? refused,
  ]) {
    final next = {
      'uploads': jsonEncode(waiting.toList()),
      if (refused != null) 'refused_uploads': jsonEncode(refused),
    };
    _meta.addAll(next);
    return _db.save(meta: next);
  }

  /// After the rows, so that a large picture never holds them up.
  Future<void> _sendFiles() async {
    for (final id in _uploads) {
      Map<String, String>? refused;
      try {
        await files.upload(id);
      } on ApiException catch (e) {
        // Too big, or not a picture: sending it again will not help.
        if (e.status != 413 && e.status != 422) rethrow;
        refused = {..._refusedUploads, id: e.message};
      }
      await _saveUploads(_uploads..remove(id), refused);
      notifyListeners();
    }
  }

  DateTime? get syncedAt => switch (_meta['synced_at']) {
    final s? => DateTime.fromMillisecondsSinceEpoch(int.parse(s)),
    null => null,
  };

  void _setStatus(SyncStatus s, [String? error]) {
    if (s != SyncStatus.syncing) _tried = true;
    status = s;
    syncError = error;
    if (!_disposed) notifyListeners();
  }

  // ── This device only ─────────────────────────────────────────────────────

  SetupMark? get _setup => SetupMark.values.asNameMap()[_meta['setup']];

  /// Someone who used the app before gets their data, never the first steps.
  Stage get stage => switch (_setup) {
    SetupMark.done => Stage.ready,
    null when _used => Stage.ready,
    null when !_tried && syncedAt == null => Stage.loading,
    _ => Stage.setup,
  };

  SetupStep get setupStep => books.isNotEmpty
      ? SetupStep.done
      : properties.isEmpty
      ? SetupStep.building
      : _setup == SetupMark.charged
      ? SetupStep.tenant
      : SetupStep.charges;

  Future<void> setSetup(SetupMark mark) async {
    _meta['setup'] = mark.name;
    notifyListeners();
    await _db.save(meta: {'setup': mark.name});
  }

  bool get reminding => _meta['remind'] == '1';

  Future<void> setReminding(bool on) async {
    _meta['remind'] = on ? '1' : '0';
    await _db.save(meta: {'remind': _meta['remind']!});
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
