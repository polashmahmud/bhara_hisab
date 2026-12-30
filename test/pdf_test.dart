import 'dart:io';

import 'package:bhara_hisab/models.dart';
import 'package:bhara_hisab/services/rent_pdf.dart';
import 'package:bhara_hisab/util/rent_calc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final book = Book(
    const Tenant(
      id: 't',
      name: 'মোহাম্মদ রহিম',
      unit: '৩এ',
      rent: 12000,
      deposit: 20000,
      openingDue: 3000,
      since: '2024-10',
    ),
    payments: const [
      Payment(
        id: 'p',
        tenantId: 't',
        month: '2024-10',
        date: '2024-10-05',
        amount: 12000,
        fromAdvance: 2000,
      ),
    ],
  );
  final pages = <PdfTenant>[
    (book: book, building: 'নিজ বাড়ি'),
    (book: book, building: null),
  ];

  // Set PDF_DIR to keep them for a look.
  Future<void> check(String name, List<int> bytes) async {
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    if (Platform.environment['PDF_DIR'] case final dir?) {
      await File('$dir/$name').writeAsBytes(bytes);
    }
  }

  test('statements, each tenant on pages of their own', () async {
    await check('statement.pdf', await statementPdf(pages, '2026-12-30'));
  });

  test('one month for all', () async {
    await check('month.pdf', await monthPdf(pages, '2026-11', '2026-12-30'));
  });
}
