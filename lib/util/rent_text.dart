import 'fmt.dart';
import 'rent_calc.dart';

/// The message for one month: a bill while it is owed, a receipt once paid.
String rentMessage(Book b, String month, {String? building}) {
  final t = b.tenant;
  final r = b.row(month);
  final pays = b.payments.where((p) => p.month == month);
  const rule = '--------------------------';
  return [
    r.paid > 0 ? 'ভাড়ার রসিদ' : 'ভাড়ার বিল',
    rule,
    'ভাড়াটিয়া: ${t.name}',
    'ফ্ল্যাট: ${building == null ? t.unit : '$building · ${t.unit}'}',
    if (!r.opening) 'মাস: ${r.label}',
    rule,
    if (r.opening) 'পূর্বের বকেয়া: ${tk(r.due)}',
    if (!r.opening)
      'ভাড়া${r.rentDetail.isEmpty ? '' : ' (${r.rentDetail})'}: ${tk(r.rent)}',
    for (final c in r.charges)
      '${c.name}${c.detail.isEmpty ? '' : ' (${c.detail})'}: ${tk(c.amount)}',
    if (r.charges.isNotEmpty) 'মোট: ${tk(r.due)}',
    for (final p in pays.toList().reversed)
      'পেয়েছি (${dm(p.date)}, ${p.via}): ${tk(p.amount)}',
    r.left > 0 ? 'বাকি: ${tk(r.left)}' : 'সম্পূর্ণ শোধ ✅',
    rule,
    'ধন্যবাদ!',
  ].join('\n');
}
