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

/// The app on a phone: the tabs along the bottom. In a window it is
/// `DesktopShell`.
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
    // Coming back to the app: fetch what other devices added, and turn the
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
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: AppColors.raised,
            borderRadius: BorderRadius.circular(AppRadius.card),
            boxShadow: AppColors.shadow,
          ),
          child: Row(
            children: [
              for (final (i, t) in _tabs.indexed)
                Expanded(
                  child: Semantics(
                    selected: i == _tab,
                    child: Tap(
                      key: ValueKey('tab_$i'),
                      onTap: () => setState(() => _tab = i),
                      child: AnimatedContainer(
                        duration: motion(context, tapDuration),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: i == _tab ? AppColors.greenSoft : null,
                          borderRadius: BorderRadius.circular(22),
                        ),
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
                              size: AppText.meta,
                              maxLines: 1,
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

/// A tab's own heading, with its one tool.
class TabTitle extends StatelessWidget {
  final String title;
  final String detail;
  final Widget? action;

  const TabTitle(this.title, this.detail, {super.key, this.action});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt.b(title, size: AppText.pageTitle, height: 1.25),
              Txt(detail, color: AppColors.ink2, height: 1.4),
            ],
          ),
        ),
        if (action != null) ...[const SizedBox(width: 12), action!],
      ],
    ),
  );
}
