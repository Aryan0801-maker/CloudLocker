import 'package:flutter/material.dart';
import '../../../core/api/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/document_opener.dart';
import '../../../shared/models/document_model.dart';

class DocumentSearchDelegate extends SearchDelegate<DocumentModel?> {
  final ApiClient _api = ApiClient();

  @override
  ThemeData appBarTheme(BuildContext context) {
    final theme = Theme.of(context);
    return theme.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surfaceDark,
        elevation: 0,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: InputBorder.none,
      ),
    );
  }

  @override
  List<Widget>? buildActions(BuildContext context) {
    return [
      if (query.isNotEmpty)
        IconButton(
          icon: const Icon(Icons.clear),
          onPressed: () {
            query = '';
            showSuggestions(context);
          },
        ),
    ];
  }

  @override
  Widget? buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () => close(context, null),
    );
  }

  @override
  Widget buildResults(BuildContext context) {
    return _buildSearchResults();
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    if (query.isEmpty) {
      return const Center(
        child: Text(
          'Type to search documents...',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      );
    }
    return _buildSearchResults();
  }

  Widget _buildSearchResults() {
    return FutureBuilder(
      future: _api.get('/documents/', queryParameters: {'search': query}),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        final data = snapshot.data?.data;
        final docsList = data['documents'] as List<dynamic>? ?? [];
        final docs = docsList.map((e) => DocumentModel.fromJson(e)).toList();

        if (docs.isEmpty) {
          return const Center(
            child: Text(
              'No documents found.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          );
        }

        return ListView.builder(
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final doc = docs[index];
            return ListTile(
              leading: Icon(doc.iconData, color: doc.iconColor),
              title: Text(doc.fileName),
              subtitle: Text(doc.formattedSize),
              // Central opener handles password-protected + E2E-encrypted files.
              onTap: () {
                close(context, null);
                DocumentOpener.open(context, doc);
              },
            );
          },
        );
      },
    );
  }
}
