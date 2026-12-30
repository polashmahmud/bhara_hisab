import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';

Future<void> openPropertySheet(BuildContext context, {Property? edit}) =>
    showAppSheet<void>(context, (_) => _PropertyForm(edit));

class _PropertyForm extends StatefulWidget {
  final Property? edit;

  const _PropertyForm(this.edit);

  @override
  State<_PropertyForm> createState() => _PropertyFormState();
}

class _PropertyFormState extends State<_PropertyForm> {
  late final _store = context.read<Store>();
  late final Property? _old = widget.edit;
  late final _name = TextEditingController(text: _old?.name);
  late final _address = TextEditingController(text: _old?.address);
  late final List<String> _units = [...?_old?.units];
  final _unit = TextEditingController();
  final _from = TextEditingController(text: '1');
  final _floors = TextEditingController(text: '4');
  final _perFloor = TextEditingController(text: '2');
  bool _letters = true;
  late bool _making = _old == null;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _address, _unit, _from, _floors, _perFloor]) {
      c.dispose();
    }
    super.dispose();
  }

  void _add(Iterable<String> units) => setState(() {
    for (final u in units.map((u) => u.trim())) {
      if (u.isNotEmpty && !_units.any((x) => unitKey(x) == unitKey(u))) {
        _units.add(u);
      }
    }
  });

  void _make() {
    int n(TextEditingController c) => parseNum(c.text)?.toInt() ?? 0;
    final floors = n(_floors);
    final per = n(_perFloor);
    if (floors < 1 || floors > 50 || per < 1 || per > 20) {
      setState(
        () =>
            _error = 'তলা ১ থেকে ৫০, প্রতি তলায় ফ্ল্যাট ১ থেকে ২০টি হতে পারে',
      );
      return;
    }
    _error = null;
    _add(makeUnits(n(_from), floors, per, _letters).map(bn));
    setState(() => _making = false);
  }

  Future<void> _save() async {
    // A flat typed but not added yet counts too.
    _add([_unit.text]);
    final name = _name.text.trim();
    final error = name.isEmpty
        ? 'ভবনের নাম লিখুন'
        : _store.properties.any((p) => p.name == name && p.id != _old?.id)
        ? 'এই নামে একটি ভবন আছে'
        : null;
    setState(() => _error = error);
    if (error != null) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    await _store.saveProperty(
      Property(
        id: _old?.id ?? Store.newId(),
        name: name,
        address: _address.text,
        units: _units,
      ),
    );
    nav.pop();
    showToast(messenger, '$name রাখা হয়েছে');
  }

  Future<void> _delete() async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final ok = await confirm(
      context,
      title: '${_old!.name} মুছবেন?',
      detail: 'ভাড়াটিয়া আর তাঁদের হিসাব থেকে যাবে, শুধু ভবনের নাম থাকবে না।',
      action: 'মুছুন',
      danger: true,
    );
    if (!ok) return;
    final undo = await _store.delete('properties', _old.id);
    nav.pop();
    showToast(messenger, '${_old.name} মুছে ফেলা হয়েছে', undo: undo);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHead(
        _old == null ? 'নতুন ভবন' : 'ভবন এডিট',
        'ফ্ল্যাটের তালিকা দিলে কোনটা খালি আছে এক নজরে দেখা যাবে।',
      ),
      RowsCard(
        rows: [
          FieldRow(
            'নাম',
            _name,
            key: const ValueKey('p_name'),
            hint: 'যেমন: নিজ বাড়ি',
            bold: true,
          ),
          FieldRow('ঠিকানা', _address, hint: 'ঐচ্ছিক'),
        ],
      ),
      FieldTitle('ফ্ল্যাট', hint: '${bn(_units.length)}টি'),
      if (_making) ...[
        RowsCard(
          rows: [
            FieldRow(
              'কত তলা',
              _floors,
              key: const ValueKey('p_floors'),
              number: true,
            ),
            FieldRow('প্রতি তলায়', _perFloor, number: true, suffix: 'টি'),
            FieldRow('শুরু কোন তলা', _from, number: true),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppChip(
                    '১A, ১B, ২A',
                    on: _letters,
                    onTap: () => setState(() => _letters = true),
                  ),
                  AppChip(
                    '১০১, ১০২, ২০১',
                    on: !_letters,
                    onTap: () => setState(() => _letters = false),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        AppButton(
          'তালিকা বানান',
          key: const ValueKey('p_make'),
          kind: ButtonKind.outline,
          icon: LucideIcons.wandSparkles,
          onTap: _make,
        ),
        const SizedBox(height: 8),
      ] else
        Align(
          alignment: Alignment.centerLeft,
          child: LinkText(
            'তলা ধরে তালিকা বানান',
            onTap: () => setState(() => _making = true),
          ),
        ),
      if (_units.isNotEmpty) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final u in _units)
              AppChip('$u  ✕', onTap: () => setState(() => _units.remove(u))),
          ],
        ),
        const SizedBox(height: 8),
      ],
      AppCard(
        child: Row(
          children: [
            Expanded(
              child: FieldRow(
                'একটি যোগ',
                _unit,
                key: const ValueKey('p_unit'),
                hint: 'যেমন: ছাদ',
              ),
            ),
            IconTap(
              LucideIcons.plus,
              label: 'ফ্ল্যাট যোগ করুন',
              color: AppColors.green,
              onTap: () {
                _add([_unit.text]);
                _unit.clear();
              },
            ),
          ],
        ),
      ),
      FormError(_error),
      AppButton('রাখুন', key: const ValueKey('p_save'), onTap: _save),
      if (_old != null) ...[
        const SizedBox(height: 8),
        AppButton('ভবন মুছুন', kind: ButtonKind.danger, onTap: _delete),
      ],
    ],
  );
}
