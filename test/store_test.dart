import 'dart:typed_data';

import 'package:bhara_hisab/data/store.dart';
import 'package:bhara_hisab/models.dart';
import 'package:bhara_hisab/util/fmt.dart';
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

final since = curMonth();

Tenant tenant(
  String id, {
  String unit = '৩এ',
  String name = 'রহিম',
  String? photo,
}) => Tenant(
  id: id,
  name: name,
  unit: unit,
  rent: 10000,
  deposit: 5000,
  since: since,
  photoId: photo,
);

Payment pay(String id, {String of = 't1', double amount = 10000}) => Payment(
  id: id,
  tenantId: of,
  month: since,
  date: todayStr(),
  amount: amount,
);

void main() {
  late FakeServer server;
  late Phone a;
  setUp(() async {
    server = FakeServer();
    a = await Phone.start(server.client);
    await a.login();
  });
  tearDown(() => a.store.dispose());

  Future<Phone> other() async {
    final b = await Phone.start(server.client);
    addTearDown(b.store.dispose);
    await b.login();
    return b;
  }

  test('written offline, then seen on the other phone', () async {
    server.offline = true;
    await a.store.saveTenant(
      tenant('t1'),
      charges: const [ChargeInfo(name: 'পানি', amount: 500)],
    );
    await a.store.savePayments([pay('p1', amount: 4000)]);
    await a.store.sync();
    expect(a.store.status, SyncStatus.offline);
    expect(a.store.pending, 3);

    server.offline = false;
    await a.store.sync();
    expect(a.store.pending, 0);
    final b = (await other()).store.books.single;
    expect(b.tenant.name, 'রহিম');
    expect(b.row(since).due, 10500);
    expect(b.due(since), 6500);
    expect(b.credit, 5000);
  });

  test('two phones reading one meter offline bill it once', () async {
    await a.store.saveTenant(tenant('t1'));
    const c = Charge(
      id: 'c1',
      tenantId: 't1',
      info: ChargeInfo(name: 'বিদ্যুৎ', metered: true, rate: 10),
    );
    await a.store.saveCharge(c);
    await a.store.sync();
    final b = await other();
    final now = DateTime.now();
    Reading r(String id, double v) =>
        Reading(id: id, chargeId: 'c1', month: since, previous: 0, current: v);
    await withClock(
      Clock.fixed(now.add(const Duration(minutes: 1))),
      () => a.store.saveReading(r('r1', 40)),
    );
    await withClock(
      Clock.fixed(now.add(const Duration(minutes: 2))),
      () => b.store.saveReading(r('r2', 50)),
    );
    for (final p in [a, b, a]) {
      await p.store.sync();
    }
    for (final p in [a, b]) {
      expect(p.store.books.single.row(since).due, 10500);
    }
  });

  test(
    'deleting a tenant takes all their records; undo returns them',
    () async {
      await a.store.saveTenant(tenant('t1'));
      await a.store.saveTenant(tenant('t2', unit: '৩বি'));
      await a.store.savePayments([pay('p1'), pay('p2', of: 't2')]);
      final undo = await a.store.deleteTenants({'t1'});
      expect(a.store.books.single.id, 't2');
      await a.store.sync();
      expect(server.rows['payments']!['p1']!['deleted'], isTrue);
      expect(server.rows['payments']!['p2']!['deleted'], isFalse);
      await undo();
      expect(a.store.book('t1')!.payments.single.id, 'p1');
    },
  );

  test(
    'a deleted building leaves its tenants, and undo joins them again',
    () async {
      await a.store.saveProperty(const Property(id: 'p', name: 'বাড়ি'));
      final t = Tenant.fromJson('t1', {
        ...tenant('t1').toJson(),
        'property_id': 'p',
      });
      await a.store.saveTenant(t);
      final undo = await a.store.delete('properties', 'p');
      expect(a.store.property(a.store.books.single.tenant.propertyId), isNull);
      expect(a.store.livingIn(null, '3এ')!.id, 't1');
      await undo();
      expect(
        a.store.property(a.store.books.single.tenant.propertyId)!.name,
        'বাড়ি',
      );
    },
  );

  test('moving out with a refund can be undone in one go', () async {
    await a.store.saveTenant(tenant('t1'));
    final undo = await a.store.moveOut(tenant('t1'), todayStr(), refund: 5000);
    expect(a.store.active, isEmpty);
    expect(a.store.books.single.credit, 0);
    await undo();
    expect(a.store.active.single.credit, 5000);
    expect(a.store.active.single.advances, isEmpty);
  });

  test(
    'payments refused for want of their tenant go again after a fix',
    () async {
      server.refuse.addAll({'t1', 'p1'});
      await a.store.saveTenant(tenant('t1'));
      await a.store.savePayments([pay('p1')]);
      await a.store.sync();
      expect(a.store.refused, 2);
      server.refuse.clear();
      await a.store.saveTenant(tenant('t1', name: 'করিম'));
      await a.store.sync();
      expect([a.store.refused, a.store.pending], [0, 0]);
      expect(server.rows['payments']!.keys, ['p1']);
    },
  );

  group('files', () {
    final bytes = Uint8List.fromList([
      0xFF,
      0xD8,
      13,
      10,
      13,
      10,
      45,
      45,
      0,
      9,
    ]);

    test('wait on the phone while offline, then reach the other', () async {
      server.offline = true;
      final id = await a.store.addFile(bytes);
      await a.store.saveTenant(tenant('t1', photo: id));
      await a.store.sync();
      expect(a.store.waiting(id), isTrue);
      expect(a.store.pending, 2);
      expect(await (await a.store.files.get(id)).readAsBytes(), bytes);

      server.offline = false;
      await a.store.sync();
      expect(a.store.pending, 0);
      final b = await other();
      final got = b.store.books.single.tenant.photoId!;
      expect(await (await b.store.files.get(got)).readAsBytes(), bytes);
      // Once seen it opens with no internet.
      server.offline = true;
      expect(await (await b.store.files.get(got)).readAsBytes(), bytes);
    });

    test('still wait after the app is closed and opened', () async {
      server.offline = true;
      final id = await a.store.addFile(bytes);
      final again = Store(a.db, a.session, a.store.files);
      addTearDown(again.dispose);
      await again.load();
      server.offline = false;
      await again.sync();
      expect(server.files[id], bytes);
    });

    test(
      'one refused is said so, blocks nothing, and can be sent again',
      () async {
        server.refuseFiles = 422;
        final id = await a.store.addFile(bytes);
        final second = await a.store.addFile(bytes);
        await a.store.saveTenant(tenant('t1'));
        await a.store.sync();
        expect(a.store.status, SyncStatus.idle);
        expect(a.store.refusal(id), 'ফাইলটি বড়');
        expect([a.store.refused, a.store.pending], [2, 0]);
        expect(server.rows['tenants']!.keys, ['t1']);

        server.refuseFiles = null;
        await a.store.retryRefused();
        await a.store.sync();
        expect(a.store.refused, 0);
        expect(server.files.keys, [id, second]);
      },
    );

    test('leave with the account', () async {
      final id = await a.store.addFile(bytes);
      await a.store.sync();
      server.files.clear();
      await a.session.logout();
      await a.store.detach();
      await expectLater(a.store.files.get(id), throwsA(anything));
    });
  });

  test('another account starts empty', () async {
    await a.store.saveTenant(tenant('t1'));
    await a.store.saveDueDay(12);
    await a.store.sync();
    await a.session.logout();
    server
      ..userId = 2
      ..rows.clear();
    await a.login();
    expect(a.store.books, isEmpty);
    expect(a.store.dueDay, 5);
  });
}
