import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../sheets/charge_sheet.dart';
import '../sheets/property_sheet.dart';
import '../platform.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../widgets/guide_parts.dart';
import '../widgets/hero_card.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';
import 'tenant_form.dart';

/// While a new sign-in's data is being fetched.
class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppMark(size: 60),
          SizedBox(height: 24),
          SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(height: 12),
          Txt('আপনার তথ্য আনা হচ্ছে…', color: AppColors.ink2),
        ],
      ),
    ),
  );
}

/// A new landlord's first pages, in place of the app: a building, its usual
/// charges, then the first tenant. One step at a time.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _keys = FocusNode();

  @override
  void dispose() {
    _keys.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final step = s.setupStep;
    final (icon, title, detail) = switch (step) {
      SetupStep.building => (
        LucideIcons.building2,
        'আপনার ভবন যোগ করুন',
        'যে বাড়ি ভাড়া দেন তার নাম আর কয় তলা বলুন। ফ্ল্যাটের তালিকা নিজে থেকে তৈরি হবে।',
      ),
      SetupStep.charges => (
        LucideIcons.receiptText,
        'ভাড়ার সাথে আর কী নেন?',
        'বিদ্যুৎ, পানি বা সার্ভিস চার্জ আলাদা নিলে এখানে একবার লিখে রাখুন।',
      ),
      SetupStep.tenant => (
        LucideIcons.userPlus,
        'প্রথম ভাড়াটিয়া যোগ করুন',
        'নাম, ফ্ল্যাট আর মাসিক ভাড়া দিলেই হবে। বাকি তথ্য পরে যেকোনো সময় দিতে পারবেন।',
      ),
      SetupStep.done => (
        LucideIcons.partyPopper,
        'সব তৈরি!',
        'এখন থেকে প্রতি মাসের ভাড়ার হিসাব নিজে থেকে তৈরি হবে।',
      ),
    };
    final side = isDesktop ? 0.0 : 20.0;
    return EnterScope(
      focusNode: _keys,
      child: Scaffold(
        bottomNavigationBar: _middle(
          Padding(
            padding: EdgeInsets.only(bottom: isDesktop ? 12 : 0),
            child: FootBar(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _actions(context, s, step),
              ),
            ),
          ),
        ),
        body: SafeArea(
          child: _middle(
            Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    side,
                    isDesktop ? 40 : 20,
                    side,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      StepBar(step.index, 3),
                      if (step != SetupStep.done) ...[
                        const SizedBox(height: 10),
                        Txt.sub(
                          'ধাপ ${bn(step.index + 1)} / ${bn(3)}',
                          size: AppText.label,
                        ),
                      ],
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    key: ValueKey(step),
                    padding: EdgeInsets.fromLTRB(side, 28, side, 24),
                    children: [
                      if (step == SetupStep.building)
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: HouseDrawing(),
                        )
                      else
                        Align(
                          alignment: Alignment.centerLeft,
                          child: IconTile(icon, size: 64, fg: AppColors.green),
                        ),
                      const SizedBox(height: 24),
                      Txt.b(title, size: AppText.pageTitle, height: 1.25),
                      const SizedBox(height: 8),
                      Txt(
                        detail,
                        size: AppText.bodyLg,
                        color: AppColors.ink2,
                        height: 1.45,
                      ),
                      const SizedBox(height: 24),
                      ...switch (step) {
                        SetupStep.charges => [
                          const TemplateSteps(),
                          if (s.templates.isNotEmpty) ...[
                            const SectionTitle('যা যোগ করেছেন'),
                            for (final t in s.templates)
                              LedgerRow(
                                leading: IconTile(chargeIcon(t.info)),
                                title: t.info.name,
                                detail: chargePrice(t.info),
                                trailing: const Icon(
                                  LucideIcons.check,
                                  size: AppIcon.s18,
                                  color: AppColors.green,
                                ),
                                onTap: () =>
                                    openTemplateSheet(context, edit: t),
                              ),
                          ],
                        ],
                        SetupStep.done => const [
                          Txt.b('এরপর যা করবেন', size: AppText.section),
                          SizedBox(height: 14),
                          NumberedSteps([
                            'ভাড়া পেলে ভাড়াটিয়ার নামে চাপ দিয়ে “ভাড়া আদায়” চাপুন।',
                            'মিটারের চার্জ থাকলে প্রতি মাসে ভাড়াটিয়ার পাতায় রিডিং লিখুন।',
                            'বাকি ভাড়াটিয়াদের “ভবন” পাতার খালি ফ্ল্যাটে চাপ দিয়ে যোগ করুন।',
                          ]),
                        ],
                        _ => const [],
                      },
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// A phone's pages fill it; a window's stay narrow enough to read.
  Widget _middle(Widget child) => isDesktop
      ? Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: SizedBox(width: 520, child: child),
        )
      : child;

  List<Widget> _actions(BuildContext context, Store s, SetupStep step) {
    final later = Center(
      child: LinkText(
        'এখন না, পরে করব',
        key: const ValueKey('setup_skip'),
        onTap: () => s.setSetup(SetupMark.done),
      ),
    );
    return switch (step) {
      SetupStep.building => [
        AppButton(
          'ভবন যোগ করুন',
          key: const ValueKey('setup_building'),
          onTap: () {
            s.setSetup(SetupMark.started);
            openPropertySheet(context);
          },
        ),
        later,
      ],
      SetupStep.charges => [
        if (s.templates.isNotEmpty) ...[
          AppButton(
            'পরের ধাপ',
            key: const ValueKey('setup_charges_done'),
            onTap: () => s.setSetup(SetupMark.charged),
          ),
          const SizedBox(height: 8),
        ],
        AppButton(
          s.templates.isEmpty ? 'চার্জ যোগ করুন' : 'আরেকটি চার্জ',
          key: const ValueKey('setup_charge'),
          kind: s.templates.isEmpty ? ButtonKind.primary : ButtonKind.soft,
          onTap: () => openTemplateSheet(context),
        ),
        if (s.templates.isEmpty) ...[
          const SizedBox(height: 8),
          AppButton(
            'আলাদা চার্জ নেই',
            key: const ValueKey('setup_charges_done'),
            kind: ButtonKind.soft,
            onTap: () => s.setSetup(SetupMark.charged),
          ),
        ],
      ],
      SetupStep.tenant => [
        AppButton(
          'ভাড়াটিয়া যোগ করুন',
          key: const ValueKey('setup_tenant'),
          onTap: () => openPage(context, const TenantForm()),
        ),
        later,
      ],
      SetupStep.done => [
        AppButton(
          'অ্যাপে ঢুকুন',
          key: const ValueKey('setup_finish'),
          onTap: () => s.setSetup(SetupMark.done),
        ),
      ],
    };
  }
}
