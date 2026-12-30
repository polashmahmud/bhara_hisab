import 'package:bhara_hisab/models.dart';
import 'package:bhara_hisab/services/contact.dart';
import 'package:bhara_hisab/services/reminder.dart';
import 'package:bhara_hisab/util/rent_calc.dart';
import 'package:bhara_hisab/util/rent_text.dart';
import 'package:flutter_test/flutter_test.dart';

const cur = '2026-12';

Tenant tenant({
  String since = '2026-10',
  double rent = 10000,
  double deposit = 0,
  double opening = 0,
  bool advance = true,
  bool proRate = false,
  String? moveIn,
  String? left,
}) => Tenant(
  id: 't1',
  name: 'রহিম',
  unit: '৩এ',
  rent: rent,
  since: since,
  deposit: deposit,
  openingDue: opening,
  advanceRent: advance,
  proRate: proRate,
  moveInDate: moveIn,
  leftDate: left,
);

Payment pay(String month, double amount, {double adv = 0, String? date}) =>
    Payment(
      id: '$month$amount',
      tenantId: 't1',
      month: month,
      date: date ?? '2026-12-05',
      amount: amount,
      fromAdvance: adv,
    );

List<String> months(List<RentRow> rows) => [for (final r in rows) r.month];

void main() {
  group('ledger', () {
    test('every month from the first to this one, unpaid ones owed', () {
      final b = Book(
        tenant(),
        payments: [pay('2026-10', 10000), pay('2026-11', 4000)],
      );
      final rows = b.ledger(cur);
      expect(months(rows), ['2026-10', '2026-11', '2026-12']);
      expect(
        [for (final r in rows) r.status],
        [RowStatus.paid, RowStatus.part, RowStatus.unpaid],
      );
      expect(b.due(cur), 16000);
      expect(b.payMonth(cur), '2026-11');
    });

    test('one who pays at month end does not owe the running month', () {
      final b = Book(tenant(advance: false));
      expect(months(b.ledger(cur)), ['2026-10', '2026-11']);
      expect(b.collectMonth(cur), '2026-11');
      expect(b.dueDate('2026-11', 5), '2026-12-05');
      expect(Book(tenant()).dueDate('2026-11', 5), '2026-11-05');
    });

    test('stops at the month the tenant left', () {
      expect(months(Book(tenant(left: '2026-11-20')).ledger(cur)), [
        '2026-10',
        '2026-11',
      ]);
      // Leaving settles the running month, even for one who pays at its end.
      expect(
        months(Book(tenant(advance: false, left: '2026-12-10')).ledger(cur)),
        ['2026-10', '2026-11', '2026-12'],
      );
    });

    test('part months are charged by the day', () {
      final b = Book(
        tenant(
          proRate: true,
          rent: 31000,
          moveIn: '2026-10-22',
          left: '2026-12-10',
        ),
      );
      final rows = b.ledger(cur);
      expect([for (final r in rows) r.rent], [10000, 31000, 10000]);
      expect(rows.first.rentDetail, '১০/৩১ দিন');
      expect(rows[1].rentDetail, '');
      expect(
        Book(tenant(moveIn: '2026-10-22')).ledger(cur).first.rent,
        10000,
        reason: 'a full month when days are not counted',
      );
    });

    test('a rent change leaves the months before it alone', () {
      final b = Book(
        tenant(),
        changes: const [
          RentChange(id: 'c', tenantId: 't1', month: '2026-12', amount: 12000),
        ],
      );
      expect([for (final r in b.ledger(cur)) r.rent], [10000, 10000, 12000]);
    });

    test('what was owed before the app comes first', () {
      final b = Book(
        tenant(opening: 5000),
        payments: [pay(openingMonth, 2000)],
      );
      expect(b.ledger(cur).first.opening, isTrue);
      expect(b.ledger(cur).first.left, 3000);
      expect(b.payMonth(cur), openingMonth);
      expect(b.due(cur), 33000);
    });

    test('rent for months ahead is kept, and not counted as owed', () {
      final b = Book(
        tenant(since: '2026-12'),
        payments: [pay('2026-12', 10000), pay('2027-01', 6000)],
      );
      expect(months(b.ahead(cur)), ['2027-01']);
      expect(b.due(cur), 0);
      expect(b.payMonth(cur), '2027-01', reason: 'still 4000 short');
    });

    test('money paid past the month of leaving stays in sight', () {
      final b = Book(
        tenant(left: '2026-11-30'),
        payments: [
          pay('2026-10', 10000),
          pay('2026-11', 10000),
          pay('2026-12', 10000),
        ],
      );
      expect(b.ahead(cur).single.status, RowStatus.advance);
      expect(b.payMonth(cur), isNull);
    });

    test('parts with paisa add up to exactly paid', () {
      final b = Book(
        tenant(since: cur, rent: 100.3),
        payments: [
          for (final a in [33.1, 33.1, 34.1]) pay(cur, a),
        ],
      );
      expect(b.row(cur).left, 0);
      expect(b.row(cur).status, RowStatus.paid);
    });
  });

  group('charges', () {
    const water = Charge(
      id: 'w',
      tenantId: 't1',
      info: ChargeInfo(name: 'পানি', amount: 500),
      since: '2026-11',
    );
    const power = Charge(
      id: 'e',
      tenantId: 't1',
      info: ChargeInfo(name: 'বিদ্যুৎ', metered: true, rate: 8.5),
    );
    final b = Book(
      tenant(),
      charges: const [water, power],
      readings: const [
        Reading(
          id: 'r',
          chargeId: 'e',
          month: '2026-11',
          previous: 100,
          current: 161,
        ),
      ],
    );

    test('are added from their month on, a meter once it is read', () {
      expect([for (final r in b.ledger(cur)) r.due], [10000, 11019, 10500]);
      expect(b.row('2026-11').charges.last.detail, '৬১ ইউনিট × ৳ ৮.৫০');
    });

    test('say which meters still wait', () {
      expect(b.unread('2026-12').single.id, 'e');
      expect(b.unread('2026-11'), isEmpty);
      expect(b.previousFor('e', '2026-12'), 161);
      expect(b.previousFor('e', '2026-11'), isNull);
    });
  });

  group('advance pot', () {
    final b = Book(
      tenant(deposit: 20000),
      advances: const [
        Advance(id: 'a', tenantId: 't1', date: '2026-11-01', amount: 5000),
        Advance(
          id: 'b',
          tenantId: 't1',
          date: '2026-11-02',
          amount: 2000,
          refund: true,
        ),
      ],
      payments: [pay('2026-10', 10000, adv: 8000)],
    );

    test('is what came in, less refunds and rent taken from it', () {
      expect(b.credit, 15000);
    });

    test('limits what a payment may take', () {
      expect(b.checkPayment('2026-11', 10000, 10000), isNull);
      expect(b.checkPayment('2026-11', 10001, 0), isNotNull);
      expect(b.checkPayment('2026-11', 0, 0), isNotNull);
      expect(b.checkPayment('2026-11', 5000, 6000), isNotNull);
      final poor = Book(tenant(deposit: 100));
      expect(poor.checkPayment('2026-10', 5000, 101), isNotNull);
    });

    test('keeps money that was already used', () {
      final used = Book(
        tenant(),
        advances: b.advances,
        payments: [pay('2026-10', 10000, adv: 1000)],
      );
      expect(used.credit, 2000);
      expect(used.canRemove(used.advances.first), isFalse);
      expect(used.canRemove(used.advances.last), isTrue);
    });

    test('is not income twice', () {
      expect(b.cashIn('2026-12'), 2000);
      expect(b.cashIn('2026'), 7000);
    });
  });

  test('the month at a glance counts each tenant once', () {
    final sum = MonthSum.of([
      Book(tenant(since: '2026-11'), payments: [pay('2026-12', 10000)]),
      Book(tenant(since: '2026-12'), payments: [pay('2026-12', 3000)]),
      Book(tenant(advance: false, since: '2026-11')),
      Book(tenant(left: '2026-10-30')),
      Book(tenant(since: '2027-01')),
    ], cur);
    expect(
      [sum.expected, sum.collected, sum.left, sum.older],
      [30000, 13000, 17000, 10000],
    );
    expect([sum.count, sum.paid], [3, 1]);
  });

  test('a tenant in one line', () {
    String line(Book b, [String today = '2026-12-08']) =>
        standing(b, today, 5).text;
    final now = tenant(since: cur);
    expect(line(Book(now)), '৩ দিন দেরি');
    expect(line(Book(now), '2026-12-05'), 'আজ দেওয়ার দিন');
    expect(line(Book(now), '2026-12-02'), 'আর ৩ দিন');
    expect(line(Book(now, payments: [pay(cur, 1000)])), 'আংশিক · ৩ দিন দেরি');
    expect(line(Book(now, payments: [pay(cur, 10000)])), 'শোধ');
    expect(line(Book(tenant())), '৩ মাস বাকি');
    expect(line(Book(tenant(opening: 1))), '৩ মাস ও আগের বকেয়া');
    expect(line(Book(tenant(since: '2027-01'))), 'জানুয়ারি ২০২৭ থেকে শুরু');
    expect(line(Book(tenant(left: '2026-12-01'))), 'বাকি রেখে গেছেন');
  });

  test('flats', () {
    expect(makeUnits(1, 2, 2, true), ['1A', '1B', '2A', '2B']);
    expect(makeUnits(3, 1, 2, false), ['301', '302']);
    const p = Property(id: 'p', name: 'বাড়ি', units: ['১A', '১B']);
    Book at(String unit, {String? left}) => Book(
      Tenant(
        id: unit,
        name: 'ক',
        unit: unit,
        rent: 1,
        since: cur,
        propertyId: 'p',
        leftDate: left,
      ),
    );
    expect(vacantUnits(p, [at('1a'), at('১B', left: '2026-12-01')]), ['১B']);
  });

  test('the message is a bill until something is paid', () {
    final unpaid = rentMessage(Book(tenant()), cur, building: 'নিজ বাড়ি');
    expect(unpaid, startsWith('ভাড়ার বিল'));
    expect(unpaid, contains('ফ্ল্যাট: নিজ বাড়ি · ৩এ'));
    expect(unpaid, contains('বাকি: ৳ ১০,০০০'));
    final paid = rentMessage(Book(tenant(), payments: [pay(cur, 10000)]), cur);
    expect(paid, startsWith('ভাড়ার রসিদ'));
    expect(paid, contains('পেয়েছি (৫ ডিসেম্বর, ক্যাশ): ৳ ১০,০০০'));
    expect(paid, contains('সম্পূর্ণ শোধ'));
  });

  test('WhatsApp numbers carry the country code', () {
    for (final p in ['01712-345678', '+8801712345678', '০১৭১২৩৪৫৬৭৮']) {
      expect(waNumber(p), '8801712345678', reason: p);
    }
  });

  test('reminders come at nine on the due day, never in the past', () {
    final at = reminderTimes(DateTime(2026, 12, 5, 9, 1), 5);
    expect(at.first, DateTime(2027, 1, 5, 9));
    expect(at.length, 12);
    expect(
      reminderTimes(DateTime(2026, 12, 5, 8), 5).first,
      DateTime(2026, 12, 5, 9),
    );
  });
}
