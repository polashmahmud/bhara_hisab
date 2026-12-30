import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme.dart';

enum Tone { ok, warn, bad }

/// Text with its style inline; the app's one way to write a line.
class Txt extends StatelessWidget {
  final String text;
  final double size;
  final FontWeight weight;
  final Color color;
  final TextAlign? align;
  final int? maxLines;
  final double? height;

  const Txt(
    this.text, {
    super.key,
    this.size = AppText.body,
    this.weight = FontWeight.w400,
    this.color = AppColors.ink,
    this.align,
    this.maxLines,
    this.height,
  });

  /// Bold.
  const Txt.b(
    this.text, {
    super.key,
    this.size = AppText.body,
    this.color = AppColors.ink,
    this.align,
    this.maxLines,
    this.height,
  }) : weight = FontWeight.w700;

  /// Small and quiet, for the line under a figure.
  const Txt.sub(
    this.text, {
    super.key,
    this.size = AppText.meta,
    this.color = AppColors.ink3,
    this.align,
    this.maxLines,
    this.height,
  }) : weight = FontWeight.w400;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: align,
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    ),
  );
}

/// Anything tappable: shrinks a little under the finger and buzzes.
class Tap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final String? label;

  const Tap({super.key, required this.child, this.onTap, this.label});

  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap != null) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: widget.onTap != null,
    enabled: widget.onTap != null,
    label: widget.label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: motion(context, tapDuration),
        child: widget.child,
      ),
    ),
  );
}

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  const AppCard({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.margin = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) => Container(
    margin: margin,
    padding: padding,
    decoration: AppColors.card(),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

/// Rows in a card with a hairline between them.
class RowsCard extends StatelessWidget {
  final List<Widget> rows;

  const RowsCard({super.key, required this.rows});

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) const Divider(height: 1),
          r,
        ],
      ],
    ),
  );
}

enum ButtonKind { primary, outline, danger }

class AppButton extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final IconData? icon;
  final ButtonKind kind;
  final bool busy;

  const AppButton(
    this.text, {
    super.key,
    this.onTap,
    this.icon,
    this.kind = ButtonKind.primary,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (kind) {
      ButtonKind.primary => (AppColors.green, Colors.white),
      ButtonKind.outline => (AppColors.surface, AppColors.ink2),
      ButtonKind.danger => (AppColors.redSoft, AppColors.red),
    };
    final live = onTap != null && !busy;
    return Tap(
      onTap: live ? onTap : null,
      child: Opacity(
        opacity: live || busy ? 1 : 0.45,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: kind == ButtonKind.outline
                ? Border.all(color: AppColors.line)
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy)
                SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                )
              else if (icon != null)
                Icon(
                  icon,
                  size: AppIcon.s18,
                  color: kind == ButtonKind.outline ? AppColors.green : fg,
                ),
              if (busy || icon != null) const SizedBox(width: 8),
              Flexible(
                child: Txt(
                  text,
                  size: AppText.bodyLg,
                  weight: kind == ButtonKind.outline
                      ? FontWeight.w500
                      : FontWeight.w700,
                  color: fg,
                  maxLines: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppChip extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback? onTap;
  final Widget? leading;

  const AppChip(
    this.label, {
    super.key,
    this.on = false,
    this.onTap,
    this.leading,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    selected: on,
    child: Tap(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: on ? AppColors.green : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: on ? AppColors.green : AppColors.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 6)],
            Txt(
              label,
              size: AppText.label,
              weight: FontWeight.w500,
              color: on ? Colors.white : AppColors.ink2,
            ),
          ],
        ),
      ),
    ),
  );
}

/// Chips in one sideways-scrolling line.
class ChipLine extends StatelessWidget {
  final List<Widget> children;

  const ChipLine({super.key, required this.children});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    child: Row(
      children: [
        for (final (i, c) in children.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          c,
        ],
      ],
    ),
  );
}

(Color bg, Color fg) toneColors(Tone t) => switch (t) {
  Tone.ok => (AppColors.sage, AppColors.green),
  Tone.warn => (AppColors.amberSoft, AppColors.amberInk),
  Tone.bad => (AppColors.redSoft, AppColors.red),
};

class Pill extends StatelessWidget {
  final String text;
  final IconData? icon;
  final Color bg;
  final Color fg;

  const Pill(
    this.text, {
    super.key,
    this.icon,
    this.bg = AppColors.cream,
    this.fg = AppColors.ink2,
  });

  Pill.tone(this.text, Tone tone, {super.key, this.icon})
    : bg = toneColors(tone).$1,
      fg = toneColors(tone).$2;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: AppIcon.s12, color: fg),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Txt(text, size: AppText.tiny2, color: fg),
        ),
      ],
    ),
  );
}

/// A tinted box that says how things stand, first line in bold.
class NoteBox extends StatelessWidget {
  final Tone tone;
  final IconData icon;
  final String title;
  final String? detail;

  const NoteBox({
    super.key,
    required this.tone,
    required this.icon,
    required this.title,
    this.detail,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = toneColors(tone);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.tile),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: AppIcon.s16, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt.b(title, size: AppText.label, color: fg),
                if (detail != null) ...[
                  const SizedBox(height: 2),
                  Txt(detail!, size: AppText.meta2, color: AppColors.ink2),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A 7px bar, with an optional tick showing where the month will end.
class ProgressBar extends StatelessWidget {
  final double percent;
  final double? tick;
  final Color color;

  const ProgressBar({
    super.key,
    required this.percent,
    this.tick,
    this.color = AppColors.green2,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth;
      return SizedBox(
        height: 13,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            for (final (c, p) in [(AppColors.track, 100.0), (color, percent)])
              Container(
                width: w * p.clamp(2, 100) / 100,
                height: 7,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            if (tick != null)
              Positioned(
                left: (w * tick!.clamp(0, 100) / 100 - 1).clamp(0, w - 2),
                child: Container(
                  width: 2,
                  height: 13,
                  decoration: BoxDecoration(
                    color: AppColors.ink.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(AppRadius.tick),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class SectionTitle extends StatelessWidget {
  final String title;
  final String? count;
  final Widget? trailing;

  const SectionTitle(this.title, {super.key, this.count, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
    child: Row(
      children: [
        Txt.b(title, size: AppText.numeral),
        const SizedBox(width: 6),
        Expanded(child: Txt.sub(count ?? '', maxLines: 1)),
        ?trailing,
      ],
    ),
  );
}

/// The small heading over a group of fields in a form.
class FieldTitle extends StatelessWidget {
  final String text;
  final String? hint;

  const FieldTitle(this.text, {super.key, this.hint});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Row(
      children: [
        Expanded(
          child: Txt.b(text, size: AppText.label, color: AppColors.ink2),
        ),
        if (hint != null) Txt.sub(hint!),
      ],
    ),
  );
}

class LinkText extends StatelessWidget {
  final String text;
  final VoidCallback onTap;

  const LinkText(this.text, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Txt.b(text, size: AppText.label, color: AppColors.green),
    ),
  );
}

class RoundIcon extends StatelessWidget {
  final IconData icon;
  final double size;
  final Color bg;
  final Color fg;

  const RoundIcon(
    this.icon, {
    super.key,
    this.size = 40,
    this.bg = AppColors.sage,
    this.fg = AppColors.green,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
    child: Icon(icon, size: size / 2, color: fg),
  );
}

/// The app's own mark.
class AppMark extends StatelessWidget {
  final double size;

  const AppMark({super.key, this.size = 44});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: AppColors.green,
      borderRadius: BorderRadius.circular(size * 0.36),
    ),
    child: Icon(LucideIcons.keyRound, size: size * 0.46, color: Colors.white),
  );
}

class IconTap extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;

  const IconTap(
    this.icon, {
    super.key,
    required this.label,
    this.onTap,
    this.color = AppColors.ink,
  });

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    label: label,
    child: Opacity(
      opacity: onTap == null ? 0.3 : 1,
      child: SizedBox.square(
        dimension: 44,
        child: Icon(icon, size: AppIcon.s20, color: color),
      ),
    ),
  );
}

/// A page opened over the tabs: back, a centred title, one tool.
class SubPage extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? action;
  final List<Widget> children;
  final ScrollController? controller;

  const SubPage({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
    required this.children,
    this.controller,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                IconTap(
                  LucideIcons.arrowLeft,
                  label: 'ফিরুন',
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Txt.b(title, size: AppText.bodyLg, maxLines: 1),
                      if (subtitle != null)
                        Txt.sub(
                          subtitle!,
                          maxLines: 1,
                          align: TextAlign.center,
                        ),
                    ],
                  ),
                ),
                action ?? const SizedBox(width: 44),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: controller,
              padding: EdgeInsets.fromLTRB(
                16,
                8,
                16,
                40 + MediaQuery.paddingOf(context).bottom,
              ),
              children: children,
            ),
          ),
        ],
      ),
    ),
  );
}

/// One labelled input inside a card.
class FieldRow extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? suffix;
  final bool number;
  final bool phone;
  final bool enabled;
  final bool bold;
  final ValueChanged<String>? onChanged;

  const FieldRow(
    this.label,
    this.controller, {
    super.key,
    this.hint,
    this.suffix,
    this.number = false,
    this.phone = false,
    this.enabled = true,
    this.bold = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 54),
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        SizedBox(width: 112, child: Txt.sub(label, size: AppText.label)),
        Expanded(
          child: TextField(
            controller: controller,
            enabled: enabled,
            onChanged: onChanged,
            keyboardType: number
                ? const TextInputType.numberWithOptions(decimal: true)
                : phone
                ? TextInputType.phone
                : null,
            inputFormatters: number ? [numberInput] : null,
            style: TextStyle(
              fontSize: AppText.bodyLg,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              color: enabled ? AppColors.ink : AppColors.ink3,
            ),
            decoration: bareInput(hint),
          ),
        ),
        if (suffix != null) Txt.sub(suffix!, size: AppText.label),
      ],
    ),
  );
}

/// Digits in either script and one point.
final numberInput = FilteringTextInputFormatter.allow(RegExp('[0-9০-৯.]'));

InputDecoration bareInput(String? hint) => InputDecoration(
  border: InputBorder.none,
  isDense: true,
  hintText: hint,
  hintStyle: const TextStyle(
    color: AppColors.ink4,
    fontWeight: FontWeight.w400,
  ),
);

/// A row that opens a date picker.
class DateRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const DateRow(
    this.label,
    this.value, {
    super.key,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 54),
      padding: const EdgeInsets.only(left: 16, right: 6),
      child: Row(
        children: [
          SizedBox(width: 112, child: Txt.sub(label, size: AppText.label)),
          Expanded(child: Txt(value, size: AppText.bodyLg)),
          if (onClear != null)
            IconTap(
              LucideIcons.x,
              label: 'মুছুন',
              onTap: onClear,
              color: AppColors.ink3,
            )
          else
            const Padding(
              padding: EdgeInsets.only(right: 10),
              child: Icon(
                LucideIcons.calendar,
                size: AppIcon.s16,
                color: AppColors.ink3,
              ),
            ),
        ],
      ),
    ),
  );
}

/// A bottom sheet on cream paper that scrolls and rises with the keyboard.
Future<T?> showAppSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.page,
      barrierColor: const Color(0x5917251D),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            24 + MediaQuery.paddingOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.track,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              builder(ctx),
            ],
          ),
        ),
      ),
    );

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String detail,
  required String action,
  bool danger = false,
}) async =>
    await showAppSheet<bool>(
      context,
      (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Txt.b(title, size: AppText.head2),
          const SizedBox(height: 6),
          Txt(detail, color: AppColors.ink2, height: 1.45),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  'বাতিল',
                  kind: ButtonKind.outline,
                  onTap: () => Navigator.pop(ctx, false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  action,
                  kind: danger ? ButtonKind.danger : ButtonKind.primary,
                  onTap: () => Navigator.pop(ctx, true),
                ),
              ),
            ],
          ),
        ],
      ),
    ) ??
    false;

void showToast(
  ScaffoldMessengerState messenger,
  String text, {
  VoidCallback? undo,
  (String, VoidCallback)? action,
}) {
  final (label, onPressed) = action ?? ('ফিরিয়ে আনুন', undo);
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(text, style: const TextStyle(fontFamily: appFont)),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        duration: Duration(seconds: onPressed == null ? 3 : 6),
        persist: false,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.tile),
        ),
        action: onPressed == null
            ? null
            : SnackBarAction(
                label: label,
                textColor: AppColors.sage2,
                onPressed: onPressed,
              ),
      ),
    );
}

Future<void> copyText(BuildContext context, String text, String done) async {
  final messenger = ScaffoldMessenger.of(context);
  await Clipboard.setData(ClipboardData(text: text));
  showToast(messenger, done);
}

Future<void> openPage(BuildContext context, Widget page) =>
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
