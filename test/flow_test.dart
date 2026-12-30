import 'package:bhara_hisab/main.dart';
import 'package:bhara_hisab/models.dart';
import 'package:bhara_hisab/util/fmt.dart';
import 'package:bhara_hisab/util/rent_calc.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Finder key(String k) => find.byKey(ValueKey(k));

void main() {
  late FakeServer server;
  late Phone phone;

  setUpAll(() async {
    final font = FontLoader('Li Ador Noirrit')
      ..addFont(rootBundle.load('assets/fonts/LiAdorNoirrit-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/LiAdorNoirrit-Bold.ttf'));
    await font.load();
  });

  Future<void> open(WidgetTester t, {double text = 1}) async {
    // A small phone; an overflow anywhere fails the test.
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    server = FakeServer();
    phone = (await t.runAsync(() => Phone.start(server.client)))!;
    addTearDown(phone.store.dispose);
    await t.pumpWidget(BharaApp(session: phone.session, store: phone.store));
    await t.pumpAndSettle();
  }

  // The database answers on real time, not on the test's clock.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 15; i++) {
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pump(const Duration(milliseconds: 200));
    }
    await t.pumpAndSettle();
  }

  /// Lists build only what is near the screen, so look down, then up.
  Future<void> reach(WidgetTester t, Finder f) async {
    for (final by in [-250.0, 250.0]) {
      for (var i = 0; i < 20 && f.evaluate().isEmpty; i++) {
        final lists = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        );
        await t.drag(lists.hitTestable().last, Offset(0, by));
        await t.pumpAndSettle();
      }
    }
    expect(f, findsOneWidget);
    await t.ensureVisible(f);
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await reach(t, f);
    await t.tap(f);
    await settle(t);
  }

  Future<void> type(WidgetTester t, String k, String text) async {
    final f = find.descendant(of: key(k), matching: find.byType(EditableText));
    await reach(t, f);
    await t.enterText(f, text);
    await t.pumpAndSettle();
  }

  Future<void> signUp(WidgetTester t) async {
    await tap(t, find.text('নতুন? অ্যাকাউন্ট খুলুন'));
    await type(t, 'phone', '০১৭১২৩৪৫৬৭৮');
    await type(t, 'pin', '482915');
    await type(t, 'pin_again', '482915');
    await tap(t, key('submit'));
  }

  final cur = curMonth();
  Book book() => phone.store.books.single;

  for (final text in [1.0, 1.4]) {
    testWidgets('a building, a tenant and two months of rent (text ×$text)', (
      t,
    ) async {
      await open(t, text: text);
      await signUp(t);

      await tap(t, key('tab_1'));
      await tap(t, key('add_property'));
      await type(t, 'p_name', 'নিজ বাড়ি');
      await type(t, 'p_floors', '২');
      await tap(t, key('p_make'));
      await tap(t, key('p_save'));
      expect(phone.store.properties.single.units, ['১A', '১B', '২A', '২B']);

      await tap(t, key('vacant_১B'));
      await tap(t, key('t_save'));
      expect(find.text('ভাড়াটিয়ার নাম লিখুন'), findsOneWidget);
      await type(t, 't_name', 'মোহাম্মদ রহিম উদ্দিন চৌধুরী');
      await type(t, 't_phone', '০১৭১২৩৪৫৬৭৯');
      await type(t, 't_rent', '১২০০০');
      await reach(t, find.textContaining('থেকে ভাড়া'));
      await tap(t, find.bySemanticsLabel('আগেরটি'));
      await type(t, 't_deposit', '20000');
      await tap(t, key('t_save'));
      expect(book().tenant.unit, '১B');
      expect(book().tenant.since, addMonth(cur, -1));
      expect(book().due(cur), 24000);

      await tap(t, key('tab_0'));
      await tap(t, key('open_${book().id}'));

      // The older month first, partly from the advance.
      await tap(t, key('pay'));
      await tap(
        t,
        find.descendant(of: key('use_advance'), matching: find.byType(Switch)),
      );
      await type(t, 'pay_advance', '5000');
      await tap(t, key('pay_save'));
      expect(book().payments.single.month, addMonth(cur, -1));
      expect(book().credit, 15000);

      await tap(t, key('pay'));
      await type(t, 'pay_amount', '12001');
      await tap(t, key('pay_save'));
      expect(find.textContaining('বেশি নিলে'), findsOneWidget);
      await type(t, 'pay_amount', '12000');
      await tap(t, key('pay_save'));
      expect(book().due(cur), 0);

      // A meter, billed once read.
      await tap(t, key('add_charge'));
      await type(t, 'charge_name', 'বিদ্যুৎ');
      await tap(t, key('charge_metered'));
      await type(t, 'charge_price', '10');
      await tap(t, key('charge_save'));
      await tap(t, key('unread_${book().charges.single.id}_$cur'));
      await type(t, 'reading_previous', '100');
      await type(t, 'reading_current', '150');
      await tap(t, key('reading_save'));
      expect(book().due(cur), 500);

      await tap(t, key('change_rent'));
      await type(t, 'change_amount', '13000');
      await tap(t, key('change_save'));
      expect(book().rentFor(cur), 12000);
      expect(book().rentFor(addMonth(cur, 1)), 13000);

      await tap(t, key('month_$cur'));
      expect(find.text('রসিদ পাঠান'), findsWidgets);
      Navigator.of(t.element(find.text('যা দিয়েছেন'))).pop();
      await settle(t);

      await tap(t, key('move_out'));
      await type(t, 'refund', '15000');
      await tap(t, key('move_out_save'));
      expect(book().tenant.active, isFalse);
      expect(book().credit, 0);

      Navigator.of(t.element(find.byType(Scaffold).last))
          .popUntil((r) => r.isFirst);
      await settle(t);
      for (final i in [1, 2, 3, 0]) {
        await tap(t, key('tab_$i'));
      }
      await t.runAsync(phone.store.sync);
      await settle(t);
      expect(server.rows['payments']!.length, 2);
      expect(phone.store.pending, 0);
    });

    testWidgets('many tenants: collect together, pick, delete (text ×$text)', (
      t,
    ) async {
      await open(t, text: text);
      await signUp(t);
      await t.runAsync(() async {
        for (final i in [1, 2, 3]) {
          await phone.store.saveTenant(
            Tenant(
              id: 't$i',
              name: 'ভাড়াটিয়া $i',
              unit: '$iএ',
              rent: 1234567.5,
              since: addMonth(cur, -i),
            ),
          );
        }
      });
      await settle(t);

      await tap(t, key('bulk'));
      await tap(t, key('bulk_t3'));
      await tap(t, key('bulk_save'));
      final s = phone.store;
      expect([for (final b in s.books) b.due(cur) > 0], [false, false, true]);
      expect(s.book('t2')!.payments.length, 3);

      await reach(t, key('open_t1'));
      await t.longPress(key('open_t1'));
      await settle(t);
      await tap(t, key('menu_pick'));
      await tap(t, key('open_t2'));
      await tap(t, key('picked_delete'));
      await tap(t, find.text('মুছে ফেলুন'));
      expect(s.books.single.id, 't3');
      await tap(t, find.text('ফিরিয়ে আনুন'));
      expect(s.books.length, 3);
      await tap(t, key('tab_2'));
      await reach(t, find.text('সবার খতিয়ান PDF'));
    });
  }

  testWidgets('a sign-in ended by the server asks for the PIN again', (
    t,
  ) async {
    await open(t);
    await signUp(t);
    server.revoked = true;
    await t.runAsync(phone.store.sync);
    await settle(t);
    expect(find.textContaining('মেয়াদ শেষ'), findsOneWidget);
    server.revoked = false;
    await type(t, 'pin', '482915');
    await tap(t, key('submit'));
    expect(key('tab_0'), findsOneWidget);
  });
}
