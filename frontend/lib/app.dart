import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/api/api_client.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/app_colors.dart';

import 'features/auth/screens/splash_screen.dart';
import 'features/auth/screens/login_screen.dart';
import 'features/auth/screens/signup_screen.dart';
import 'features/auth/screens/otp_screen.dart';

import 'features/dashboard/screens/dashboard_screen.dart';
import 'features/documents/screens/documents_screen.dart';
import 'features/documents/screens/document_viewer_screen.dart';
import 'features/documents/screens/upload_screen.dart';
import 'features/folders/screens/folders_screen.dart';
import 'features/folders/screens/folder_detail_screen.dart';
import 'features/sharing/screens/sharing_screen.dart';
import 'features/sharing/screens/groups_screen.dart';
import 'features/sharing/screens/group_details_screen.dart';
import 'features/sharing/screens/group_invitations_screen.dart';
import 'features/downloads/screens/downloads_screen.dart';
import 'features/notifications/screens/notifications_screen.dart';
import 'features/profile/screens/profile_screen.dart';
import 'features/logs/screens/activity_logs_screen.dart';
import 'features/auth/providers/auth_provider.dart';

import 'shared/widgets/side_menu.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      final authStatus = ref.read(authProvider).status;
      final isGoingToAuth = state.matchedLocation == '/login' ||
                           state.matchedLocation == '/signup' ||
                           state.matchedLocation == '/otp' ||
                           state.matchedLocation == '/';
                           
      if (authStatus == AuthStatus.unauthenticated && !isGoingToAuth) {
        return '/login';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(path: '/signup', builder: (context, state) => const SignupScreen()),
      GoRoute(path: '/otp', builder: (context, state) => const OtpScreen()),
      
      ShellRoute(
        builder: (context, state, child) {
          return ScaffoldWithSideMenu(child: child);
        },
        routes: [
          GoRoute(path: '/dashboard', builder: (context, state) => const DashboardScreen()),
          GoRoute(path: '/documents', builder: (context, state) => const DocumentsScreen()),
          GoRoute(path: '/folders', builder: (context, state) => const FoldersScreen()),
          GoRoute(path: '/sharing', builder: (context, state) => const SharingScreen()),
          GoRoute(path: '/downloads', builder: (context, state) => const DownloadsScreen()),
          GoRoute(path: '/groups', builder: (context, state) => const GroupsScreen()),
          // NOTE: static path must come before /groups/:id
          GoRoute(path: '/groups/invitations', builder: (context, state) => const GroupInvitationsScreen()),
          GoRoute(path: '/groups/:id', builder: (context, state) => GroupDetailsScreen(
            groupId: state.pathParameters['id']!,
            initialName: state.extra as String?,
          )),
          GoRoute(path: '/profile', builder: (context, state) => const ProfileScreen()),
        ],
      ),
      
      GoRoute(path: '/documents/:id', builder: (context, state) => DocumentViewerScreen(documentId: state.pathParameters['id']!)),
      GoRoute(path: '/upload', builder: (context, state) => UploadScreen(
        folderId: state.uri.queryParameters['folderId'],
      )),
      GoRoute(path: '/folders/:id', builder: (context, state) => FolderDetailScreen(folderId: state.pathParameters['id']!)),
      GoRoute(path: '/notifications', builder: (context, state) => const NotificationsScreen()),
      GoRoute(path: '/logs', builder: (context, state) => const ActivityLogsScreen()),
    ],
  );

  // Expired/invalid session on any authenticated call: clear UI state and
  // return the user to login with a clear message (no raw error dumps).
  ApiClient.onSessionExpired = () {
    ref.read(authProvider.notifier).logout();
    if (router.routeInformationProvider.value.uri.path != '/login') {
      router.go('/login');
    }
  };

  return router;
});

class ScaffoldWithSideMenu extends StatelessWidget {
  const ScaffoldWithSideMenu({
    required this.child,
    super.key,
  });

  final Widget child;

  int _calculateSelectedIndex(BuildContext context) {
    final String location = GoRouterState.of(context).matchedLocation;
    if (location.startsWith('/dashboard')) return 0;
    if (location.startsWith('/documents') || location.startsWith('/folders')) return 1;
    if (location.startsWith('/sharing') || location.startsWith('/groups')) return 2;
    if (location.startsWith('/downloads')) return 3;
    if (location.startsWith('/profile')) return 4;
    return 0;
  }

  void _onItemTapped(int index, BuildContext context) {
    switch (index) {
      case 0:
        context.go('/dashboard');
        break;
      case 1:
        context.go('/documents');
        break;
      case 2:
        context.go('/sharing');
        break;
      case 3:
        context.go('/downloads');
        break;
      case 4:
        context.go('/profile');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final bool isDesktop = screenWidth >= 1100;
    final bool isTablet = screenWidth >= 600 && screenWidth < 1100;

    return Scaffold(
      drawer: isDesktop ? null : const SideMenu(),
      body: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isDesktop)
              const Expanded(
                flex: 1,
                child: SideMenu(),
              ),
            if (isTablet)
              const SizedBox(
                width: 72,
                child: _CompactSideMenu(),
              ),
            Expanded(
              flex: isDesktop ? 5 : isTablet ? 4 : 1,
              child: child,
            ),
          ],
        ),
      ),
      bottomNavigationBar: isDesktop || isTablet
          ? null
          : BottomNavigationBar(
              type: BottomNavigationBarType.fixed,
              backgroundColor: AppColors.backgroundDark,
              selectedItemColor: AppColors.primary,
              unselectedItemColor: Colors.white54,
              currentIndex: _calculateSelectedIndex(context),
              onTap: (index) => _onItemTapped(index, context),
              items: const [
                BottomNavigationBarItem(icon: Icon(Icons.home_outlined), label: 'Home'),
                BottomNavigationBarItem(icon: Icon(Icons.folder_outlined), label: 'Files'),
                BottomNavigationBarItem(icon: Icon(Icons.people_outline), label: 'Shared'),
                BottomNavigationBarItem(icon: Icon(Icons.download_outlined), label: 'Downloads'),
                BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Profile'),
              ],
            ),
    );
  }
}

/// Compact icon-only side menu for tablet view
class _CompactSideMenu extends StatelessWidget {
  const _CompactSideMenu();

  @override
  Widget build(BuildContext context) {
    final String location = GoRouterState.of(context).matchedLocation;

    final items = [
      _CompactNavItem(icon: Icons.dashboard_outlined, selectedIcon: Icons.dashboard, route: '/dashboard', label: 'Home', selected: location.startsWith('/dashboard')),
      _CompactNavItem(icon: Icons.folder_outlined, selectedIcon: Icons.folder, route: '/documents', label: 'Files', selected: location.startsWith('/documents') || location.startsWith('/folders')),
      _CompactNavItem(icon: Icons.people_outline, selectedIcon: Icons.people, route: '/sharing', label: 'Shared', selected: location.startsWith('/sharing') || location.startsWith('/groups')),
      _CompactNavItem(icon: Icons.download_outlined, selectedIcon: Icons.download, route: '/downloads', label: 'Downloads', selected: location.startsWith('/downloads')),
      _CompactNavItem(icon: Icons.person_outline, selectedIcon: Icons.person, route: '/profile', label: 'Profile', selected: location.startsWith('/profile')),
    ];

    return Container(
      color: AppColors.surfaceDark,
      child: Column(
        children: [
          const SizedBox(height: 16),
          // Logo
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.shield, color: Colors.white, size: 20),
          ),
          const SizedBox(height: 24),
          // Nav items
          Expanded(
            child: ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, index) => items[index],
            ),
          ),
          // Drawer button
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: IconButton(
              icon: const Icon(Icons.menu, color: Colors.white54, size: 20),
              onPressed: () => Scaffold.of(context).openDrawer(),
              tooltip: 'Open menu',
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactNavItem extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String route;
  final String label;
  final bool selected;

  const _CompactNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.route,
    required this.label,
    required this.selected,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Material(
        color: selected ? AppColors.primary.withAlpha(25) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => context.go(route),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selected ? selectedIcon : icon,
                  color: selected ? AppColors.primary : Colors.white54,
                  size: 22,
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 9,
                    color: selected ? AppColors.primary : Colors.white54,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    
    return MaterialApp.router(
      title: 'SecureVault',
      themeMode: ThemeMode.dark,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
  }
}
