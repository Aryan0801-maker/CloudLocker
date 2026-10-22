import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/responsive.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/dashboard_provider.dart';

import '../components/header.dart';
import '../components/my_files.dart';
import '../components/recent_files.dart';
import '../components/storage_details.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    // Silently refresh stats whenever the dashboard becomes visible, so
    // files deleted (or renamed/moved) elsewhere never linger here.
    // Skipped while the very first load is still in flight to avoid a
    // duplicate request; refresh keeps the previous data on screen (no flash).
    Future.microtask(() {
      if (!ref.read(dashboardStatsProvider).isLoading) {
        ref.invalidate(dashboardStatsProvider);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final statsAsync = ref.watch(dashboardStatsProvider);

    return Scaffold(
      body: SafeArea(
        child: statsAsync.when(
          data: (stats) => RefreshIndicator(
            onRefresh: () => ref.refresh(dashboardStatsProvider.future),
            color: AppColors.primary,
            child: SingleChildScrollView(
              primary: false,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(defaultPadding),
              child: Column(
                children: [
                  const Header(),
                  const SizedBox(height: defaultPadding),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 5,
                        child: Column(
                          children: [
                            MyFiles(stats: stats),
                            const SizedBox(height: defaultPadding),
                            RecentFiles(stats: stats),
                            if (Responsive.isMobile(context))
                              const SizedBox(height: defaultPadding),
                            if (Responsive.isMobile(context))
                              StorageDetails(stats: stats),
                          ],
                        ),
                      ),
                      if (!Responsive.isMobile(context))
                        const SizedBox(width: defaultPadding),
                      // On Desktop/Tablet, show it on the side
                      if (!Responsive.isMobile(context))
                        Expanded(
                          flex: 2,
                          child: StorageDetails(stats: stats),
                        ),
                    ],
                  )
                ],
              ),
            ),
          ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, stack) => Center(child: Text('Error: $err')),
        ),
      ),
    );
  }
}
