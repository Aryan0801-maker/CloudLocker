import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/document_model.dart';
import '../../../core/utils/document_opener.dart';
import '../../documents/widgets/document_options_sheet.dart';
import '../providers/dashboard_provider.dart';

class RecentFiles extends StatelessWidget {
  const RecentFiles({
    super.key,
    required this.stats,
  });

  final DashboardStats stats;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(defaultPadding),
      decoration: const BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.all(Radius.circular(10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Recent Documents",
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SizedBox(
            width: double.infinity,
            child: DataTable(
              showCheckboxColumn: false,
              columnSpacing: defaultPadding,
              horizontalMargin: 0,
              columns: const [
                DataColumn(
                  label: Text("File Name"),
                ),
                DataColumn(
                  label: Text("Date"),
                ),
                DataColumn(
                  label: Text("Size"),
                ),
                DataColumn(
                  label: Text(""),
                ),
              ],
              rows: List.generate(
                stats.allDocuments.take(5).length,
                (index) => recentFileDataRow(context, stats.allDocuments[index]),
              ),
            ),
          ),
          if (stats.allDocuments.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32.0),
              child: Center(
                child: Text(
                  "No recent documents found.",
                  style: TextStyle(color: Colors.white54),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

DataRow recentFileDataRow(BuildContext context, DocumentModel fileInfo) {
  final dateStr = DateFormat('dd-MM-yyyy').format(fileInfo.uploadDate);

  final sizeStr = (fileInfo.fileSize / (1024 * 1024)).toStringAsFixed(2) + " MB";

  String iconPath = "assets/icons/unknown.svg";
  final type = fileInfo.fileType.toLowerCase();
  if (type.contains('pdf')) {
    iconPath = "assets/icons/pdf_file.svg";
  } else if (type.contains('image')) {
    iconPath = "assets/icons/media_file.svg";
  } else if (type.contains('word') || type.contains('doc')) {
    iconPath = "assets/icons/doc_file.svg";
  } else if (type.contains('excel') || type.contains('sheet')) {
    iconPath = "assets/icons/excel_file.svg";
  }

  return DataRow(
    onSelectChanged: (_) => DocumentOpener.open(context, fileInfo),
    cells: [
      DataCell(
        Row(
          children: [
            SvgPicture.asset(
              iconPath,
              height: 30,
              width: 30,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: defaultPadding),
              child: SizedBox(
                width: 150,
                child: Text(
                  fileInfo.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
      DataCell(Text(dateStr)),
      DataCell(Text(sizeStr)),
      DataCell(
        IconButton(
          icon: const Icon(Icons.more_vert, color: Colors.white54),
          onPressed: () {
            DocumentOptionsSheet.show(context, fileInfo);
          },
        ),
      ),
    ],
  );
}
