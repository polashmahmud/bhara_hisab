import 'package:bhara_hisab/data/store.dart';
import 'package:bhara_hisab/main.dart';
import 'package:bhara_hisab/models.dart';
import 'package:bhara_hisab/util/fmt.dart';
import 'package:bhara_hisab/util/rent_calc.dart';
import 'package:bhara_hisab/widgets/parts.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Finder key(String k) => find.byKey(ValueKey(k));

/// As the Windows app, whatever runs the tests.
void windowTest(String name, WidgetTesterCallback body) => testWidgets(
  name,
  body,
  variant: TargetPlatformVariant.only(TargetPlatform.windows),
);

void main() {
  late FakeServer server;
  late Phone phone;

  setUpAll(() async {
    final font = FontLoader('Noto Sans Bengali')
      ..addFont(rootBundle.load('assets/fonts/NotoSansBengali-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/NotoSansBengali-Bold.ttf'));
    await font.load();
  });

  Future<void> open(
    WidgetTester t, {
    double text = 1,
    Size size = const Size(1008, 600),
  }) async {
    // The smallest window, less its frame; an overflow anywhere fails the test.
    t.view.physicalSize = size;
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
    final lists = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .hitTestable();
    for (var n = lists.evaluate().length - 1; n >= 0; n--) {
      for (final by in [-250.0, 250.0]) {
        for (var i = 0; i < 20 && f.evaluate().isEmpty; i++) {
          await t.drag(lists.at(n), Offset(0, by), warnIfMissed: false);
          await t.pumpAndSettle();
        }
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
    windowTest('a building, a tenant and two months of rent (text ×$text)', (
      t,
    ) async {
      await open(t, text: text);
      await signUp(t);

      // The first steps, with no tabs around them.
      expect(key('tab_0'), findsNothing);
      await tap(t, key('setup_building'));
      await type(t, 'p_name', 'নিজ বাড়ি');
      await tap(t, find.bySemanticsLabel('কয় তলায় ফ্ল্যাট আছে কমান'));
      await tap(t, find.bySemanticsLabel('কয় তলায় ফ্ল্যাট আছে কমান'));
      await tap(t, key('p_save'));
      expect(phone.store.properties.single.units, ['১A', '১B', '২A', '২B']);

      await tap(t, key('setup_charge'));
      await type(t, 'charge_name', 'পানি');
      await type(t, 'charge_price', '500');
      await tap(t, key('charge_save'));
      await tap(t, key('setup_charges_done'));

      await tap(t, key('setup_tenant'));
      // A later tab does not open over a missing name.
      await tap(t, key('t_tab_3'));
      expect(find.text('ভাড়াটিয়ার নাম লিখুন'), findsOneWidget);
      await type(t, 't_name', 'মোহাম্মদ রহিম উদ্দিন চৌধুরী');
      await type(t, 't_phone', '০১৭১২৩৪৫৬৭৯');
      await tap(t, key('t_next'));
      await tap(t, key('t_next'));
      expect(find.text('কোন ফ্ল্যাট বলুন'), findsOneWidget);
      await tap(t, key('unit_১B'));
      await tap(t, key('t_next'));
      await type(t, 't_rent', '১২০০০');
      await tap(
        t,
        find.descendant(
          of: key('t_advance_rent'),
          matching: find.byType(Switch),
        ),
      );
      await reach(t, find.textContaining('থেকে ভাড়া'));
      await tap(t, find.bySemanticsLabel('আগেরটি'));
      await tap(t, find.text('জামানত ও পুরোনো বকেয়া'));
      await type(t, 't_deposit', '20000');
      await tap(t, key('t_next'));
      await tap(t, key('t_save'));
      expect(book().tenant.unit, '১B');
      expect(book().tenant.since, addMonth(cur, -1));
      expect(book().due(cur), 24000);

      expect(book().charges, isEmpty);

      expect(key('tab_0'), findsNothing);
      await tap(t, key('setup_finish'));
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
      await tap(t, key('view_1'));
      await tap(t, key('add_charge'));
      await type(t, 'charge_name', 'বিদ্যুৎ');
      await tap(t, key('seg_true'));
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

      await tap(t, key('view_0'));
      await tap(t, key('month_$cur'));
      expect(find.text('রসিদ পাঠান'), findsWidgets);
      Navigator.of(t.element(find.text('যা দিয়েছেন'))).pop();
      await settle(t);

      await tap(t, key('view_2'));
      await tap(t, key('move_out'));
      await type(t, 'refund', '15000');
      await tap(t, key('move_out_save'));
      expect(book().tenant.active, isFalse);
      expect(book().credit, 0);

      for (final i in [1, 2, 3, 0]) {
        await tap(t, key('tab_$i'));
      }
      await t.runAsync(phone.store.sync);
      await settle(t);
      expect(server.rows['payments']!.length, 2);
      expect(phone.store.pending, 0);
    });

    windowTest('many tenants: collect together, pick, delete (text ×$text)', (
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
      await t.tap(key('open_t1'), buttons: kSecondaryButton);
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

  windowTest('a sign-in ended by the server asks for the PIN again', (t) async {
    await open(t);
    await signUp(t);
    server.revoked = true;
    await t.runAsync(phone.store.sync);
    await settle(t);
    expect(find.textContaining('মেয়াদ শেষ'), findsOneWidget);
    server.revoked = false;
    await type(t, 'pin', '482915');
    await tap(t, key('submit'));
    expect(key('setup_building'), findsOneWidget);
  });

  windowTest('the first steps can be left and come back to', (t) async {
    await open(t);
    await signUp(t);
    await tap(t, key('setup_skip'));
    expect(key('tab_0'), findsOneWidget);
    await tap(t, key('tab_3'));
    await tap(t, key('guide'));
    await reach(t, find.text('ভাড়াটিয়া চলে গেলে'));
    Navigator.of(t.element(find.text('ভাড়াটিয়া চলে গেলে'))).pop();
    await settle(t);
    await tap(t, key('tab_0'));
    await tap(t, key('setup_again'));
    await tap(t, key('setup_building'));
    await type(t, 'p_name', 'বাড়ি');
    await tap(t, key('p_save'));
    await tap(t, key('setup_charges_done'));
    await tap(t, key('setup_tenant'));

    // A charge written in the form comes ticked, a flat may be typed.
    await type(t, 't_name', 'করিম');
    await tap(t, key('t_next'));
    await tap(t, key('unit_other'));
    await type(t, 't_unit', 'ছাদ');
    await tap(t, key('t_next'));
    await type(t, 't_rent', '5000');
    await tap(t, key('t_next'));
    await tap(t, key('t_add_charge'));
    await type(t, 'charge_name', 'পানি');
    await type(t, 'charge_price', '300');
    await tap(t, key('charge_save'));
    await tap(t, key('t_save'));
    expect(book().tenant.unit, 'ছাদ');
    expect(book().tenant.propertyId, phone.store.properties.single.id);
    // Rent is asked for once the month is over, unless said otherwise.
    expect(book().tenant.advanceRent, isFalse);
    expect(book().due(cur), 0);
    expect(book().due(addMonth(cur, 1)), 5300);
  });

  windowTest('a building shows its own vacant flats', (t) async {
    await open(t);
    await signUp(t);
    await t.runAsync(() async {
      for (final (id, units) in [
        ('a', ['১A', '১B']),
        ('b', ['১A', '২০১']),
      ]) {
        await phone.store.saveProperty(
          Property(id: id, name: 'ভবন $id', units: units),
        );
      }
    });
    await settle(t);
    await tap(t, key('add_tenant'));
    await type(t, 't_name', 'করিম');
    await tap(t, key('t_next'));
    expect(key('unit_১A'), findsNothing);
    await tap(t, key('t_next'));
    expect(find.text('কোন ভবন বাছুন'), findsOneWidget);
    await tap(t, key('building_a'));
    await tap(t, key('unit_১B'));
    await tap(t, key('building_b'));
    expect(key('unit_১B'), findsNothing);
    expect(key('unit_২০১'), findsOneWidget);
    // The flat picked in the first building does not carry over.
    await tap(t, key('t_next'));
    expect(find.text('কোন ফ্ল্যাট বলুন'), findsOneWidget);
    await tap(t, key('unit_২০১'));
    await tap(t, key('t_next'));
    await type(t, 't_rent', '5000');
    // Escape goes back one step, with everything kept.
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(t);
    await tap(t, key('t_tab_3'));
    await tap(t, key('t_save'));
    expect(book().tenant.propertyId, 'b');
    expect(book().tenant.unit, '২০১');

    // An edit is one page and has the rest.
    await tap(t, key('open_${book().id}'));
    await tap(t, key('edit_tenant'));
    await tap(t, find.text('এনআইডি ও আরও তথ্য'));
    await tap(t, key('t_save'));
    expect(book().tenant.rent, 5000);
  });

  for (final text in [1.0, 1.4]) {
    windowTest('a reset asks first, then starts over (text ×$text)', (t) async {
      await open(t, text: text);
      await signUp(t);
      await t.runAsync(() async {
        await phone.store.setSetup(SetupMark.done);
        await phone.store.saveProperty(
          const Property(id: 'a', name: 'বাড়ি', units: ['১A']),
        );
      });
      await settle(t);
      await tap(t, key('tab_3'));
      await tap(t, key('reset'));
      await tap(t, key('reset_no'));
      expect(phone.store.properties, hasLength(1));

      server.offline = true;
      await tap(t, key('reset'));
      await tap(t, key('reset_yes'));
      expect(find.textContaining('ইন্টারনেট দেখুন'), findsWidgets);
      expect(phone.store.properties, hasLength(1));

      server.offline = false;
      await t.tap(key('reset_yes'));
      await t.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      // Neither Escape nor a click outside closes it half way.
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.tapAt(const Offset(10, 10));
      await t.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await settle(t);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(key('setup_building'), findsOneWidget);
      expect(phone.session.signedIn, isTrue);
    });
  }

  Future<void> withTenants(WidgetTester t) async {
    await signUp(t);
    await t.runAsync(() async {
      await phone.store.setSetup(SetupMark.done);
      for (final i in [1, 2]) {
        await phone.store.saveTenant(
          Tenant(
            id: 't$i',
            name: 'ভাড়াটিয়া $i',
            unit: '$iএ',
            phone: '0171234567$i',
            rent: 5000,
            since: addMonth(cur, -i),
          ),
        );
      }
    });
    await settle(t);
  }

  Future<void> ctrl(WidgetTester t, LogicalKeyboardKey k) async {
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(k);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(t);
  }

  windowTest('the keyboard alone: sections, search, a new tenant, rent', (
    t,
  ) async {
    await open(t);
    await withTenants(t);
    await ctrl(t, LogicalKeyboardKey.digit3);
    expect(find.text('মাসে মাসে আদায়').hitTestable(), findsOneWidget);

    await ctrl(t, LogicalKeyboardKey.keyF);
    t.testTextInput.enterText('২এ');
    await settle(t);
    expect(key('open_t1'), findsNothing);
    expect(key('open_t2'), findsOneWidget);
    t.testTextInput.enterText('');
    await settle(t);

    await ctrl(t, LogicalKeyboardKey.keyN);
    await type(t, 't_name', 'করিম');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(t);
    await type(t, 't_unit', '৩এ');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(t);
    await type(t, 't_rent', '7000');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(t);
    // No field on the last page, and Enter still works.
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(t);
    final added = phone.store.books.firstWhere((b) => b.tenant.name == 'করিম');
    expect(added.tenant.rent, 7000);
    // The one just added is open beside the list.
    expect(find.text('করিম').hitTestable(), findsNWidgets(2));

    // The amount is ready to type, Enter takes it, Escape would not.
    await tap(t, key('open_t1'));
    await tap(t, key('pay'));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(t);
    expect(key('pay_save'), findsNothing);
    expect(phone.store.book('t1')!.payments, isEmpty);
    await tap(t, key('pay'));
    // The whole amount is filled in: Enter alone takes it.
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(t);
    expect(phone.store.book('t1')!.payments.single.amount, 5000);
  });

  windowTest('Enter on a focused button presses that one only', (t) async {
    await open(t);
    var no = 0, yes = 0;
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Material(
          child: EnterScope(
            focusNode: focus,
            child: Column(
              children: [
                AppButton('না', kind: ButtonKind.soft, onTap: () => no++),
                AppButton('হ্যাঁ', onTap: () => yes++),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    expect((no, yes), (0, 1));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    expect((no, yes), (1, 1));
  });

  windowTest('a wide window has the ledger and the rest side by side', (
    t,
  ) async {
    await open(t, size: const Size(1920, 1040));
    await withTenants(t);
    expect(find.text('খতিয়ান'), findsOneWidget);
    expect(key('month_$cur'), findsOneWidget);
    expect(key('add_advance'), findsOneWidget);
    for (final i in [1, 2, 3, 0]) {
      await tap(t, key('tab_$i'));
    }
  });

  windowTest('a flat on the buildings page opens its tenant', (t) async {
    await open(t);
    await withTenants(t);
    await t.runAsync(() async {
      await phone.store.saveProperty(
        const Property(id: 'a', name: 'বাড়ি', units: ['৯এ']),
      );
      await phone.store.saveTenant(
        Tenant(
          id: 't9',
          name: 'সালমা',
          unit: '৯এ',
          propertyId: 'a',
          rent: 5000,
          since: cur,
        ),
      );
    });
    await settle(t);
    await tap(t, key('tab_1'));
    await tap(t, find.text('সালমা').hitTestable());
    expect(key('tab_0'), findsOneWidget);
    expect(find.text('বাড়ি · ৯এ').hitTestable(), findsOneWidget);
  });
}
