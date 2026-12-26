import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';

/// Icon/label definition shared by the bottom bar and navigation rail.
class NavItem {
  const NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.tooltip,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final String tooltip;
}

/// Material 3 adaptive navigation shell.
///
/// Portrait and narrow screens use a bottom [NavigationBar]; landscape and wide
/// screens use a [NavigationRail] (extended at >= 1000 dp) so content keeps a
/// comfortable width and remains scrollable on compact landscape phones.
class ResponsiveNavigation extends StatelessWidget {
  const ResponsiveNavigation({
    super.key,
    required this.appBar,
    required this.body,
    required this.items,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  /// True when the viewport is landscape and wide enough for a navigation rail.
  static bool useRail(Size size) =>
      size.width >= 720 && size.width > size.height;

  final PreferredSizeWidget appBar;
  final Widget body;
  final List<NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  Widget get _content => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppSpacing.maxContentWidth,
          ),
          child: body,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (useRail(size)) {
      final extended = size.width >= 1000;
      // Compact landscape phones have little vertical room; hide rail labels
      // there so 5 destinations never overflow. Labels remain in semantics.
      final compactHeight = size.height < 500;
      return Scaffold(
        appBar: appBar,
        body: SafeArea(
          child: Row(
            children: [
              NavigationRail(
                selectedIndex: selectedIndex,
                onDestinationSelected: onDestinationSelected,
                extended: extended,
                labelType: extended || compactHeight
                    ? NavigationRailLabelType.none
                    : NavigationRailLabelType.all,
                minWidth: compactHeight ? 72 : 88,
                minExtendedWidth: 200,
                destinations: [
                  for (final item in items)
                    NavigationRailDestination(
                      icon: Tooltip(
                        message: item.tooltip,
                        child: Icon(item.icon),
                      ),
                      selectedIcon: Tooltip(
                        message: item.tooltip,
                        child: Icon(item.selectedIcon),
                      ),
                      label: Text(item.label),
                    ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: _content),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: appBar,
      body: SafeArea(child: _content),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: onDestinationSelected,
        destinations: [
          for (final item in items)
            NavigationDestination(
              icon: Icon(item.icon),
              selectedIcon: Icon(item.selectedIcon),
              label: item.label,
              tooltip: item.tooltip,
            ),
        ],
      ),
    );
  }
}
