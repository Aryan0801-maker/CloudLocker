import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/dashboard_provider.dart';
import 'storage_info_card.dart';

class StorageDetails extends StatelessWidget {
  const StorageDetails({
    super.key,
    required this.stats,
  });

  final DashboardStats stats;

  @override
  Widget build(BuildContext context) {
    // Quick and dirty calculation for storage breakdown
    int docsSize = 0;
    int mediaSize = 0;
    int otherSize = 0;

    int docsCount = 0;
    int mediaCount = 0;
    int otherCount = 0;

    for (var doc in stats.allDocuments) {
      final type = doc.fileType.toLowerCase();
      if (type.contains('pdf') || type.contains('word') || type.contains('doc') || type.contains('sheet')) {
        docsSize += doc.fileSize;
        docsCount++;
      } else if (type.contains('image') || type.contains('video')) {
        mediaSize += doc.fileSize;
        mediaCount++;
      } else {
        otherSize += doc.fileSize;
        otherCount++;
      }
    }

    String formatSize(int bytes) {
      if (bytes == 0) return "0 MB";
      return (bytes / (1024 * 1024)).toStringAsFixed(2) + " MB";
    }

    return Container(
      padding: const EdgeInsets.all(defaultPadding),
      decoration: const BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.all(Radius.circular(10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Storage Details",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: defaultPadding),
          // We can re-integrate the PieChart later if needed.
          StorageInfoCard(
            svgSrc: "assets/icons/Documents.svg",
            title: "Documents",
            amountOfFiles: formatSize(docsSize),
            numOfFiles: docsCount,
          ),
          StorageInfoCard(
            svgSrc: "assets/icons/media.svg",
            title: "Media Files",
            amountOfFiles: formatSize(mediaSize),
            numOfFiles: mediaCount,
          ),
          StorageInfoCard(
            svgSrc: "assets/icons/folder.svg",
            title: "Other Files",
            amountOfFiles: formatSize(otherSize),
            numOfFiles: otherCount,
          ),
        ],
      ),
    );
  }
}
