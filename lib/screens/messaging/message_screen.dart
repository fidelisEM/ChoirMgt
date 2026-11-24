import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import '../../controllers/choir_controller.dart';
import '../../models/models.dart';
import '../../services/inapp_notification_service.dart';
import '../../services/user_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../widgets/page_column.dart';

/// Writes an in-app message to one member or to chosen members of a choir.
/// It arrives in each person's notifications (the bell); nothing goes out by
/// SMS or email.
class MessageScreen extends StatefulWidget {
  const MessageScreen({super.key, this.member, required this.choir});
  final ChoirMemberModel? member;
  final ChoirModel choir;

  @override
  State<MessageScreen> createState() => _MessageScreenState();
}

class _MessageScreenState extends State<MessageScreen> {
  final _messageController = TextEditingController();
  final _subjectController = TextEditingController();

  List<ChoirMemberModel> _selectedMembers = [];
  bool _isUrgent = false;
  bool _sending = false;

  /// Names by user id, for the recipient list.
  final Map<String, String> _names = {};

  List<String> get _templates => [
    context.tr('msgTemplateReminder'),
    context.tr('msgTemplateSundayService'),
    context.tr('msgTemplateCongrats'),
    context.tr('msgTemplateConfirmAttendance'),
    context.tr('msgTemplateVenueChange'),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.member != null) _selectedMembers = [widget.member!];
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadNames());
  }

  @override
  void dispose() {
    _messageController.dispose();
    _subjectController.dispose();
    super.dispose();
  }

  Future<void> _loadNames() async {
    final members = context.read<ChoirController>().choirMembers;
    final users = await UserService().getUsersByIds([
      for (final m in members) m.userId,
    ]);
    if (!mounted) return;
    setState(() {
      for (final u in users) {
        _names[u.id] = u.fullName;
      }
    });
  }

  String _nameOf(ChoirMemberModel m) {
    final name = _names[m.userId];
    return name == null || name.isEmpty ? m.registrationNumber : name;
  }

  Future<void> _pickRecipients() async {
    final members = context.read<ChoirController>().choirMembers;
    final chosen = await showModalBottomSheet<List<ChoirMemberModel>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RecipientSheet(
        members: members,
        selected: _selectedMembers,
        nameOf: _nameOf,
      ),
    );
    if (chosen != null) setState(() => _selectedMembers = chosen);
  }

  void _warn(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  Future<void> _send() async {
    if (_sending) return;
    if (_messageController.text.trim().isEmpty) {
      return _warn(context.tr('msgEnterMessageError'));
    }
    if (_selectedMembers.isEmpty) {
      return _warn(context.tr('msgSelectRecipientError'));
    }
    final userIds = [
      for (final m in _selectedMembers)
        if (m.userId.isNotEmpty) m.userId,
    ];
    if (userIds.isEmpty) return _warn(context.tr('msgNoOneToSend'));

    final subject = _subjectController.text.trim();
    final heading = _isUrgent
        ? '${context.tr('msgUrgentPrefix')}${subject.isEmpty ? '' : ': $subject'}'
        : subject;

    setState(() => _sending = true);
    final sent = await InAppNotificationService().sendMessage(
      choirId: widget.choir.id,
      userIds: userIds,
      subject: heading,
      body: _messageController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _sending = false);

    if (sent == null) return _warn(context.tr('msgSendFailed'));
    if (sent == 0) return _warn(context.tr('msgNoOneToSend'));

    Get.back();
    Get.snackbar(
      context.tr('choirSuccessTitle'),
      '${context.tr('msgSentToPrefix')} $sent ${context.tr('msgMembersSuffix')}',
      backgroundColor: AppColors.primary,
      colorText: Colors.white,
    );
  }

  @override
  Widget build(BuildContext context) {
    final single = widget.member != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          single
              ? '${context.tr('msgMessageToPrefix')} ${_nameOf(widget.member!)}'
              : context.tr('msgSendMessage'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: PageColumn(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primary.withAlpha(20),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.notifications_active,
                      color: AppColors.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(context.tr('msgInAppNote'))),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _recipientsSummary(single),
              const SizedBox(height: 20),
              Text(
                context.tr('msgQuickMessages'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in _templates)
                    ActionChip(
                      label: Text(t, overflow: TextOverflow.ellipsis),
                      onPressed: () =>
                          setState(() => _messageController.text = t),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _subjectController,
                decoration: InputDecoration(
                  labelText: context.tr('msgSubject'),
                  hintText: context.tr('msgEnterSubjectHint'),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _messageController,
                maxLines: 8,
                decoration: InputDecoration(
                  labelText: context.tr('msgMessage'),
                  hintText: context.tr('msgDefaultHint'),
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('msgMarkAsUrgent')),
                subtitle: Text(context.tr('msgUrgentSubtitle')),
                value: _isUrgent,
                activeThumbColor: AppColors.primary,
                onChanged: (v) => setState(() => _isUrgent = v),
              ),
              const SizedBox(height: 80),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _sending ? null : _send,
        backgroundColor: AppColors.primary,
        icon: _sending
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.send, color: Colors.white),
        label: Text(
          context.tr('msgSendNow'),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _recipientsSummary(bool single) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.withAlpha(80)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.people, color: AppColors.primary, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              single
                  ? _nameOf(widget.member!)
                  : '${_selectedMembers.length} ${context.tr('msgRecipientsSelectedSuffix')}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (!single)
            TextButton(
              onPressed: _pickRecipients,
              child: Text(context.tr('msgSelectRecipients')),
            ),
        ],
      ),
    );
  }
}

class _RecipientSheet extends StatefulWidget {
  const _RecipientSheet({
    required this.members,
    required this.selected,
    required this.nameOf,
  });
  final List<ChoirMemberModel> members;
  final List<ChoirMemberModel> selected;
  final String Function(ChoirMemberModel) nameOf;

  @override
  State<_RecipientSheet> createState() => _RecipientSheetState();
}

class _RecipientSheetState extends State<_RecipientSheet> {
  late final Set<String> _chosen = {for (final m in widget.selected) m.id};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final shown =
        [
          for (final m in widget.members)
            if (q.isEmpty ||
                widget.nameOf(m).toLowerCase().contains(q) ||
                m.registrationNumber.toLowerCase().contains(q))
              m,
        ]..sort(
          (a, b) => widget
              .nameOf(a)
              .toLowerCase()
              .compareTo(widget.nameOf(b).toLowerCase()),
        );

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text(
              context.tr('msgSelectRecipients'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: InputDecoration(
                hintText: context.tr('msgSearchMembersHint'),
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            Row(
              children: [
                TextButton(
                  onPressed: () => setState(
                    () => _chosen.addAll(widget.members.map((m) => m.id)),
                  ),
                  child: Text(context.tr('msgSelectAll')),
                ),
                TextButton(
                  onPressed: () => setState(_chosen.clear),
                  child: Text(context.tr('msgClearAll')),
                ),
              ],
            ),
            Expanded(
              child: ListView.builder(
                itemCount: shown.length,
                itemBuilder: (context, i) {
                  final m = shown[i];
                  return CheckboxListTile(
                    value: _chosen.contains(m.id),
                    activeColor: AppColors.primary,
                    title: Text(widget.nameOf(m)),
                    subtitle: Text(m.registrationNumber),
                    onChanged: (on) => setState(() {
                      on == true ? _chosen.add(m.id) : _chosen.remove(m.id);
                    }),
                  );
                },
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(context.tr('cancel')),
                  ),
                ),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, [
                      for (final m in widget.members)
                        if (_chosen.contains(m.id)) m,
                    ]),
                    child: Text('${context.tr('select')} ${_chosen.length}'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
