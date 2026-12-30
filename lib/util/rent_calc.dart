/// The rent ledger: what each month cost, what was paid, what is owed.
/// Pure functions of the stored rows, so everything on screen agrees.
library;

import 'dart:math' as math;

import '../models.dart';
import 'fmt.dart';

double _sum(Iterable<double> xs) => xs.fold(0, (a, b) => a + b);

/// To the paisa, so that a month paid in parts comes out at exactly zero.
double _paisa(double v) => (v * 100).round() / 100;

enum RowStatus { paid, part, unpaid, none, advance }

class ChargeLine {
  final String name;
  final double amount;
  final String detail;

  const ChargeLine(this.name, this.amount, [this.detail = '']);
}

/// One month of the ledger.
class RentRow {
  final String month;
  final double rent;

  /// `২০/৩১ দিন` when only part of the month was charged.
  final String rentDetail;
  final List<ChargeLine> charges;
  final double due;
  final double paid;

  const RentRow({
    required this.month,
    this.rent = 0,
    this.rentDetail = '',
    this.charges = const [],
    required this.due,
    required this.paid,
  });

  bool get opening => month == openingMonth;
  double get left => math.max(0, _paisa(due - paid));

  RowStatus get status => due <= 0
      ? (paid > 0 ? RowStatus.advance : RowStatus.none)
      : left <= 0
      ? RowStatus.paid
      : paid > 0
      ? RowStatus.part
      : RowStatus.unpaid;

  String get label => opening ? 'পূর্বের বকেয়া' : mLabel(month);
}

/// A tenant with everything recorded about them.
class Book {
  final Tenant tenant;

  /// Oldest first.
  final List<RentChange> changes;
  final List<Charge> charges;
  final List<Reading> readings;

  /// Newest first.
  final List<Payment> payments;
  final List<Advance> advances;
  final List<Document> documents;

  Book(
    this.tenant, {
    this.changes = const [],
    this.charges = const [],
    this.readings = const [],
    this.payments = const [],
    this.advances = const [],
    this.documents = const [],
  });

  String get id => tenant.id;

  double rentFor(String month) {
    var amount = tenant.rent;
    for (final c in changes) {
      if (c.month.compareTo(month) <= 0) amount = c.amount;
    }
    return amount;
  }

  Iterable<Charge> _chargesIn(String month) =>
      charges.where((c) => c.since == null || c.since!.compareTo(month) <= 0);

  Reading? readingOf(String chargeId, String month) => readings
      .where((r) => r.chargeId == chargeId && r.month == month)
      .firstOrNull;

  /// The latest figure before [month], where the next one starts.
  double? previousFor(String chargeId, String month) {
    Reading? last;
    for (final r in readings) {
      if (r.chargeId == chargeId &&
          r.month.compareTo(month) < 0 &&
          (last == null || r.month.compareTo(last.month) > 0)) {
        last = r;
      }
    }
    return last?.current;
  }

  /// Meters still to be read for [month]. Until then it is not billed.
  List<Charge> unread(String month) => month == openingMonth
      ? const []
      : [
          for (final c in _chargesIn(month))
            if (c.info.metered && readingOf(c.id, month) == null) c,
        ];

  double _paidFor(String month) => _paisa(
    _sum(payments.where((p) => p.month == month).map((p) => p.amount)),
  );

  /// Any month priced on its own, whether or not it is on the ledger yet.
  RentRow row(String month) {
    if (month == openingMonth) {
      return RentRow(
        month: month,
        due: tenant.openingDue,
        paid: _paidFor(month),
      );
    }
    final left = tenant.leftDate;
    if (month.compareTo(tenant.since) < 0 ||
        left != null && month.compareTo(monthOf(left)) > 0) {
      return RentRow(month: month, due: 0, paid: _paidFor(month));
    }

    var rent = rentFor(month);
    var detail = '';
    if (tenant.proRate) {
      final days = daysIn(month);
      final moveIn = tenant.moveInDate;
      final first = moveIn != null && monthOf(moveIn) == month
          ? dayOf(moveIn)
          : 1;
      final last = left != null && monthOf(left) == month ? dayOf(left) : days;
      final lived = math.max(0, last - first + 1);
      if (lived < days) {
        rent = (rent * lived / days).roundToDouble();
        detail = '${bn(lived)}/${bn(days)} দিন';
      }
    }

    final lines = [
      for (final c in _chargesIn(month))
        if (!c.info.metered)
          ChargeLine(c.info.name, c.info.amount)
        else if (readingOf(c.id, month) case final r? when r.units > 0)
          ChargeLine(
            c.info.name,
            (r.units * c.info.rate).roundToDouble(),
            '${num1(r.units)} ${c.info.unit} × ${tk(c.info.rate)}',
          ),
    ];
    return RentRow(
      month: month,
      rent: rent,
      rentDetail: detail,
      charges: lines,
      due: _paisa(rent + _sum(lines.map((l) => l.amount))),
      paid: _paidFor(month),
    );
  }

  /// The month whose rent is collected during [cur].
  String collectMonth(String cur) =>
      tenant.advanceRent ? cur : addMonth(cur, -1);

  /// The last month owed by [cur]: it stops where the tenant left.
  String lastMonth(String cur) {
    final due = collectMonth(cur);
    final left = tenant.leftDate;
    if (left == null) return due;
    final gone = monthOf(left);
    return gone.compareTo(cur) < 0 ? gone : cur;
  }

  /// Every month owed by [cur], oldest first, after what was owed before.
  List<RentRow> ledger(String cur) {
    final last = lastMonth(cur);
    return [
      if (tenant.openingDue > 0) row(openingMonth),
      for (var m = tenant.since; m.compareTo(last) <= 0; m = addMonth(m, 1))
        row(m),
    ];
  }

  /// Months outside the ledger that money was already taken for.
  List<RentRow> ahead(String cur) {
    final on = {for (final r in ledger(cur)) r.month};
    final months = {
      for (final p in payments)
        if (!on.contains(p.month)) p.month,
    }.toList()..sort();
    return [for (final m in months) row(m)];
  }

  List<RentRow> owed(String cur) => [
    for (final r in ledger(cur))
      if (r.left > 0) r,
  ];

  double due(String cur) => _paisa(_sum(owed(cur).map((r) => r.left)));

  /// What is left in the advance pot.
  double get credit => math.max(
    0,
    _paisa(
      tenant.deposit +
          _sum(advances.map((a) => a.refund ? -a.amount : a.amount)) -
          _sum(payments.map((p) => p.fromAdvance)),
    ),
  );

  /// Where the next payment goes: the oldest month owed, else the first month
  /// still open, which is then paid ahead. Null when nothing can be owed.
  String? payMonth(String cur) {
    if (owed(cur).firstOrNull case final r?) return r.month;
    if (!tenant.active) return null;
    var m = lastMonth(cur);
    m = m.compareTo(tenant.since) < 0 ? tenant.since : addMonth(m, 1);
    for (var i = 0; i < 24 && row(m).left <= 0; i++) {
      m = addMonth(m, 1);
    }
    return m;
  }

  /// The day [month]'s rent is asked for.
  String dueDate(String month, int dueDay) =>
      '${tenant.advanceRent ? month : addMonth(month, 1)}-'
      '${dueDay.toString().padLeft(2, '0')}';

  /// Money received during [period] (a month, or a year), whatever it paid
  /// for. Taking from the pot is not receiving.
  double cashIn(String period) =>
      _sum(
        payments.where((p) => p.date.startsWith(period)).map((p) => p.cash),
      ) +
      _sum(
        advances
            .where((a) => !a.refund && a.date.startsWith(period))
            .map((a) => a.amount),
      );

  // ── What the forms may save ─────────────────────────────────────────────

  String? checkPayment(String month, double amount, double fromAdvance) {
    if (amount <= 0) return 'কত টাকা নিলেন লিখুন';
    final left = row(month).left;
    if (amount > left) {
      return '${row(month).label}: বাকি ${tk(left)}। বেশি নিলে বাকিটা “অগ্রিম যোগ” থেকে রাখুন';
    }
    if (fromAdvance > amount) return 'অগ্রিম থেকে কাটা টাকা মোটের বেশি হবে না';
    if (fromAdvance > credit) return 'হাতে অগ্রিম আছে ${tk(credit)}';
    return null;
  }

  /// Money already used can not be taken out of the pot.
  bool canRemove(Advance a) => a.refund || a.amount <= credit;
}

/// All active tenants in one month: the figures at the top of the home page.
class MonthSum {
  final double expected;
  final double collected;

  /// Owed from the months before.
  final double older;

  /// Tenants with rent this month, and those of them who have paid it.
  final int count;
  final int paid;

  const MonthSum({
    required this.expected,
    required this.collected,
    required this.older,
    required this.count,
    required this.paid,
  });

  double get left => math.max(0, _paisa(expected - collected));

  factory MonthSum.of(Iterable<Book> books, String cur) {
    var expected = 0.0, collected = 0.0, older = 0.0;
    var count = 0, paid = 0;
    for (final b in books.where((b) => b.tenant.active)) {
      final month = b.collectMonth(cur);
      for (final r in b.ledger(cur)) {
        if (r.month != month) {
          older += r.left;
        } else if (r.due > 0) {
          expected += r.due;
          collected += math.min(r.paid, r.due);
          count++;
          if (r.left <= 0) paid++;
        }
      }
    }
    return MonthSum(
      expected: expected,
      collected: collected,
      older: older,
      count: count,
      paid: paid,
    );
  }
}

/// How a tenant stands, in one line. [months] owed picks the colour.
({int months, String text}) standing(Book b, String today, int dueDay) {
  final cur = monthOf(today);
  final owed = b.owed(cur);
  if (owed.isEmpty) {
    if (!b.tenant.active) return (months: 0, text: 'হিসাব শোধ');
    if (b.ledger(cur).isEmpty) {
      return (months: 0, text: '${mLabel(b.tenant.since)} থেকে শুরু');
    }
    return (months: 0, text: 'শোধ');
  }
  final rows = owed.where((r) => !r.opening).toList();
  if (!b.tenant.active) return (months: owed.length, text: 'বাকি রেখে গেছেন');
  if (owed.length > 1) {
    return (
      months: owed.length,
      text: rows.length == owed.length
          ? '${bn(rows.length)} মাস বাকি'
          : '${bn(rows.length)} মাস ও আগের বকেয়া',
    );
  }
  if (rows.isEmpty) return (months: 1, text: 'আগের বকেয়া');
  final late = daysBetween(b.dueDate(rows.single.month, dueDay), today);
  final part = rows.single.paid > 0 ? 'আংশিক · ' : '';
  return (
    months: 1,
    text:
        part +
        switch (late) {
          < 0 => 'আর ${bn(-late)} দিন',
          0 => 'আজ দেওয়ার দিন',
          _ => '${bn(late)} দিন দেরি',
        },
  );
}

/// Flats nobody lives in now.
List<String> vacantUnits(Property p, Iterable<Book> books) {
  final taken = {
    for (final b in books)
      if (b.tenant.active && b.tenant.propertyId == p.id)
        unitKey(b.tenant.unit),
  };
  return [
    for (final u in p.units)
      if (!taken.contains(unitKey(u))) u,
  ];
}

/// Flats are the same whatever the case, spacing or script of their digits.
String unitKey(String unit) => bnToEn(unit.trim().toLowerCase());

/// `৪` floors of `২` from floor `১`: 101, 102, 201… or 1A, 1B, 2A…
List<String> makeUnits(int from, int floors, int perFloor, bool letters) => [
  for (var f = from; f < from + floors; f++)
    for (var i = 0; i < perFloor; i++)
      letters
          ? '$f${String.fromCharCode(65 + i)}'
          : '$f${(i + 1).toString().padLeft(2, '0')}',
];
