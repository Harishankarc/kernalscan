import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/theme/ks_colors.dart';
import '../core/theme/ks_theme.dart';
import '../features/generator/ui/generator_screen.dart';
import '../features/history/ui/history_screen.dart';
import '../features/scanner/ui/scan_screen.dart';
import '../features/settings/ui/settings_screen.dart';
import 'app_scope.dart';

/// Opens straight on the live scanner. Tabs stay mounted so the camera view
/// stays attached; the scanner runs only while the Scan tab is selected.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  int _index = 0;
  final _navKeys = List.generate(3, (_) => GlobalKey<NavigatorState>());

  int get index => _index;

  void select(int i) {
    if (i == _index) {
      // Re-tapping a tab pops it to its root, as on iOS.
      if (i > 0) _navKeys[i - 1].currentState?.popUntil((r) => r.isFirst);
      return;
    }
    AppScope.read(context).haptics.selection();
    setState(() => _index = i);
    AppScope.read(context).scanner.setTabActive(i == 0);
  }

  Widget _tab(int i, Widget root) => ColoredBox(
    color: KsPalette.of(context).background,
    child: Navigator(
      key: _navKeys[i - 1],
      onGenerateRoute: (_) => CupertinoPageRoute<void>(
        builder: (ctx) =>
            ColoredBox(color: KsPalette.of(ctx).background, child: root),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final onScan = _index == 0;
    final p = onScan ? KsPalette.dark : KsPalette.of(context);
    return Scaffold(
      extendBody: true,
      backgroundColor: onScan ? Colors.black : p.background,
      body: IndexedStack(
        index: _index,
        children: [
          const ScanScreen(),
          _tab(1, const HistoryScreen()),
          _tab(2, const GeneratorScreen()),
          _tab(3, const SettingsScreen()),
        ],
      ),
      bottomNavigationBar: CupertinoTabBar(
        currentIndex: _index,
        onTap: select,
        height: 52,
        iconSize: 26,
        activeColor: p.accentText,
        inactiveColor: onScan ? KsColors.mutedOnDark : p.mutedText,
        backgroundColor: onScan
            ? const Color(0xB30B1015)
            : p.surface.withValues(alpha: 0.88),
        border: Border(top: BorderSide(color: p.separator, width: 0.5)),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.viewfinder),
            label: 'Scan',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.clock),
            label: 'History',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.qrcode),
            label: 'Create',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.gear),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
