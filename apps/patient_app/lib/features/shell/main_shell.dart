import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:asani_ui/asani_ui.dart';

/// Tabs: Home · Tokens · Family · Account (DESIGN.md §4).
/// Floating dark green pill bar (board, D-43) with icons only, just wide enough
/// for its tabs. The selected tab has a filled cream icon. Tabs say their name
/// on long-press.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.confirmation_number_outlined, Icons.confirmation_number_rounded, 'Tokens'),
    (Icons.group_outlined, Icons.group_rounded, 'Family'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Account'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: shell,
      bottomNavigationBar: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.1,
        child: SafeArea(
          minimum: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.md),
          // Centred, and only as wide as its tabs.
          child: Align(
            heightFactor: 1,
            child: Container(
              // Board (D-43): darkest green pill, soft shadow.
              height: 58,
              decoration: BoxDecoration(
                color: AppColors.navy,
                borderRadius: BorderRadius.circular(Radii.pill),
                border: AppColors.dark ? Border.all(color: AppColors.primaryMid) : null,
                boxShadow: [
                  BoxShadow(
                      color: AppColors.dark ? const Color(0xB3000000) : AppColors.navy.withValues(alpha: 0.28),
                      blurRadius: 28,
                      offset: const Offset(0, 12)),
                ],
              ),
              padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < _items.length; i++)
                    NavItem(item: _items[i], selected: shell.currentIndex == i, onTap: () => _go(i)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _go(int index) => shell.goBranch(index, initialLocation: index == shell.currentIndex);
}

/// One icon-only tab. Its name is read by screen readers and shown on long-press.
class NavItem extends StatelessWidget {
  const NavItem({super.key, required this.item, required this.selected, required this.onTap});
  final (IconData, IconData, String) item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, activeIcon, label) = item;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        container: true,
        selected: selected,
        button: true,
        label: label,
        // No ripple: the filled icon is the only feedback. The whole slot is tappable.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: 60,
            height: double.infinity,
            // The chosen icon fills in and gives a small hop.
            child: AnimatedScale(
              scale: selected ? 1.12 : 1,
              duration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 420),
              curve: selected ? Curves.easeOutBack : Curves.easeOut,
              child: AnimatedSwitcher(
                duration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 200),
                child: Icon(selected ? activeIcon : icon,
                    key: ValueKey(selected), color: selected ? AppColors.onPrimary : AppColors.primarySoft, size: 24),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
