import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../models/choir_registration_model.dart';
import '../../services/choir_registration_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_codes.dart';
import '../../utils/choir_request_rules.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';
import '../../widgets/ui_kit.dart';

/// For account Admins and Super Admins: the choirs people have asked to have
/// registered. Approving registers the choir with the requester as its admin.
class ChoirRequestsScreen extends StatefulWidget {
  const ChoirRequestsScreen({super.key});

  @override
  State<ChoirRequestsScreen> createState() => _ChoirRequestsScreenState();
}

class _ChoirRequestsScreenState extends State<ChoirRequestsScreen> {
  final _service = ChoirRegistrationService();
  List<ChoirRegistrationRequest> _requests = [];
  bool _loading = true;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await _service.pending();
    if (!mounted) return;
    setState(() {
      _requests = list;
      _loading = false;
    });
  }

  Future<void> _approve(ChoirRegistrationRequest r) async {
    final acronymController = TextEditingController(
      text: r.acronym.isNotEmpty ? r.acronym : suggestAcronym(r.choirName),
    );
    final acronym = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('crApproveTitle')),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${r.choirName}\n${context.tr('crApproveBody')} '
                '${r.requesterName.isEmpty ? r.requesterEmail : r.requesterName}',
              ),
              const SizedBox(height: 14),
              TextField(
                controller: acronymController,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  TextInputFormatter.withFunction(
                    (old, value) => value.copyWith(
                      text: normaliseAcronym(value.text),
                      selection: TextSelection.collapsed(
                        offset: normaliseAcronym(value.text).length,
                      ),
                    ),
                  ),
                ],
                decoration: InputDecoration(
                  labelText: context.tr('choirAcronymLabel'),
                  helperText: context.tr('choirAcronymHelp'),
                  helperMaxLines: 3,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () {
              if (!isValidAcronym(acronymController.text)) {
                Helpers.showErrorSnackbar(context.tr('choirAcronymInvalid'));
                return;
              }
              Navigator.pop(dialogContext, acronymController.text);
            },
            child: Text(context.tr('crApprove')),
          ),
        ],
      ),
    );
    acronymController.dispose();
    if (acronym == null || !mounted) return;

    final me = context.read<AuthController>().currentUser;
    if (me == null) return;
    setState(() => _busyId = r.id);
    final error = await _service.approve(r, acronym: acronym, handledBy: me.id);
    if (!mounted) return;
    setState(() => _busyId = null);
    if (error == null) {
      Helpers.showSuccessSnackbar(context.tr('crApproved'));
    } else if (error == 'mark') {
      Helpers.showErrorSnackbar(context.tr('crApproveMarkFailed'));
    } else {
      Helpers.showErrorSnackbar(context.tr('crApproveFailed'));
    }
    await _load();
  }

  Future<void> _decline(ChoirRegistrationRequest r) async {
    final reason = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('crDeclineTitle')),
        content: SizedBox(
          width: 400,
          child: TextField(
            controller: reason,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: context.tr('crReason'),
              hintText: context.tr('crReasonHint'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('crDecline')),
          ),
        ],
      ),
    );
    final text = reason.text;
    reason.dispose();
    if (go != true || !mounted) return;
    final me = context.read<AuthController>().currentUser;
    if (me == null) return;
    setState(() => _busyId = r.id);
    final ok = await _service.reject(r.id, reason: text, handledBy: me.id);
    if (!mounted) return;
    setState(() => _busyId = null);
    if (!ok) Helpers.showErrorSnackbar(context.tr('crFailed'));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('crQueueTitle'))),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      HeroHeader(
                        icon: Icons.how_to_reg_rounded,
                        title: context.tr('crQueueTitle'),
                        subtitle: context.tr('crQueueSubtitle'),
                        stats: [
                          HeroStat(
                            '${_requests.length}',
                            context.tr('crWaiting'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (_requests.isEmpty)
                        EmptyState(
                          icon: Icons.inbox_outlined,
                          text: context.tr('crQueueEmpty'),
                        ),
                      for (final r in _requests)
                        SoftCard(
                          margin: const EdgeInsets.only(bottom: 12),
                          accent: AppColors.warning,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.choirName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                  color: AppColors.gray800,
                                ),
                              ),
                              if (r.place.isNotEmpty)
                                Text(
                                  r.place,
                                  style: const TextStyle(
                                    color: AppColors.gray600,
                                  ),
                                ),
                              const SizedBox(height: 8),
                              _line(
                                Icons.person_outline,
                                r.requesterName.isEmpty
                                    ? r.requesterEmail
                                    : r.requesterName,
                              ),
                              if (r.requesterEmail.isNotEmpty &&
                                  r.requesterName.isNotEmpty)
                                _line(Icons.mail_outline, r.requesterEmail),
                              if (r.contactPhone.isNotEmpty)
                                _line(Icons.phone_outlined, r.contactPhone),
                              if (r.acronym.isNotEmpty)
                                _line(
                                  Icons.badge_outlined,
                                  '${context.tr('crSuggested')}: ${r.acronym}',
                                ),
                              _line(
                                Icons.schedule,
                                DateFormat(
                                  'd MMM yyyy, HH:mm',
                                ).format(r.createdAt),
                              ),
                              if (r.message.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(r.message),
                              ],
                              const SizedBox(height: 12),
                              if (_busyId == r.id)
                                const Center(child: CircularProgressIndicator())
                              else
                                Row(
                                  children: [
                                    Expanded(
                                      child: FilledButton.icon(
                                        onPressed: () => _approve(r),
                                        icon: const Icon(Icons.check, size: 18),
                                        label: Text(context.tr('crApprove')),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () => _decline(r),
                                        icon: const Icon(Icons.close, size: 18),
                                        label: Text(context.tr('crDecline')),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _line(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 3),
    child: Row(
      children: [
        Icon(icon, size: 16, color: AppColors.gray500),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
      ],
    ),
  );
}
