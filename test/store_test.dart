import 'dart:typed_data';

import 'package:bhara_hisab/data/api.dart';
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

  test('a reset empties the account everywhere and starts over', () async {
    final server = FakeServer();
    final a = await Phone.start(server.client);
    final b = await Phone.start(server.client);
    addTearDown(a.store.dispose);
    addTearDown(b.store.dispose);
    await a.login();
    await b.login();
    await a.store.setSetup(SetupMark.done);
    await a.store.saveTenant(tenant('t1'));
    await a.store.saveDueDay(12);
    await a.store.setReminding(true);
    await a.store.sync();
    // Added on the other phone, and not seen here yet.
    await b.store.sync();
    await b.store.saveTenant(tenant('t2'));
    await b.store.sync();
    // More than one request can carry.
    await a.store.savePayments([
      for (var i = 0; i < 900; i++)
        Payment(
          id: 'p$i',
          tenantId: 't1',
          month: '2026-01',
          date: '2026-01-05',
          amount: 1,
        ),
    ]);

    // With no internet nothing is lost.
    server.offline = true;
    await expectLater(a.store.reset((_) {}), throwsA(isA<ApiException>()));
    expect(a.store.books, hasLength(1));
    expect(a.store.stage, Stage.ready);
    server.offline = false;

    final steps = <double>[];
    await a.store.reset(steps.add);
    expect(steps.first, 0);
    expect(steps.last, 1);
    expect(steps.length, greaterThan(4));
    expect([...steps]..sort(), steps);

    expect(
      server.rows.values.expand((t) => t.values),
      everyElement(containsPair('deleted', true)),
    );
    expect(a.store.books, isEmpty);
    expect(a.store.dueDay, 5);
    expect(a.store.reminding, isFalse);
    expect(a.store.pending, 0);
    expect(a.store.stage, Stage.setup);
    expect(a.session.signedIn, isTrue);

    await b.store.sync();
    expect(b.store.books, isEmpty);

    // It works as new, over a restart too.
    final again = Store(a.db, a.session, a.store.files);
    addTearDown(again.dispose);
    await again.load();
    await again.attach();
    await again.sync();
    expect(again.stage, Stage.setup);
    await again.saveTenant(tenant('t3'));
    await again.sync();
    await b.store.sync();
    expect(b.store.books.single.id, 't3');
  });

  test('a reset cut short is finished by another', () async {
    final server = FakeServer();
    final a = await Phone.start(server.client);
    addTearDown(a.store.dispose);
    await a.login();
    await a.store.saveTenant(tenant('t1'));
    await a.store.sync();
    server.during = () async => server.offline = true;
    await expectLater(a.store.reset((_) {}), throwsA(isA<ApiException>()));
    server.offline = false;
    await a.store.reset((_) {});
    expect(server.rows['tenants']!['t1']!['deleted'], isTrue);
    expect(a.store.stage, Stage.setup);
  });

  test('only a new account is taken through the first steps', () async {
    final server = FakeServer();
    final a = await Phone.start(server.client);
    addTearDown(a.store.dispose);
    expect(a.store.stage, Stage.loading);
    await a.login();
    expect(a.store.stage, Stage.setup);
    expect(a.store.setupStep, SetupStep.building);
    await a.store.setSetup(SetupMark.started);
    await a.store.saveProperty(
      const Property(id: 'p1', name: 'বাড়ি', units: ['১A']),
    );
    expect(a.store.stage, Stage.setup);
    expect(a.store.setupStep, SetupStep.charges);
    await a.store.setSetup(SetupMark.charged);
    expect(a.store.setupStep, SetupStep.tenant);
    await a.store.sync();

    // Kept over a restart.
    final again = Store(a.db, a.session, a.store.files);
    addTearDown(again.dispose);
    await again.load();
    expect(again.setupStep, SetupStep.tenant);

    // The same account on another phone, even once emptied.
    final b = await Phone.start(server.client);
    addTearDown(b.store.dispose);
    await b.login();
    expect(b.store.stage, Stage.ready);
    await b.store.delete('properties', 'p1');
    expect(b.store.stage, Stage.ready);
  });

  test('a first sign-in that cannot sync still gets the first steps', () async {
    final server = FakeServer();
    final a = await Phone.start(server.client);
    addTearDown(a.store.dispose);
    await a.session.login('01712345678', '482915');
    server.offline = true;
    await a.store.attach();
    expect(a.store.stage, Stage.loading);
    await a.store.sync();
    expect(a.store.stage, Stage.setup);
  });
}
