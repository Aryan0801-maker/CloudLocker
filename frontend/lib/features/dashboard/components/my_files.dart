
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../shared/responsive.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/dashboard_provider.dart';
import 'file_info_card.dart';

class MyFiles extends StatelessWidget {
  const MyFiles({
    super.key,
    required this.stats,
  });

  final DashboardStats stats;

  @override
  Widget build(BuildContext context) {
    final Size _size = MediaQuery.of(context).size;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              "My Locker Stats",
              style: Theme.of(context).textTheme.titleMedium,
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: EdgeInsets.symmetric(
                  horizontal: defaultPadding * 1.5,
                  vertical:
                      defaultPadding / (Responsive.isMobile(context) ? 2 : 1),
                ),
              ),
              onPressed: () => context.push('/upload'),
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text("Upload New", style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
        const SizedBox(height: defaultPadding),
        Responsive(
          mobile: FileInfoCardGridView(
            stats: stats,
            crossAxisCount: _size.width < 650 ? 2 : 3,
            childAspectRatio: _size.width < 650 ? 1.3 : 1,
          ),
          tablet: FileInfoCardGridView(stats: stats, crossAxisCount: 3),
          desktop: FileInfoCardGridView(
            stats: stats,
            crossAxisCount: 3,
            childAspectRatio: _size.width < 1400 ? 1.1 : 1.4,
          ),
        ),
      ],
    );
  }
}

class FileInfoCardGridView extends StatelessWidget {
  const FileInfoCardGridView({
    super.key,
    required this.stats,
    this.crossAxisCount = 3,
    this.childAspectRatio = 1,
  });

  final DashboardStats stats;
  final int crossAxisCount;
  final double childAspectRatio;

  @override
  Widget build(BuildContext context) {
    // Generate the stats cards from real data
    final String storageStr = (stats.storageUsed / (1024 * 1024)).toStringAsFixed(1);
    
    // Calculate storage percentage (assuming 1GB free tier limit for demo)
    final double storagePercentage = (stats.storageUsed / (1024 * 1024 * 1024)) * 100;

    final List<StatCardInfo> cards = [
      StatCardInfo(
        title: "Documents",
        svgSrc: "assets/icons/Documents.svg",
        value: "${stats.documentCount}",
        subtitle: "Total files",
        color: AppColors.primary,
        percentage: stats.documentCount > 0 ? 100 : 0,
      ),
      StatCardInfo(
        title: "Folders",
        svgSrc: "assets/icons/folder.svg",
        value: "${stats.folderCount}",
        subtitle: "Collections",
        color: const Color(0xFFFFA113),
        percentage: stats.folderCount > 0 ? 100 : 0,
      ),
      StatCardInfo(
        title: "Storage",
        svgSrc: "assets/icons/one_drive.svg",
        value: "$storageStr MB",
        subtitle: "Used",
        color: const Color(0xFF00B0FF),
        percentage: storagePercentage.clamp(0, 100).toInt(),
      ),
    ];

    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: cards.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: defaultPadding,
        mainAxisSpacing: defaultPadding,
        childAspectRatio: childAspectRatio,
      ),
      itemBuilder: (context, index) => FileInfoCard(info: cards[index]),
    );
  }
}
