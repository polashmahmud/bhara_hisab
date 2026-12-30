import 'package:clock/clock.dart';

const _bnDigits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];

const kMonths = [
  'জানুয়ারি',
  'ফেব্রুয়ারি',
  'মার্চ',
  'এপ্রিল',
  'মে',
  'জুন',
  'জুলাই',
  'আগস্ট',
  'সেপ্টেম্বর',
  'অক্টোবর',
  'নভেম্বর',
  'ডিসেম্বর',
];

const _monthsShort = [
  'জানু',
  'ফেব',
  'মার্চ',
  'এপ্রি',
  'মে',
  'জুন',
  'জুলা',
  'আগ',
  'সেপ',
  'অক্টো',
  'নভে',
  'ডিসে',
];

const _weekdays = [
  'সোমবার',
  'মঙ্গলবার',
  'বুধবার',
  'বৃহস্পতিবার',
  'শুক্রবার',
  'শনিবার',
  'রবিবার',
];

// ── Digits and money ──────────────────────────────────────────────────────

/// [v] with Bangla digits.
String bn(Object v) => v.toString().replaceAllMapped(
  RegExp('[0-9]'),
  (m) => _bnDigits[int.parse(m[0]!)],
);

/// [s] with Bangla digits turned back into 0-9.
String bnToEn(String s) {
  var out = s;
  for (var i = 0; i < 10; i++) {
    out = out.replaceAll(_bnDigits[i], '$i');
  }
  return out;
}

/// A number typed by a person, in either set of digits.
double? parseNum(String s) {
  final v = double.tryParse(bnToEn(s.trim()).replaceAll(',', ''));
  return v != null && v.isFinite ? v : null;
}

/// One decimal, without a pointless `.0`.
String num1(num v) {
  final r = (v * 10).round() / 10;
  return bn(r == r.roundToDouble() ? r.toInt() : r.toStringAsFixed(1));
}

/// [v] as Bangla text for an input: no trailing zeros, at most [decimals].
String editNum(num? v, {int decimals = 3}) {
  if (v == null) return '';
  if (v == v.roundToDouble()) return bn(v.toInt());
  return bn(v.toStringAsFixed(decimals).replaceFirst(RegExp(r'\.?0+$'), ''));
}

/// `৳ ১,২৩৪` — paisa only when there is some.
String tk(num v) {
  final s = money2(v);
  return s.endsWith('.০০') ? s.substring(0, s.length - 3) : s;
}

String tkRound(num v) => tk(v.roundToDouble());

/// `৳ ১,২৩৪.৫০` — always two paisa digits.
String money2(num v) {
  final paisa = (v.abs() * 100).round();
  final frac = (paisa % 100).toString().padLeft(2, '0');
  final sign = v < 0 && paisa > 0 ? '−' : '';
  return '$sign৳ ${bn(_group('${paisa ~/ 100}'))}.${bn(frac)}';
}

/// Commas the South Asian way: 12,34,567.
String _group(String d) {
  if (d.length <= 3) return d;
  final rest = d
      .substring(0, d.length - 3)
      .replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+$)'), (m) => '${m[1]},');
  return '$rest,${d.substring(d.length - 3)}';
}

String pct(num v) => '${bn(v.round())}%';

double roundUp10(double v) => (v / 10).ceilToDouble() * 10;

// ── Dates: `yyyy-MM-dd` days and `yyyy-MM` months, as plain strings ────────

String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String todayStr() => ymd(clock.now());

String curMonth() => todayStr().substring(0, 7);

/// UTC, so that adding days never lands on a clock change.
DateTime? parseDate(String s) {
  if (s.length < 10) return null;
  final d = DateTime.tryParse('${s.substring(0, 10)}T00:00:00Z');
  return d != null && ymd(d) == s.substring(0, 10) ? d : null;
}

int dayOf(String date) => int.parse(date.substring(8, 10));

String monthOf(String date) => date.substring(0, 7);

int daysBetween(String a, String b) {
  final da = parseDate(a);
  final db = parseDate(b);
  return da == null || db == null ? 0 : db.difference(da).inDays;
}

String addDays(String date, int n) =>
    ymd(parseDate(date)!.add(Duration(days: n)));

String addMonth(String month, int n) {
  final y = int.parse(month.substring(0, 4));
  final m = int.parse(month.substring(5, 7));
  return ymd(DateTime.utc(y, m + n)).substring(0, 7);
}

int daysIn(String month) => DateTime.utc(
  int.parse(month.substring(0, 4)),
  int.parse(month.substring(5, 7)) + 1,
  0,
).day;

String monthEnd(String month) => '$month-${daysIn(month)}';

/// `৩০ নভেম্বর`
String dm(String date) {
  final d = parseDate(date);
  return d == null ? date : '${bn(d.day)} ${kMonths[d.month - 1]}';
}

/// `৩০ নভেম্বর ২০২৬`
String dmy(String date) {
  final d = parseDate(date);
  return d == null ? date : '${dm(date)} ${bn(d.year)}';
}

/// `নভেম্বর ২০২৬`
String mLabel(String month) =>
    '${kMonths[int.parse(month.substring(5, 7)) - 1]} ${bn(month.substring(0, 4))}';

String mShort(String month) =>
    _monthsShort[int.parse(month.substring(5, 7)) - 1];

/// `আজ` / `গতকাল` / `৫ দিন আগে`
String ago(String date, String today) => switch (daysBetween(date, today)) {
  0 => 'আজ',
  1 => 'গতকাল',
  < 0 => dm(date),
  final d => '${bn(d)} দিন আগে',
};

/// `আজ · ৩০ নভেম্বর`, else `রবিবার · ২৮ নভেম্বর`; the year when it differs.
String dayLabel(String date, String today) {
  final d = parseDate(date);
  if (d == null) return date;
  final head = switch (daysBetween(date, today)) {
    0 => 'আজ',
    1 => 'গতকাল',
    _ => _weekdays[d.weekday - 1],
  };
  final sameYear = date.substring(0, 4) == today.substring(0, 4);
  return '$head · ${sameYear ? dm(date) : dmy(date)}';
}
