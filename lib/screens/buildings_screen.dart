import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../sheets/property_sheet.dart';
import '../platform.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/hero_card.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';
import 'desktop_shell.dart';
import 'home_shell.dart';
import 'tenant_form.dart';
import 'tenant_screen.dart';

/// Buildings with every flat: who is in it, or that it stands empty.
class BuildingsScreen extends StatelessWidget {
  const BuildingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final add = AppButton(
      'ভবন যোগ করুন',
      key: const ValueKey('add_property'),
      icon: LucideIcons.plus,
      small: isDesktop,
      kind: isDesktop ? ButtonKind.primary : ButtonKind.soft,
      onTap: () => openPropertySheet(context),
    );
    return PageList(
      width: 1080,
      children: [
        TabTitle(
          'ভবন',
          'কোন ফ্ল্যাটে কে আছেন, কোনটি খালি।',
          action: isDesktop && s.properties.isNotEmpty ? add : null,
        ),
        if (s.properties.isEmpty)
          Empty(
            title: 'এখনো কোনো ভবন নেই',
            detail:
                'কয় তলা আর প্রতি তলায় কয়টি ফ্ল্যাট বললেই তালিকা তৈরি হবে।',
            actions: [
              AppButton(
                'ভবন যোগ করুন',
                key: const ValueKey('add_property'),
                small: true,
                onTap: () => openPropertySheet(context),
              ),
            ],
          )
        else ...[
          for (final p in s.properties) ...[
            _Building(p),
            const SizedBox(height: 32),
          ],
          if (!isDesktop) add,
        ],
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
    final units = [...property.units, ...extra];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Tap(
          wash: true,
          key: ValueKey('building_${property.id}'),
          label: '${property.name} এডিট করুন',
          onTap: () => openPropertySheet(context, edit: property),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt.b(property.name, size: AppText.section, maxLines: 1),
                    Txt.sub(
                      [
                        if (property.address.isNotEmpty) property.address,
                        if (rent > 0) 'মাসে ${tk(rent)}',
                        if (property.units.isNotEmpty)
                          vacant.isEmpty
                              ? 'সব ভাড়া দেওয়া'
                              : '${bn(vacant.length)}টি খালি',
                      ].join(' · '),
                      size: AppText.label,
                    ),
                  ],
                ),
              ),
              rowArrow,
            ],
          ),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, box) {
            const gap = 8.0;
            final across = isDesktop
                ? (box.maxWidth / 160).floor()
                : box.maxWidth >= 560
                ? 5
                : 3;
            final width = (box.maxWidth - gap * (across - 1)) / across;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final u in units)
                  if (vacant.contains(u))
                    _Flat(
                      key: ValueKey('vacant_$u'),
                      width: width,
                      unit: u,
                      onTap: () => openPage(
                        context,
                        TenantForm(propertyId: property.id, unit: u),
                      ),
                    )
                  else
                    for (final b in here.where(
                      (b) => unitKey(b.tenant.unit) == unitKey(u),
                    ))
                      _Flat(
                        width: width,
                        unit: u,
                        tenant: b.tenant.name,
                        owes: b.due(cur) > 0,
                        onTap: () => isDesktop
                            ? context.read<HomeNav>().openTenant(b.id)
                            : openPage(context, TenantScreen(tenantId: b.id)),
                      ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// One flat: filled when let, an outline to fill when empty.
class _Flat extends StatelessWidget {
  final double width;
  final String unit;

  /// Null when it stands empty.
  final String? tenant;
  final bool owes;
  final VoidCallback onTap;

  const _Flat({
    super.key,
    required this.width,
    required this.unit,
    this.tenant,
    this.owes = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: tenant == null ? null : AppColors.soft,
        borderRadius: BorderRadius.circular(AppRadius.tile),
        border: Border.all(
          color: tenant == null ? AppColors.line : AppColors.soft,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Txt(unit, size: AppText.section, maxLines: 1)),
              if (tenant == null)
                const Icon(
                  LucideIcons.plus,
                  size: AppIcon.s16,
                  color: AppColors.green,
                ),
            ],
          ),
          const SizedBox(height: 2),
          Txt.sub(tenant ?? 'খালি', size: AppText.label, maxLines: 1),
          Txt.sub(
            tenant == null
                ? ''
                : owes
                ? 'বাকি আছে'
                : 'শোধ',
            color: owes ? AppColors.red : AppColors.ink3,
            maxLines: 1,
          ),
        ],
      ),
    ),
  );
}
