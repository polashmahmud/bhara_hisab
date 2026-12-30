import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import 'parts.dart';

/// How money was handed over.
const payVias = ['ক্যাশ', 'বিকাশ', 'নগদ', 'রকেট', 'ব্যাংক'];
const viaAdvance = 'অগ্রিম থেকে';

(String, IconData, Color bg, Color fg) statusLook(RowStatus s) => switch (s) {
  RowStatus.paid => ('শোধ', LucideIcons.check, AppColors.sage, AppColors.green),
  RowStatus.part => (
    'আংশিক',
    LucideIcons.circleDot,
    AppColors.amberSoft,
    AppColors.amberInk,
  ),
  RowStatus.unpaid => (
    'বাকি',
    LucideIcons.circleAlert,
    AppColors.redSoft,
    AppColors.red,
  ),
  RowStatus.advance => (
    'অগ্রিম',
    LucideIcons.arrowUpRight,
    AppColors.tealSoft,
    AppColors.teal,
  ),
  RowStatus.none => ('নেই', LucideIcons.minus, AppColors.cream, AppColors.ink2),
};

class StatusPill extends StatelessWidget {
  final RowStatus status;

  const StatusPill(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final (text, icon, bg, fg) = statusLook(status);
    return Pill(text, icon: icon, bg: bg, fg: fg);
  }
}

IconData chargeIcon(ChargeInfo c) => switch (c.name) {
  final n when n.contains('বিদ্যুৎ') => LucideIcons.zap,
  final n when n.contains('পানি') => LucideIcons.droplet,
  final n when n.contains('গ্যাস') => LucideIcons.flame,
  final n when n.contains('পার্কিং') => LucideIcons.car,
  final n when n.contains('লিফট') => LucideIcons.arrowUpDown,
  final n when n.contains('সার্ভিস') => LucideIcons.sparkles,
  _ => LucideIcons.receipt,
};

String chargePrice(ChargeInfo c) =>
    c.metered ? '${tk(c.rate)} / ${c.unit}' : '${tk(c.amount)} প্রতি মাস';

String flatOf(Store s, Tenant t) {
  final p = s.property(t.propertyId);
  return p == null ? t.unit : '${p.name} · ${t.unit}';
}

/// The tenant's photo, or the first letter of their name until there is one.
class TenantAvatar extends StatefulWidget {
  final Tenant tenant;
  final double size;

  const TenantAvatar(this.tenant, {super.key, this.size = 40});

  @override
  State<TenantAvatar> createState() => _TenantAvatarState();
}

class _TenantAvatarState extends State<TenantAvatar> {
  Future<File>? _photo;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TenantAvatar old) {
    super.didUpdateWidget(old);
    if (old.tenant.photoId != widget.tenant.photoId) _load();
  }

  void _load() {
    final id = widget.tenant.photoId;
    _photo = id == null
        ? null
        : (context.read<Store>().files.get(id)..ignore());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<File>(
    future: _photo,
    builder: (context, snap) => ClipRRect(
      borderRadius: BorderRadius.circular(widget.size * 0.36),
      child: snap.data != null && _photo != null
          ? Image.file(
              snap.data!,
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              cacheWidth: (widget.size * MediaQuery.devicePixelRatioOf(context))
                  .round(),
              errorBuilder: (_, _, _) => _letter(),
            )
          : _letter(),
    ),
  );

  Widget _letter() => SizedBox.square(
    dimension: widget.size,
    child: ColoredBox(
      color: AppColors.sage,
      child: Center(
        child: MediaQuery.withNoTextScaling(
          child: Txt.b(
            widget.tenant.name.trim().characters.take(1).string,
            size: widget.size * 0.45,
            color: AppColors.green,
          ),
        ),
      ),
    ),
  );
}

/// A small label with a figure under it.
class Figure extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final double size;

  const Figure(
    this.label,
    this.value, {
    super.key,
    this.color = AppColors.ink,
    this.size = AppText.numeral,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Txt.sub(label, maxLines: 1),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Txt.b(value, size: size, color: color, height: 1.35),
      ),
    ],
  );
}

/// Label on the left, value on the right.
class Fact extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool bold;

  const Fact(
    this.label,
    this.value, {
    super.key,
    this.color = AppColors.ink,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 2, child: Txt.sub(label, size: AppText.label)),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Txt(
            value,
            align: TextAlign.right,
            color: color,
            weight: bold ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ],
    ),
  );
}

/// ‹ month › in a row, either side dead at its end.
class MonthRow extends StatelessWidget {
  final String text;
  final VoidCallback? onBack;
  final VoidCallback? onNext;

  const MonthRow(this.text, {super.key, this.onBack, this.onNext});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconTap(LucideIcons.chevronLeft, label: 'আগেরটি', onTap: onBack),
      Expanded(
        child: Txt.b(text, size: AppText.bodyLg, align: TextAlign.center),
      ),
      IconTap(LucideIcons.chevronRight, label: 'পরেরটি', onTap: onNext),
    ],
  );
}

class SheetHead extends StatelessWidget {
  final String title;
  final String detail;

  const SheetHead(this.title, this.detail, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Txt.b(title, size: AppText.display),
        const SizedBox(height: 4),
        Txt.sub(detail, size: AppText.label, height: 1.4),
      ],
    ),
  );
}

/// The line over a form's button that says what is wrong.
class FormError extends StatelessWidget {
  final String? text;

  const FormError(this.text, {super.key});

  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox(height: 20)
      : Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 12),
          child: Semantics(
            liveRegion: true,
            child: Txt(text!, color: AppColors.red),
          ),
        );
}

/// A row with a switch.
class SwitchRow extends StatelessWidget {
  final String title;
  final String? detail;
  final bool on;
  final ValueChanged<bool> onChanged;

  const SwitchRow(
    this.title, {
    super.key,
    this.detail,
    required this.on,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(title),
              if (detail != null) Txt.sub(detail!, height: 1.35),
            ],
          ),
        ),
        Semantics(
          label: title,
          child: Switch(
            value: on,
            activeTrackColor: AppColors.green,
            onChanged: onChanged,
          ),
        ),
      ],
    ),
  );
}

class EmptyCard extends StatelessWidget {
  final String text;

  const EmptyCard(this.text, {super.key});

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(20),
    child: Txt.sub(
      text,
      size: AppText.label,
      align: TextAlign.center,
      height: 1.45,
    ),
  );
}

Future<String?> pickDate(
  BuildContext context,
  String current, {
  bool future = false,
}) async {
  final now = DateTime.parse(todayStr());
  final last = future ? DateTime(now.year + 15) : now;
  var start = DateTime.parse(current);
  if (start.isAfter(last)) start = last;
  final d = await showDatePicker(
    context: context,
    initialDate: start,
    firstDate: DateTime(1990),
    lastDate: last,
  );
  return d == null ? null : ymd(d);
}
