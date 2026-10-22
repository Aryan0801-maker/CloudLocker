import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';

class SideMenu extends StatelessWidget {
  const SideMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final String location = GoRouterState.of(context).matchedLocation;

    return Drawer(
      backgroundColor: AppColors.surfaceDark,
      child: ListView(
        children: [
          DrawerHeader(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.shield, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'cloudLocker',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Secure. Private. Accessible.',
                  style: TextStyle(
                    color: Colors.white.withAlpha(153),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          DrawerListTile(
            title: "Dashboard",
            svgSrc: "assets/icons/menu_dashboard.svg",
            isSelected: location == '/dashboard',
            press: () {
              Scaffold.maybeOf(context)?.closeDrawer();
              context.go('/dashboard');
            },
          ),
          DrawerListTile(
            title: "My Documents",
            svgSrc: "assets/icons/menu_doc.svg",
            isSelected: location.startsWith('/documents'),
            press: () {
              Scaffold.maybeOf(context)?.closeDrawer();
              context.go('/documents');
            },
          ),
          DrawerListTile(
            title: "Folders",
            svgSrc: "assets/icons/folder.svg",
            isSelected: location.startsWith('/folders'),
            press: () {
              Scaffold.maybeOf(context)?.closeDrawer();
              context.go('/folders');
            },
          ),
          DrawerListTile(
            title: "Shared Documents",
            svgSrc: "assets/icons/menu_tran.svg",
            isSelected: location.startsWith('/sharing'),
            press: () {
              Scaffold.maybeOf(context)?.closeDrawer();
              context.go('/sharing');
            },
          ),
          DrawerListTile(
            title: "My Groups",
            svgSrc: "assets/icons/menu_task.svg",
            isSelected: location.startsWith('/groups'),
            press: () {
              Scaffold.maybeOf(context)?.closeDrawer();
              context.go('/groups');
            },
          ),
          DrawerListTile(
            title: "My Downloads",
            icon: Icons.download_outlined,
            isSelected: location.startsWith('/downloads'),
            press: () {
              Scaffold.maybeOf(context)?.closeDrawer();
              context.go('/downloads');
            },
          ),
          DrawerListTile(
            title: "Profile",
            svgSrc: "assets/icons/menu_setting.svg",
            isSelected: location.startsWith('/profile'),
            press: () {
              Scaffold.maybeOf(context)?.closeDrawer();
              context.go('/profile');
            },
          ),
        ],
      ),
    );
  }
}

class DrawerListTile extends StatelessWidget {
  const DrawerListTile({
    super.key,
    required this.title,
    this.svgSrc = '',
    this.icon,
    required this.press,
    this.isSelected = false,
  });

  final String title, svgSrc;
  final IconData? icon;
  final VoidCallback press;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: press,
      horizontalTitleGap: 0.0,
      selected: isSelected,
      selectedTileColor: AppColors.primary.withAlpha(25),
      leading: icon != null
          ? Icon(icon,
              color: isSelected ? AppColors.primary : Colors.white54, size: 16)
          : SvgPicture.asset(
        svgSrc,
        colorFilter: ColorFilter.mode(
          isSelected ? AppColors.primary : Colors.white54, 
          BlendMode.srcIn
        ),
        height: 16,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: isSelected ? AppColors.primary : Colors.white54,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
  }
}
