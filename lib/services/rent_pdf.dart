import 'dart:typed_data';

import 'package:bangla_pdf/widgets.dart' as pw;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';

import '../models.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';

/// A tenant with the name of their building, which the ledger does not know.
typedef PdfTenant = ({Book book, String? building});

String _flat(PdfTenant p) => p.building == null
    ? p.book.tenant.unit
    : '${p.building} · ${p.book.tenant.unit}';

/// Every month of each tenant, one after another.
Future<Uint8List> statementPdf(List<PdfTenant> pages, String today) async {
  final doc = await _document();
  final cur = monthOf(today);
  for (final p in pages) {
    final b = p.book;
    final rows = [...b.ledger(cur), ...b.ahead(cur)];
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (_) => [
          ..._head('ভাড়ার খতিয়ান', '${b.tenant.name} · ${_flat(p)}'),
          _line('ভাড়া শুরু', mLabel(b.tenant.since)),
          if (b.tenant.leftDate case final d?) _line('চলে গেছেন', dmy(d)),
          _line('মাসিক ভাড়া', tk(b.rentFor(cur))),
          _line('হাতে অগ্রিম', tk(b.credit)),
          _line('মোট বাকি', tk(b.due(cur)), bold: true),
          pw.SizedBox(height: 12),
          _table(
            ['মাস', 'প্রাপ্য', 'নগদ', 'অগ্রিম থেকে', 'বাকি'],
            [
              for (final r in rows)
                [
                  r.label,
                  tk(r.due),
                  tk(_paid(b, r, (x) => x.cash)),
                  tk(_paid(b, r, (x) => x.fromAdvance)),
                  tk(r.left),
                ],
            ],
          ),
          pw.SizedBox(height: 10),
          _made(today),
        ],
      ),
    );
  }
  return doc.save();
}

double _paid(Book b, RentRow r, double Function(Payment p) part) => b.payments
    .where((p) => p.month == r.month)
    .fold(0, (sum, p) => sum + part(p));

/// Who paid and who did not in [month].
Future<Uint8List> monthPdf(
  List<PdfTenant> pages,
  String month,
  String today,
) async {
  final doc = await _document();
  final rows = [
    for (final p in pages)
      if (p.book
              .ledger(monthOf(today))
              .where((r) => r.month == month)
              .firstOrNull
          case final r?)
        (p, r),
  ];
  double sum(double Function(RentRow r) f) =>
      rows.fold(0, (a, x) => a + f(x.$2));
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      build: (_) => [
        ..._head('ভাড়া আদায়ের হিসাব', mLabel(month)),
        _table(
          ['ভাড়াটিয়া', 'ফ্ল্যাট', 'প্রাপ্য', 'আদায়', 'বাকি'],
          [
            for (final (p, r) in rows)
              [p.book.tenant.name, _flat(p), tk(r.due), tk(r.paid), tk(r.left)],
          ],
          text: 2,
        ),
        pw.SizedBox(height: 12),
        _line('মোট প্রাপ্য', tk(sum((r) => r.due))),
        _line('মোট আদায়', tk(sum((r) => r.paid))),
        _line('মোট বাকি', tk(sum((r) => r.left)), bold: true),
        pw.SizedBox(height: 10),
        _made(today),
      ],
    ),
  );
  return doc.save();
}

Future<pw.Document> _document() async {
  Future<pw.Font> font(String cut) async => pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSansBengali-$cut.ttf'),
  );
  return pw.Document(
    theme: pw.ThemeData.withFont(
      base: await font('Regular'),
      bold: await font('Bold'),
    ),
  );
}

List<pw.Widget> _head(String title, String detail) => [
  pw.Text(
    title,
    style: const pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
  ),
  pw.SizedBox(height: 2),
  pw.Text(
    detail,
    style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
  ),
  pw.SizedBox(height: 8),
  pw.Divider(color: PdfColors.grey400, height: 1),
  pw.SizedBox(height: 10),
];

pw.Widget _made(String today) => pw.Text(
  'তৈরি: ${dmy(today)}',
  style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
);

pw.Widget _line(String k, String v, {bool bold = false}) => pw.Padding(
  padding: const pw.EdgeInsets.only(bottom: 5),
  child: pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Text(
        k,
        style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey800),
      ),
      pw.Text(v, style: _weight(11, bold)),
    ],
  ),
);

pw.TextStyle _weight(double size, bool bold) => pw.TextStyle(
  fontSize: size,
  fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
);

/// The first [text] columns are words, the rest money.
pw.Widget _table(List<String> head, List<List<String>> rows, {int text = 1}) {
  pw.Widget cell(int column, String s, {bool bold = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
    child: pw.Text(
      s,
      textAlign: column < text ? pw.TextAlign.left : pw.TextAlign.right,
      style: _weight(9.5, bold),
    ),
  );
  return pw.Table(
    border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
    columnWidths: {
      for (var i = 0; i < head.length; i++)
        i: pw.FlexColumnWidth(i < text ? 2 : 1.5),
    },
    children: [
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: PdfColors.grey200),
        children: [for (final (i, h) in head.indexed) cell(i, h, bold: true)],
      ),
      for (final r in rows)
        pw.TableRow(children: [for (final (i, c) in r.indexed) cell(i, c)]),
    ],
  );
}
