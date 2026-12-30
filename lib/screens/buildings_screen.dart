import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../sheets/property_sheet.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/parts.dart';
import 'home_shell.dart';
import 'tenant_form.dart';
import 'tenant_screen.dart';

/// Buildings with every flat: who is in it, or that it stands empty.
class BuildingsScreen extends StatelessWidget {
  const BuildingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        const TabTitle('ভবন', 'কোন ফ্ল্যাটে কে আছেন, কোনটি খালি।'),
        const SizedBox(height: 16),
        for (final p in s.properties) ...[
          _Building(p),
          const SizedBox(height: 12),
        ],
        if (s.properties.isEmpty) ...[
          const AppCard(
            padding: EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RoundIcon(LucideIcons.building2, size: 52),
                SizedBox(height: 14),
                Txt.b('ভবন আর ফ্ল্যাটের তালিকা দিন', size: AppText.title),
                SizedBox(height: 4),
                Txt(
                  'কয় তলা আর প্রতি তলায় কয়টি ফ্ল্যাট বললেই তালিকা তৈরি হবে। '
                  'তারপর খালি ফ্ল্যাটে চাপ দিয়ে ভাড়াটিয়া যোগ করুন।',
                  color: AppColors.ink2,
                  height: 1.45,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        AppButton(
          'ভবন যোগ করুন',
          key: const ValueKey('add_property'),
          icon: LucideIcons.plus,
          kind: s.properties.isEmpty ? ButtonKind.primary : ButtonKind.outline,
          onTap: () => openPropertySheet(context),
        ),
      ],
    );
  }
}

class _Building extends StatelessWidget {
  final Property property;

  const _Building(this.property);

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final here = s.active
        .where((b) => b.tenant.propertyId == property.id)
        .toList();
    final vacant = vacantUnits(property, here).toSet();
    // Tenants in a flat that is not on the list are shown after it.
    final extra = [
      for (final b in here)
        if (!property.units.any((u) => unitKey(u) == unitKey(b.tenant.unit)))
          b.tenant.unit,
    ];
    final cur = monthOf(s.today);
    final rent = here.fold<double>(0, (a, b) => a + b.rentFor(cur));
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt.b(property.name, size: AppText.section, maxLines: 1),
                    Txt.sub(
                      [
                        if (property.address.isNotEmpty) property.address,
                        'ভাড়া ${bn(here.length)}টি',
                        if (property.units.isNotEmpty)
                          'খালি ${bn(vacant.length)}টি',
                        if (rent > 0) 'মাসে ${tk(rent)}',
                      ].join(' · '),
                    ),
                  ],
                ),
              ),
              IconTap(
                LucideIcons.pencil,
                label: 'ভবন এডিট করুন',
                color: AppColors.ink3,
                onTap: () => openPropertySheet(context, edit: property),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final u in [...property.units, ...extra])
                if (vacant.contains(u))
                  AppChip(
                    '$u · খালি',
                    key: ValueKey('vacant_$u'),
                    leading: const Icon(
                      LucideIcons.plus,
                      size: AppIcon.s14,
                      color: AppColors.green,
                    ),
                    onTap: () => openPage(
                      context,
                      TenantForm(propertyId: property.id, unit: u),
                    ),
                  )
                else
                  for (final b in here.where(
                    (b) => unitKey(b.tenant.unit) == unitKey(u),
                  ))
                    AppChip(
                      '$u · ${b.tenant.name}',
                      on: true,
                      onTap: () =>
                          openPage(context, TenantScreen(tenantId: b.id)),
                    ),
            ],
          ),
        ],
      ),
    );
  }
}
