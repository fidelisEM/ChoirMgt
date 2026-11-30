import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../controllers/music_controller.dart';
import '../../models/web_music_search_result.dart';
import '../../services/music_service.dart';
import '../../theme/music_library_theme.dart';
import '../../utils/app_translations.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/page_column.dart';

/// Opens the web search screen: a centered modal on wide screens (so the
/// sidebar/header stay visible behind it, matching the Music Library's
/// "modal, not full takeover" feel), or a full page on narrow screens.
Future<void> openMusicWebSearch(BuildContext context) async {
  if (ResponsiveUtils.isDesktop(context)) {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        insetPadding: const EdgeInsets.all(32),
        child: SizedBox(
          width: 680,
          height: MediaQuery.of(context).size.height * 0.85,
          child: const MusicWebSearchScreen(),
        ),
      ),
    );
    return;
  }

  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const MusicWebSearchScreen()),
  );
}

/// On-demand search of swahilimusicnotes.com, with three actions per
/// result: open the PDF, download it without saving, or download it (and
/// the MIDI, if present) permanently into this app's own library.
class MusicWebSearchScreen extends StatefulWidget {
  const MusicWebSearchScreen({super.key});

  @override
  State<MusicWebSearchScreen> createState() => _MusicWebSearchScreenState();
}

class _MusicWebSearchScreenState extends State<MusicWebSearchScreen> {
  final TextEditingController _queryController = TextEditingController();
  final FocusNode _queryFocusNode = FocusNode();
  final Set<String> _savingUrls = {};
  final Set<String> _downloadingUrls = {};
  bool _bulkDownloading = false;
  int _bulkDone = 0;
  int _bulkTotal = 0;

  @override
  void initState() {
    super.initState();
    _queryController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _queryController.dispose();
    _queryFocusNode.dispose();
    super.dispose();
  }

  void _search() {
    final query = _queryController.text.trim();
    if (query.length < 2) {
      Get.snackbar(
        context.tr('search'),
        context.tr('musicEnterAtLeast2Chars'),
        backgroundColor: MusicLibraryColors.warning,
        colorText: Colors.white,
      );
      return;
    }
    _queryFocusNode.unfocus();
    Provider.of<MusicController>(context, listen: false).searchWeb(query);
  }

  void _clearSearch() {
    _queryController.clear();
    Provider.of<MusicController>(context, listen: false).clearWebSearch();
    _queryFocusNode.requestFocus();
  }

  Future<void> _openPdf(WebMusicSearchResult result) async {
    if (!result.hasPdf) return;
    final uri = Uri.parse(result.pdfUrl!);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      Get.snackbar(
        context.tr('musicCouldNotOpenPdf'),
        context.tr('musicTryAgainOrDownload'),
        backgroundColor: MusicLibraryColors.danger,
        colorText: Colors.white,
      );
    }
  }

  Future<void> _downloadPdf(WebMusicSearchResult result) async {
    if (!result.hasPdf) return;
    final key = result.sourceUrl;
    final downloadFailedText = context.tr('musicDownloadFailed');
    final saveDialogTitle = context.tr('musicSaveSheetMusicPdf');
    setState(() => _downloadingUrls.add(key));

    try {
      final bytes = await MusicService().downloadFileBytes(result.pdfUrl!);
      if (bytes == null) {
        throw Exception(downloadFailedText);
      }

      final fileName = '${_safeFileName(result.title)}.pdf';

      await FilePicker.platform.saveFile(
        dialogTitle: saveDialogTitle,
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        bytes: bytes,
      );

      if (mounted) {
        Get.snackbar(
          context.tr('musicDownloaded'),
          '${result.title} ${context.tr('musicPdfDownloadedSuffix')}',
          backgroundColor: MusicLibraryColors.success,
          colorText: Colors.white,
        );
      }
    } catch (e) {
      if (mounted) {
        Get.snackbar(
          context.tr('musicDownloadFailed'),
          e.toString().replaceFirst('Exception: ', ''),
          backgroundColor: MusicLibraryColors.danger,
          colorText: Colors.white,
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingUrls.remove(key));
    }
  }

  Future<void> _downloadAndSave(WebMusicSearchResult result) async {
    final key = result.sourceUrl;
    setState(() => _savingUrls.add(key));

    try {
      final musicController = Provider.of<MusicController>(
        context,
        listen: false,
      );
      final saved = await musicController.saveWebSearchResult(result);

      if (!mounted) return;

      if (saved != null) {
        Get.snackbar(
          context.tr('musicSavedToLibrary'),
          '${result.title} ${context.tr('musicNowAvailableOfflineSuffix')}'
          '${saved.hasMidi ? ' (PDF + MIDI)' : ' (PDF)'}',
          backgroundColor: MusicLibraryColors.success,
          colorText: Colors.white,
          duration: const Duration(seconds: 3),
        );
      } else {
        Get.snackbar(
          context.tr('musicCouldNotSave'),
          context.tr('musicPdfCouldNotBeDownloadedSaved'),
          backgroundColor: MusicLibraryColors.danger,
          colorText: Colors.white,
        );
      }
    } finally {
      if (mounted) setState(() => _savingUrls.remove(key));
    }
  }

  /// Saves every result that has a PDF into the library, one at a time (the
  /// server only handles one request well; firing them all at once is what
  /// made the old 913-song catalog page time out in testing).
  Future<void> _downloadAll(List<WebMusicSearchResult> results) async {
    final toSave = results.where((r) => r.hasPdf && r.downloadable).toList();
    if (toSave.isEmpty || _bulkDownloading) return;

    setState(() {
      _bulkDownloading = true;
      _bulkDone = 0;
      _bulkTotal = toSave.length;
    });

    final musicController = Provider.of<MusicController>(
      context,
      listen: false,
    );
    var savedCount = 0;
    for (final result in toSave) {
      final saved = await musicController.saveWebSearchResult(result);
      if (saved != null) savedCount++;
      if (!mounted) return;
      setState(() => _bulkDone++);
    }

    if (!mounted) return;
    setState(() => _bulkDownloading = false);
    final failed = toSave.length - savedCount;
    Get.snackbar(
      context.tr('musicSavedToLibrary'),
      failed == 0
          ? '$savedCount/${toSave.length} ${context.tr('musicDownloadAllSavedSuffix')}'
          : '$savedCount/${toSave.length} ${context.tr('musicDownloadAllSavedSuffix')} '
                '($failed ${context.tr('musicDownloadAllFailedSuffix')})',
      backgroundColor: failed == 0
          ? MusicLibraryColors.success
          : MusicLibraryColors.warning,
      colorText: Colors.white,
      duration: const Duration(seconds: 4),
    );
  }

  String _safeFileName(String title) {
    final base = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return base.isEmpty ? 'song' : base;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MusicLibraryColors.background,
      appBar: AppBar(
        backgroundColor: MusicLibraryColors.card,
        foregroundColor: MusicLibraryColors.textPrimary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          context.tr('musicSearchWeb'),
          style: mlText(size: 17, weight: FontWeight.w700),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(20),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'swahilimusicnotes.com · IMSLP · Katoliki Muziki Nota',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: mlText(size: 11, color: MusicLibraryColors.textSecondary),
            ),
          ),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: MusicLibraryColors.backgroundGradient,
        ),
        child: PageColumn(
          child: Column(
            children: [
              _buildSearchBar(),
              Expanded(
                child: Consumer<MusicController>(
                  builder: (context, controller, child) {
                    if (controller.isWebSearching) {
                      return _buildMessageState(
                        icon: null,
                        loading: true,
                        message: context.tr('musicSearchingSite'),
                      );
                    }

                    if (controller.webSearchError != null) {
                      return _buildMessageState(
                        icon: Icons.search_off,
                        message: controller.webSearchError!,
                      );
                    }

                    if (controller.webSearchResults.isEmpty) {
                      return _buildMessageState(
                        icon: Icons.travel_explore,
                        message: context.tr('musicSearchSitePrompt'),
                        subMessage: context.tr('musicSearchSiteSubMessage'),
                      );
                    }

                    final results = controller.webSearchResults;
                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      itemCount: results.length + 1,
                      itemBuilder: (context, index) {
                        if (index == 0) return _buildResultsHeader(results);
                        return _buildResultCard(results[index - 1]);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    final hasText = _queryController.text.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Container(
        decoration: BoxDecoration(
          color: MusicLibraryColors.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: MusicLibraryColors.border),
        ),
        child: Row(
          children: [
            const SizedBox(width: 8),
            const Icon(Icons.search, color: MusicLibraryColors.textSecondary),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _queryController,
                focusNode: _queryFocusNode,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                style: mlText(size: 14),
                decoration: InputDecoration(
                  hintText: context.tr('musicSearchSongTitleHint'),
                  hintStyle: mlText(
                    size: 14,
                    color: MusicLibraryColors.textSecondary,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
            if (hasText)
              IconButton(
                icon: const Icon(
                  Icons.close,
                  size: 20,
                  color: MusicLibraryColors.textSecondary,
                ),
                onPressed: _clearSearch,
                tooltip: context.tr('musicClear'),
              ),
            Padding(
              padding: const EdgeInsets.all(6),
              child: Material(
                color: MusicLibraryColors.primary,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  onTap: _search,
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.all(10),
                    child: Icon(
                      Icons.arrow_forward,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultsHeader(List<WebMusicSearchResult> results) {
    final count = results.length;
    final downloadable = results
        .where((r) => r.hasPdf && r.downloadable)
        .length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              count == 1
                  ? '1 ${context.tr('musicSongFoundSingular')}'
                  : '$count ${context.tr('musicSongsFoundPlural')}',
              style: mlText(
                size: 13,
                weight: FontWeight.w600,
                color: MusicLibraryColors.textSecondary,
              ),
            ),
          ),
          if (downloadable > 1)
            _bulkDownloading
                ? Text(
                    '${context.tr('musicDownloadAllInProgress')} '
                    '$_bulkDone/$_bulkTotal',
                    style: mlText(
                      size: 12,
                      color: MusicLibraryColors.textSecondary,
                    ),
                  )
                : TextButton.icon(
                    onPressed: () => _downloadAll(results),
                    icon: const Icon(Icons.download_for_offline, size: 18),
                    label: Text(
                      '${context.tr('musicDownloadAll')} ($downloadable)',
                    ),
                  ),
        ],
      ),
    );
  }

  Widget _buildMessageState({
    required IconData? icon,
    required String message,
    String? subMessage,
    bool loading = false,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              const SizedBox(
                width: 40,
                height: 40,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: MusicLibraryColors.primary,
                ),
              )
            else if (icon != null)
              Icon(icon, size: 56, color: MusicLibraryColors.textSecondary),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: mlText(size: 15, weight: FontWeight.w600),
            ),
            if (subMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                subMessage,
                textAlign: TextAlign.center,
                style: mlText(
                  size: 13,
                  color: MusicLibraryColors.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard(WebMusicSearchResult result) {
    final isSaving = _savingUrls.contains(result.sourceUrl);
    final isDownloading = _downloadingUrls.contains(result.sourceUrl);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: MusicLibraryColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MusicLibraryColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: MusicLibraryColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.music_note,
              color: MusicLibraryColors.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.title,
                  style: mlText(size: 15, weight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                if (result.composer != null)
                  Row(
                    children: [
                      const Icon(
                        Icons.person_outline,
                        size: 13,
                        color: MusicLibraryColors.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          result.composer!,
                          overflow: TextOverflow.ellipsis,
                          style: mlText(
                            size: 12,
                            color: MusicLibraryColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (result.hasPdf)
                      _buildBadge('PDF', MusicLibraryColors.success),
                    if (result.hasMidi)
                      _buildBadge('MIDI', MusicLibraryColors.midiAccent),
                    _buildBadge(
                      result.sourceLabel,
                      MusicLibraryColors.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _buildIconAction(
                      icon: Icons.open_in_new,
                      tooltip: context.tr('musicOpenPdf'),
                      onPressed: result.hasPdf ? () => _openPdf(result) : null,
                    ),
                    const SizedBox(width: 4),
                    if (result.downloadable)
                      _buildIconAction(
                        icon: Icons.download_outlined,
                        tooltip: context.tr('musicDownloadPdfOnly'),
                        isLoading: isDownloading,
                        onPressed: result.hasPdf && !isDownloading
                            ? () => _downloadPdf(result)
                            : null,
                      ),
                    const SizedBox(width: 8),
                    if (result.downloadable)
                      Expanded(
                        child: SizedBox(
                          height: 38,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: MusicLibraryColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed:
                                (result.hasPdf || result.hasMidi) && !isSaving
                                ? () => _downloadAndSave(result)
                                : null,
                            icon: isSaving
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white,
                                      ),
                                    ),
                                  )
                                : const Icon(Icons.save_alt, size: 16),
                            label: Text(
                              context.tr('musicSaveToLibrary'),
                              overflow: TextOverflow.ellipsis,
                              style: mlText(
                                size: 13,
                                color: Colors.white,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: Text(
                          context.tr('musicOpensOnSourceSite'),
                          style: mlText(
                            size: 12,
                            color: MusicLibraryColors.textSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIconAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
    bool isLoading = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 38,
        height: 38,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            side: const BorderSide(color: MusicLibraryColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          onPressed: onPressed,
          child: isLoading
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(icon, size: 18, color: MusicLibraryColors.textPrimary),
        ),
      ),
    );
  }

  Widget _buildBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: mlText(size: 11, color: color, weight: FontWeight.w600),
      ),
    );
  }
}
