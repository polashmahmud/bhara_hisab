import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../theme.dart';
import '../widgets/parts.dart';
import 'buildings_screen.dart';
import 'report_screen.dart';
import 'settings_screen.dart';
import 'tenants_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  late final AppLifecycleListener _life;

  static const _tabs = [
    (LucideIcons.users, 'ভাড়াটিয়া', TenantsScreen()),
    (LucideIcons.building2, 'ভবন', BuildingsScreen()),
    (LucideIcons.chartColumn, 'রিপোর্ট', ReportScreen()),
    (LucideIcons.settings2, 'সেটিং', SettingsScreen()),
  ];

  @override
  void initState() {
    super.initState();
    // Coming back to the app: fetch what other phones added, and turn the
    // day over if it changed.
    _life = AppLifecycleListener(
      onResume: () {
        setState(() {});
        context.read<Store>().sync();
      },
    );
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _tab == 0,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) setState(() => _tab = 0);
    },
    child: Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _tab,
          children: [for (final t in _tabs) t.$3],
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              for (final (i, t) in _tabs.indexed)
                Expanded(
                  child: Semantics(
                    selected: i == _tab,
                    child: Tap(
                      key: ValueKey('tab_$i'),
                      onTap: () => setState(() => _tab = i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              t.$1,
                              size: AppIcon.s20,
                              color: i == _tab
                                  ? AppColors.green
                                  : AppColors.ink3,
                            ),
                            const SizedBox(height: 3),
                            Txt(
                              t.$2,
                              size: AppText.tiny2,
                              weight: i == _tab
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: i == _tab
                                  ? AppColors.green
                                  : AppColors.ink3,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A tab's own heading.
class TabTitle extends StatelessWidget {
  final String title;
  final String detail;

  const TabTitle(this.title, this.detail, {super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Txt.b(title, size: AppText.pageTitle, height: 1.25),
      const SizedBox(height: 4),
      Txt(detail, size: AppText.body2, color: AppColors.ink2, height: 1.4),
    ],
  );
}
