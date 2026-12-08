import 'dart:typed_data';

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
import '../../utils/web_music_bulk.dart';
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
  const MusicWebSearchScreen({super.key, this.saveZip});

  /// Hands the finished zip to the person (a save dialog). Tests replace it.
  final Future<void> Function({
    required String dialogTitle,
    required String fileName,
    required Uint8List bytes,
  })?
  saveZip;

  @override
  State<MusicWebSearchScreen> createState() => _MusicWebSearchScreenState();
}

class _MusicWebSearchScreenState extends State<MusicWebSearchScreen> {
  final TextEditingController _queryController = TextEditingController();
  final FocusNode _queryFocusNode = FocusNode();
  final Set<String> _savingUrls = {};
  final Set<String> _downloadingUrls = {};

  /// The results the person has marked (by their address on the site), for
  /// saving or downloading together.
  final Set<String> _marked = {};
  bool _bulkBusy = false;
  bool _bulkStop = false;
  int _bulkDone = 0;
  int _bulkTotal = 0;
  String _bulkWhat = '';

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
    _marked.clear();
    Provider.of<MusicController>(context, listen: false).searchWeb(query);
  }

  void _clearSearch() {
    _queryController.clear();
    _marked.clear();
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

  bool _hasFiles(WebMusicSearchResult r) => r.hasPdf || r.hasMidi;

  List<WebMusicSearchResult> _markedResults(MusicController c) => [
    for (final r in c.webSearchResults)
      if (_marked.contains(r.sourceUrl) && _hasFiles(r)) r,
  ];

  void _toggleAll(MusicController c, bool on) {
    setState(() {
      _marked.clear();
      if (on) {
        _marked.addAll([
          for (final r in c.webSearchResults)
            if (_hasFiles(r)) r.sourceUrl,
        ]);
      }
    });
  }

  void _startBulk(String what, int total) => setState(() {
    _bulkBusy = true;
    _bulkStop = false;
    _bulkDone = 0;
    _bulkTotal = total;
    _bulkWhat = what;
  });

  void _endBulk() {
    if (mounted) setState(() => _bulkBusy = false);
  }

  /// Saves every marked song into the library, one after another.
  Future<void> _saveMarked() async {
    final controller = Provider.of<MusicController>(context, listen: false);
    final items = _markedResults(controller);
    if (items.isEmpty || _bulkBusy) return;
    _startBulk(context.tr('musicBulkSaving'), items.length);
    final summary = await controller.saveWebSearchResultsBulk(
      items,
      onProgress: (done, total) {
        if (mounted) setState(() => _bulkDone = done);
      },
      cancelled: () => _bulkStop,
    );
    _endBulk();
    if (!mounted) return;
    setState(() {
      // What went in or was already there is done; the rest stay marked so
      // they can be tried again.
      final left = {...summary.failed, ...summary.notTried};
      _marked.removeWhere((url) {
        final r = items.where((i) => i.sourceUrl == url).firstOrNull;
        return r != null && !left.contains(r.title);
      });
    });
    await _showSummary(summary);
  }

  Future<void> _showSummary(BulkSaveSummary s) {
    Widget line(String key, List<String> titles) => titles.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${titles.length} ${context.tr(key)}'
              '${titles.length <= 6 ? ': ${titles.join(', ')}' : ''}',
              style: mlText(size: 13),
            ),
          );
    return showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(d.tr('musicBulkDone')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              line('musicBulkSummarySaved', s.saved),
              line('musicBulkSummaryAlready', s.alreadyThere),
              line('musicBulkSummaryFailed', s.failed),
              line('musicBulkSummaryStopped', s.notTried),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: Text(d.tr('close')),
          ),
        ],
      ),
    );
  }

  /// Fetches every marked song's files and downloads them as one zip.
  Future<void> _downloadMarkedZip() async {
    final controller = Provider.of<MusicController>(context, listen: false);
    final items = _markedResults(controller);
    if (items.isEmpty || _bulkBusy) return;
    final zipFailedText = context.tr('musicDownloadFailed');
    final saveTitle = context.tr('musicSaveZipTitle');
    _startBulk(context.tr('musicBulkPreparing'), items.length);
    final failed = <String>[];
    final notTried = <String>[];
    final bytes = await controller.zipWebSearchResults(
      items,
      failed: failed,
      notTried: notTried,
      onProgress: (done, total) {
        if (mounted) setState(() => _bulkDone = done);
      },
      cancelled: () => _bulkStop,
    );
    _endBulk();
    if (!mounted) return;
    if (bytes == null) {
      _say(
        _bulkStop ? zipFailedText : context.tr('musicBulkNothingFetched'),
        error: true,
      );
      return;
    }
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final save = widget.saveZip ?? _pickAndSave;
    await save(
      dialogTitle: saveTitle,
      fileName: 'swahili-music-$stamp.zip',
      bytes: bytes,
    );
    if (!mounted) return;
    final inZip = items.length - failed.length - notTried.length;
    _say(
      [
        '$inZip ${context.tr('musicBulkInZip')}',
        if (failed.isNotEmpty)
          '${failed.length} ${context.tr('musicBulkSummaryFailed')}: ${failed.join(', ')}',
        if (notTried.isNotEmpty)
          '${notTried.length} ${context.tr('musicBulkSummaryStopped')}',
      ].join(', '),
    );
  }

  Future<void> _pickAndSave({
    required String dialogTitle,
    required String fileName,
    required Uint8List bytes,
  }) async {
    await FilePicker.platform.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: const ['zip'],
      bytes: bytes,
    );
  }

  void _say(String text, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error
            ? MusicLibraryColors.danger
            : MusicLibraryColors.success,
      ),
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
              'swahilimusicnotes.com',
              style: mlText(size: 12, color: MusicLibraryColors.textSecondary),
            ),
          ),
        ),
      ),
      body: Container(
        decoration: BoxDecoration(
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
                        if (index == 0) {
                          return _buildResultsHeader(
                            results.length,
                            controller,
                          );
                        }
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
            Icon(Icons.search, color: MusicLibraryColors.textSecondary),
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
                icon: Icon(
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

  Widget _buildResultsHeader(int count, MusicController controller) {
    final usable = controller.webSearchResults.where(_hasFiles).length;
    final marked = _markedResults(controller).length;
    final allMarked = usable > 0 && marked == usable;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            count == 1
                ? '1 ${context.tr('musicSongFoundSingular')}'
                : '$count ${context.tr('musicSongsFoundPlural')}',
            style: mlText(
              size: 13,
              weight: FontWeight.w600,
              color: MusicLibraryColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              InkWell(
                key: const Key('markAll'),
                onTap: usable == 0 || _bulkBusy
                    ? null
                    : () => _toggleAll(controller, !allMarked),
                borderRadius: BorderRadius.circular(6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: allMarked ? true : (marked == 0 ? false : null),
                      tristate: true,
                      onChanged: usable == 0 || _bulkBusy
                          ? null
                          : (_) => _toggleAll(controller, !allMarked),
                    ),
                    Text(
                      marked == 0
                          ? context.tr('musicSelectAll')
                          : '$marked ${context.tr('musicMarked')}',
                      style: mlText(size: 13, weight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                key: const Key('saveMarked'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: MusicLibraryColors.primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: marked == 0 || _bulkBusy ? null : _saveMarked,
                icon: const Icon(Icons.save_alt, size: 16),
                label: Text(context.tr('musicSaveMarked')),
              ),
              OutlinedButton.icon(
                key: const Key('zipMarked'),
                onPressed: marked == 0 || _bulkBusy ? null : _downloadMarkedZip,
                icon: const Icon(Icons.folder_zip_outlined, size: 16),
                label: Text(context.tr('musicDownloadZip')),
              ),
            ],
          ),
          if (_bulkBusy) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: _bulkTotal == 0 ? null : _bulkDone / _bulkTotal,
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$_bulkWhat $_bulkDone ${context.tr('musicOf')} $_bulkTotal',
                    style: mlText(
                      size: 12,
                      color: MusicLibraryColors.textSecondary,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('stopBulk'),
                  onPressed: _bulkStop
                      ? null
                      : () => setState(() => _bulkStop = true),
                  child: Text(context.tr('cancel')),
                ),
              ],
            ),
          ],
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
          Checkbox(
            key: Key('mark_${result.sourceUrl}'),
            value: _marked.contains(result.sourceUrl),
            onChanged: !_hasFiles(result) || _bulkBusy
                ? null
                : (on) => setState(() {
                    if (on == true) {
                      _marked.add(result.sourceUrl);
                    } else {
                      _marked.remove(result.sourceUrl);
                    }
                  }),
          ),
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
                Row(
                  children: [
                    if (result.composer != null) ...[
                      Icon(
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
                      const SizedBox(width: 8),
                    ],
                    if (result.hasPdf)
                      _buildBadge('PDF', MusicLibraryColors.success),
                    if (result.hasMidi) ...[
                      const SizedBox(width: 6),
                      _buildBadge('MIDI', MusicLibraryColors.midiAccent),
                    ],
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
                    _buildIconAction(
                      icon: Icons.download_outlined,
                      tooltip: context.tr('musicDownloadPdfOnly'),
                      isLoading: isDownloading,
                      onPressed: result.hasPdf && !isDownloading
                          ? () => _downloadPdf(result)
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: MusicLibraryColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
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
            side: BorderSide(color: MusicLibraryColors.border),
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
