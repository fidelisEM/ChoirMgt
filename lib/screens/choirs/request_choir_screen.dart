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

/// For someone whose choir is not in the app yet: ask the administrators to
/// register it, and follow what happens to the request.
class RequestChoirScreen extends StatefulWidget {
  const RequestChoirScreen({super.key, this.nameHint = ''});

  /// What they typed into the choir search, to save typing it again.
  final String nameHint;

  @override
  State<RequestChoirScreen> createState() => _RequestChoirScreenState();
}

class _RequestChoirScreenState extends State<RequestChoirScreen> {
  final _formKey = GlobalKey<FormState>();
  final _service = ChoirRegistrationService();
  late final _name = TextEditingController(text: widget.nameHint);
  final _acronym = TextEditingController();
  final _country = TextEditingController();
  final _diocese = TextEditingController();
  final _parish = TextEditingController();
  late final _phone = TextEditingController(
    text: context.read<AuthController>().currentUser?.phoneNumber ?? '',
  );
  final _message = TextEditingController();

  List<ChoirRegistrationRequest> _mine = [];
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _acronym,
      _country,
      _diocese,
      _parish,
      _phone,
      _message,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final userId = context.read<AuthController>().currentUser?.id;
    final mine = userId == null
        ? <ChoirRegistrationRequest>[]
        : await _service.mine(userId);
    if (!mounted) return;
    setState(() {
      _mine = mine;
      _loading = false;
    });
  }

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    final userId = context.read<AuthController>().currentUser?.id;
    if (userId == null) return;
    setState(() => _sending = true);
    final error = await _service.create(
      userId: userId,
      choirName: _name.text,
      acronym: _acronym.text,
      country: _country.text,
      diocese: _diocese.text,
      parish: _parish.text,
      contactPhone: _phone.text,
      message: _message.text,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (error == null) {
      Helpers.showSuccessSnackbar(context.tr('crSent'));
      for (final c in [
        _name,
        _acronym,
        _country,
        _diocese,
        _parish,
        _message,
      ]) {
        c.clear();
      }
      await _load();
    } else if (error == 'duplicate') {
      Helpers.showErrorSnackbar(context.tr('crDuplicate'));
    } else {
      Helpers.showErrorSnackbar(context.tr('crFailed'));
    }
  }

  Future<void> _cancel(ChoirRegistrationRequest r) async {
    final ok = await _service.cancel(r.id);
    if (!mounted) return;
    if (!ok) Helpers.showErrorSnackbar(context.tr('crFailed'));
    await _load();
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'approved':
        return AppColors.success;
      case 'rejected':
        return AppColors.error;
      case 'cancelled':
        return AppColors.gray500;
      default:
        return AppColors.warning;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('crTitle'))),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              HeroHeader(
                icon: Icons.church_rounded,
                title: context.tr('crTitle'),
                subtitle: context.tr('crSubtitle'),
              ),
              const SizedBox(height: 16),
              if (!_loading && _mine.isNotEmpty) ...[
                SectionTitle(context.tr('crYourRequests')),
                for (final r in _mine)
                  SoftCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    accent: _statusColor(r.status),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                r.choirName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.gray800,
                                ),
                              ),
                            ),
                            StatusPill(
                              context.tr('crStatus_${r.status}'),
                              _statusColor(r.status),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DateFormat('d MMM yyyy').format(r.createdAt),
                          style: const TextStyle(
                            color: AppColors.gray500,
                            fontSize: 12,
                          ),
                        ),
                        if (r.status == 'rejected' && r.response.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              '${context.tr('crReason')}: ${r.response}',
                            ),
                          ),
                        if (r.status == 'approved')
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(context.tr('crApprovedNote')),
                          ),
                        if (r.isPending)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => _cancel(r),
                              child: Text(context.tr('crWithdraw')),
                            ),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
              ],
              Form(
                key: _formKey,
                child: Column(
                  children: [
                    FormSection(
                      title: context.tr('crAboutChoir'),
                      icon: Icons.music_note_outlined,
                      children: [
                        TextFormField(
                          controller: _name,
                          textCapitalization: TextCapitalization.words,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: context.tr('choirNameLabel'),
                            prefixIcon: const Icon(Icons.music_note),
                          ),
                          validator: (v) => isValidChoirName(v ?? '')
                              ? null
                              : context.tr('crNameInvalid'),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _acronym,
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
                            labelText:
                                '${context.tr('choirAcronymLabel')} (${context.tr('optional')})',
                            hintText: 'KTB',
                            helperText: context.tr('crAcronymHelp'),
                            helperMaxLines: 3,
                            prefixIcon: const Icon(Icons.badge_outlined),
                          ),
                          validator: (v) {
                            final value = v ?? '';
                            if (value.isEmpty) return null;
                            return isValidAcronym(value)
                                ? null
                                : context.tr('choirAcronymInvalid');
                          },
                        ),
                        if (suggestAcronym(_name.text).isNotEmpty &&
                            _acronym.text.isEmpty)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: ActionChip(
                              label: Text(
                                '${context.tr('crUseSuggestion')} ${suggestAcronym(_name.text)}',
                              ),
                              onPressed: () => setState(
                                () =>
                                    _acronym.text = suggestAcronym(_name.text),
                              ),
                            ),
                          ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _country,
                          textCapitalization: TextCapitalization.words,
                          decoration: InputDecoration(
                            labelText: context.tr('choirCountryLabel'),
                            prefixIcon: const Icon(Icons.public),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _diocese,
                          textCapitalization: TextCapitalization.words,
                          decoration: InputDecoration(
                            labelText: context.tr('choirDioceseLabel'),
                            prefixIcon: const Icon(Icons.account_balance),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _parish,
                          textCapitalization: TextCapitalization.words,
                          decoration: InputDecoration(
                            labelText: context.tr('choirParishLabel'),
                            prefixIcon: const Icon(Icons.church_outlined),
                          ),
                        ),
                      ],
                    ),
                    FormSection(
                      title: context.tr('crContact'),
                      icon: Icons.contact_phone_outlined,
                      children: [
                        TextFormField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          decoration: InputDecoration(
                            labelText: context.tr('crPhone'),
                            prefixIcon: const Icon(Icons.phone_outlined),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _message,
                          maxLines: 3,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            labelText: context.tr('crMessage'),
                            hintText: context.tr('crMessageHint'),
                            alignLabelWithHint: true,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton.icon(
                        onPressed: _sending ? null : _send,
                        icon: _sending
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send),
                        label: Text(context.tr('crSend')),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
