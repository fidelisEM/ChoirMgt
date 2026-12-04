import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/choir_controller.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../widgets/page_column.dart';
import 'music_list_screen.dart';
import 'our_list_tab.dart';
import 'programme_tab.dart';

/// The music area in three tabs: the library of songs found online and
/// uploaded sheet music, the choir's own list, and the service programmes.
class MusicHubScreen extends StatelessWidget {
  const MusicHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final choirs = context.read<ChoirController>();
    final choir =
        choirs.selectedChoir ??
        (choirs.choirs.isEmpty ? null : choirs.choirs.first);

    return DefaultTabController(
      length: choir == null ? 1 : 3,
      child: Column(
        children: [
          Container(
            color: AppColors.surface,
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.gray500,
              indicatorColor: AppColors.primary,
              tabs: [
                Tab(
                  icon: const Icon(Icons.library_music_outlined, size: 20),
                  text: context.tr('musHubLibrary'),
                ),
                if (choir != null) ...[
                  Tab(
                    icon: const Icon(Icons.queue_music_outlined, size: 20),
                    text: context.tr('olOurList'),
                  ),
                  Tab(
                    icon: const Icon(Icons.church_outlined, size: 20),
                    text: context.tr('pgServiceProgramme'),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                const MusicListScreen(),
                if (choir != null) ...[
                  PageColumn(
                    child: OurListTab(
                      choirId: choir.id,
                      choirName: choir.name,
                      logoUrl: choir.imageUrl,
                    ),
                  ),
                  PageColumn(
                    child: ProgrammeTab(
                      choirId: choir.id,
                      choirName: choir.name,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
