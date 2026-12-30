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
  int _from = 1;
  int _floors = 4;
  int _perFloor = 2;

  /// The flats that came from the floors above, not typed one by one.
  List<String> _made = [];
  bool _letters = true;
  late bool _making = _old == null;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_old == null) _remake();
  }

  @override
  void dispose() {
    for (final c in [_name, _address, _unit]) {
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

  List<String> _fromFloors() =>
      makeUnits(_from, _floors, _perFloor, _letters).map(bn).toList();

  /// Applies a change to the floors. A new building's list follows at once;
  /// an old one's only grows, when asked.
  void _count(VoidCallback change) => setState(() {
    change();
    if (_old == null) _remake();
  });

  void _remake() {
    _units.removeWhere(_made.contains);
    final kept = _units.map(unitKey).toSet();
    _made = [
      for (final u in _fromFloors())
        if (!kept.contains(unitKey(u))) u,
    ];
    _units.insertAll(0, _made);
  }

  void _make() {
    _add(_fromFloors());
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
        _old == null
            ? 'কয় তলা বললেই ফ্ল্যাটের তালিকা তৈরি হবে।'
            : 'ফ্ল্যাটের তালিকা থেকে কোনটা খালি এক নজরে দেখা যায়।',
      ),
      RowList(
        rows: [
          FieldRow(
            'নাম',
            _name,
            key: const ValueKey('p_name'),
            hint: 'যেমন: নিজ বাড়ি',
          ),
          FieldRow('ঠিকানা', _address, hint: 'ঐচ্ছিক'),
        ],
      ),
      FieldTitle('ফ্ল্যাট', hint: '${bn(_units.length)}টি'),
      if (_making) ...[
        RowList(
          rows: [
            CountRow(
              'কয় তলায় ফ্ল্যাট আছে',
              _floors,
              max: 50,
              onChanged: (v) => _count(() => _floors = v),
            ),
            CountRow(
              'প্রতি তলায় কয়টি',
              _perFloor,
              max: 20,
              onChanged: (v) => _count(() => _perFloor = v),
            ),
            CountRow(
              'কোন তলা থেকে শুরু',
              _from,
              min: 0,
              max: 50,
              onChanged: (v) => _count(() => _from = v),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppChip(
                    '১A, ১B, ২A',
                    on: _letters,
                    onTap: () => _count(() => _letters = true),
                  ),
                  AppChip(
                    '১০১, ১০২, ২০১',
                    on: !_letters,
                    onTap: () => _count(() => _letters = false),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (_old != null) ...[
          const SizedBox(height: 8),
          AppButton(
            'তালিকায় যোগ করুন',
            key: const ValueKey('p_make'),
            kind: ButtonKind.soft,
            icon: LucideIcons.wandSparkles,
            onTap: _make,
          ),
        ],
        const SizedBox(height: 12),
      ] else
        Align(
          alignment: Alignment.centerLeft,
          child: LinkText(
            'তলা ধরে তালিকা বানান',
            onTap: () => setState(() => _making = true),
          ),
        ),
      if (_units.isNotEmpty) ...[
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Txt.sub('কোনোটি না থাকলে চাপ দিয়ে বাদ দিন।'),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final u in _units)
              AppChip(
                u,
                after: LucideIcons.x,
                onTap: () => setState(() => _units.remove(u)),
              ),
          ],
        ),
        const SizedBox(height: 8),
      ],
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: FieldRow(
              'আরও একটি',
              _unit,
              key: const ValueKey('p_unit'),
              hint: 'যেমন: ছাদ',
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: IconTap(
              LucideIcons.plus,
              label: 'ফ্ল্যাট যোগ করুন',
              color: AppColors.green,
              onTap: () {
                _add([_unit.text]);
                _unit.clear();
              },
            ),
          ),
        ],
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
