import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/choir_controller.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../widgets/page_column.dart';
import 'certificates_tab.dart';
import 'directory_tab.dart';
import 'gallery_tab.dart';

/// The choir community: the member directory, the photo and video gallery,
/// and certificates.
class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final choirs = context.read<ChoirController>();
    final choirId =
        choirs.selectedChoir?.id ??
        (choirs.choirs.isEmpty ? null : choirs.choirs.first.id);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('cmCommunity')),
          bottom: TabBar(
            tabs: [
              Tab(text: context.tr('cmDirectory')),
              Tab(text: context.tr('cmGallery')),
              Tab(text: context.tr('cmCertificates')),
            ],
          ),
        ),
        body: Container(
          decoration: const BoxDecoration(
            gradient: AppColors.backgroundGradient,
          ),
          child: choirId == null
              ? Center(child: Text(context.tr('evNoEvents')))
              : PageColumn(
                  child: TabBarView(
                    children: [
                      DirectoryTab(choirId: choirId),
                      GalleryTab(choirId: choirId),
                      CertificatesTab(choirId: choirId),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
