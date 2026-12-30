import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';

/// Writes down a sub-meter for one month.
Future<void> openReadingSheet(
  BuildContext context,
  String tenantId,
  Charge charge,
  String month,
) async {
  final b = context.read<Store>().book(tenantId);
  if (b == null) return;
  await showAppSheet<void>(context, (_) => _ReadingForm(b, charge, month));
}

class _ReadingForm extends StatefulWidget {
  final Book book;
  final Charge charge;
  final String month;

  const _ReadingForm(this.book, this.charge, this.month);

  @override
  State<_ReadingForm> createState() => _ReadingFormState();
}

class _ReadingFormState extends State<_ReadingForm> {
  late final _store = context.read<Store>();
  late final Reading? _old = widget.book.readingOf(
    widget.charge.id,
    widget.month,
  );
  late final _previous = TextEditingController(
    text: editNum(
      _old?.previous ?? widget.book.previousFor(widget.charge.id, widget.month),
    ),
  );
  late final _current = TextEditingController(text: editNum(_old?.current));
  String? _error;

  @override
  void dispose() {
    _previous.dispose();
    _current.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final previous = parseNum(_previous.text);
    final current = parseNum(_current.text);
    final error = previous == null
        ? 'আগের রিডিং লিখুন'
        : current == null
        ? 'এখনকার রিডিং লিখুন'
        : current < previous
        ? 'এখনকার রিডিং আগেরটার চেয়ে কম হতে পারে না'
        : null;
    setState(() => _error = error);
    if (error != null) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    await _store.saveReading(
      Reading(
        id: _old?.id ?? Store.newId(),
        chargeId: widget.charge.id,
        month: widget.month,
        previous: previous!,
        current: current!,
      ),
    );
    nav.pop();
    showToast(messenger, '${widget.charge.info.name}-এর রিডিং রাখা হয়েছে');
  }

  Future<void> _delete() async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final undo = await _store.delete('readings', _old!.id);
    nav.pop();
    showToast(messenger, 'রিডিং মুছে ফেলা হয়েছে', undo: undo);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.charge.info;
    final units =
        (parseNum(_current.text) ?? 0) - (parseNum(_previous.text) ?? 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHead(
          '${c.name} রিডিং',
          '${mLabel(widget.month)} · ${chargePrice(c)}',
        ),
        RowsCard(
          rows: [
            FieldRow(
              'আগের রিডিং',
              _previous,
              key: const ValueKey('reading_previous'),
              number: true,
              hint: '০',
              onChanged: (_) => setState(() {}),
            ),
            FieldRow(
              'এখনকার রিডিং',
              _current,
              key: const ValueKey('reading_current'),
              number: true,
              bold: true,
              hint: '০',
              onChanged: (_) => setState(() {}),
            ),
            if (units > 0)
              Fact(
                '${num1(units)} ${c.unit}',
                tk((units * c.rate).roundToDouble()),
                bold: true,
              ),
          ],
        ),
        FormError(_error),
        AppButton('রাখুন', key: const ValueKey('reading_save'), onTap: _save),
        if (_old != null) ...[
          const SizedBox(height: 8),
          AppButton('রিডিং মুছুন', kind: ButtonKind.danger, onTap: _delete),
        ],
      ],
    );
  }
}
