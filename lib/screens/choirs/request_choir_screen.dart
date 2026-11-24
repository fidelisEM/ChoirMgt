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

/// For someone whose choir is not in the app yet: a short guided request in
/// three steps (the choir, the place, then check and send), with a live
/// preview of the code the choir would get, and a tracker for each request
/// they have sent.
class RequestChoirScreen extends StatefulWidget {
  const RequestChoirScreen({super.key, this.nameHint = ''});

  /// What they typed into the choir search, to save typing it again.
  final String nameHint;

  @override
  State<RequestChoirScreen> createState() => _RequestChoirScreenState();
}

class _RequestChoirScreenState extends State<RequestChoirScreen> {
  static const _countries = [
    'Tanzania',
    'Kenya',
    'Uganda',
    'Rwanda',
    'Burundi',
  ];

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
  int _step = 0;
  bool _sent = false;
  bool _sending = false;

  List<TextEditingController> get _all => [
    _name,
    _acronym,
    _country,
    _diocese,
    _parish,
    _phone,
    _message,
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _all) {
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
    setState(() => _mine = mine);
  }

  void _go(int step) => setState(() => _step = step);

  void _next() {
    // Only the fields on the current step are on screen, so only they are
    // checked.
    if (!_formKey.currentState!.validate()) return;
    _go(_step + 1);
  }

  Future<void> _send() async {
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
      setState(() => _sent = true);
      await _load();
    } else if (error == 'duplicate') {
      Helpers.showErrorSnackbar(context.tr('crDuplicate'));
    } else {
      Helpers.showErrorSnackbar(context.tr('crFailed'));
    }
  }

  void _another() {
    for (final c in [_name, _acronym, _country, _diocese, _parish, _message]) {
      c.clear();
    }
    setState(() {
      _sent = false;
      _step = 0;
    });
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

  // ---------------------------------------------------------------- build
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
              if (_sent)
                _buildSuccess()
              else ...[
                _buildStepBar(),
                const SizedBox(height: 16),
                Form(
                  key: _formKey,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    switchInCurve: Curves.easeOut,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0.06, 0),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: KeyedSubtree(
                      key: ValueKey(_step),
                      child: _buildStep(),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                _buildNav(),
              ],
              if (_mine.isNotEmpty) ...[
                const SizedBox(height: 20),
                SectionTitle(context.tr('crYourRequests')),
                for (final r in _mine) _buildRequestCard(r),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  /// Three numbered circles joined by a line that fills as you go.
  Widget _buildStepBar() {
    final labels = [
      context.tr('crStepChoir'),
      context.tr('crStepPlace'),
      context.tr('crStepSend'),
    ];
    return SoftCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Row(
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0)
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: 3,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: i <= _step ? AppColors.primary : AppColors.gray200,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            InkWell(
              customBorder: const CircleBorder(),
              // Going back is always allowed; going forward needs Next.
              onTap: i < _step ? () => _go(i) : null,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i <= _step ? AppColors.primary : AppColors.gray100,
                      border: Border.all(
                        color: i <= _step
                            ? AppColors.primary
                            : AppColors.gray300,
                        width: 2,
                      ),
                    ),
                    child: Center(
                      child: i < _step
                          ? const Icon(
                              Icons.check,
                              size: 18,
                              color: Colors.white,
                            )
                          : Text(
                              '${i + 1}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: i <= _step
                                    ? Colors.white
                                    : AppColors.gray500,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: i == _step
                          ? FontWeight.w700
                          : FontWeight.w400,
                      color: i <= _step ? AppColors.gray800 : AppColors.gray500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStep() {
    switch (_step) {
      case 0:
        return _stepChoir();
      case 1:
        return _stepPlace();
      default:
        return _stepSend();
    }
  }

  // Step 1: the choir and its acronym, with a live preview.
  Widget _stepChoir() {
    final suggestion = suggestAcronym(_name.text);
    final typed = normaliseAcronym(_acronym.text);
    final shown = typed.length >= 2
        ? typed
        : (suggestion.isNotEmpty ? suggestion : 'KTB');
    return Column(
      children: [
        FormSection(
          title: context.tr('crAboutChoir'),
          icon: Icons.music_note_outlined,
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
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
              onChanged: (_) => setState(() {}),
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
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.topLeft,
              child: suggestion.isNotEmpty && typed != suggestion
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: ActionChip(
                        avatar: const Icon(Icons.auto_awesome, size: 16),
                        label: Text(
                          '${context.tr('crUseSuggestion')} $suggestion',
                        ),
                        onPressed: () =>
                            setState(() => _acronym.text = suggestion),
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
        // What the choir code and the first member's ID would look like.
        SoftCard(
          margin: const EdgeInsets.only(bottom: 4),
          accent: AppColors.primary,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('crPreviewTitle'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.gray800,
                ),
              ),
              const SizedBox(height: 10),
              _previewRow(context.tr('choirCodeLabel'), choirCode(shown, 1)),
              const SizedBox(height: 6),
              _previewRow(
                context.tr('crPreviewMember'),
                memberIdFor(shown, 1, 1),
              ),
              const SizedBox(height: 8),
              Text(
                context.tr('crPreviewNote'),
                style: const TextStyle(color: AppColors.gray500, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _previewRow(String label, String value) => Row(
    children: [
      Expanded(
        child: Text(label, style: const TextStyle(color: AppColors.gray600)),
      ),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        child: Container(
          key: ValueKey(value),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
              color: AppColors.primary,
            ),
          ),
        ),
      ),
    ],
  );

  // Step 2: where the choir is, with quick picks for the country.
  Widget _stepPlace() {
    return FormSection(
      title: context.tr('crWhere'),
      icon: Icons.place_outlined,
      children: [
        Text(
          context.tr('crWhereHint'),
          style: const TextStyle(color: AppColors.gray500, fontSize: 13),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final c in _countries)
              ChoiceChip(
                label: Text(c),
                selected: _country.text.trim() == c,
                onSelected: (_) => setState(() => _country.text = c),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _country,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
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
    );
  }

  // Step 3: contact details and a summary to check before sending.
  Widget _stepSend() {
    final place = [
      _parish.text,
      _diocese.text,
      _country.text,
    ].where((p) => p.trim().isNotEmpty).join(', ');
    final acronym = normaliseAcronym(_acronym.text);
    return Column(
      children: [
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
        SoftCard(
          margin: const EdgeInsets.only(bottom: 4),
          accent: AppColors.success,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('crReview'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.gray800,
                ),
              ),
              const SizedBox(height: 10),
              _reviewRow(Icons.music_note, _name.text.trim(), () => _go(0)),
              if (acronym.length >= 2)
                _reviewRow(
                  Icons.badge_outlined,
                  '${context.tr('choirAcronymLabel')}: $acronym',
                  () => _go(0),
                ),
              _reviewRow(
                Icons.place_outlined,
                place.isEmpty ? context.tr('crNoPlace') : place,
                () => _go(1),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _reviewRow(IconData icon, String text, VoidCallback onEdit) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        Icon(icon, size: 18, color: AppColors.gray500),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
        TextButton(
          onPressed: onEdit,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 30),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          child: Text(context.tr('crEdit')),
        ),
      ],
    ),
  );

  Widget _buildNav() {
    final last = _step == 2;
    return Row(
      children: [
        if (_step > 0)
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _sending ? null : () => _go(_step - 1),
              icon: const Icon(Icons.arrow_back, size: 18),
              label: Text(context.tr('crBack')),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
          ),
        if (_step > 0) const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: FilledButton.icon(
            onPressed: _sending ? null : (last ? _send : _next),
            icon: _sending
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(last ? Icons.send : Icons.arrow_forward, size: 18),
            label: Text(last ? context.tr('crSend') : context.tr('crNext')),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
        ),
      ],
    );
  }

  // After sending: a check that pops in, and what happens next.
  Widget _buildSuccess() {
    Widget step(int n, String text) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: AppColors.primary.withValues(alpha: 0.12),
            child: Text(
              '$n',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );

    return SoftCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Curves.elasticOut,
            builder: (context, value, child) =>
                Transform.scale(scale: value, child: child),
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 46,
                color: AppColors.success,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            context.tr('crDoneTitle'),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppColors.gray800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _name.text.trim(),
            style: const TextStyle(color: AppColors.gray600),
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              context.tr('crNextHeading'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          step(1, context.tr('crNext1')),
          step(2, context.tr('crNext2')),
          step(3, context.tr('crNext3')),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _another,
                  child: Text(context.tr('crSendAnother')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: Text(context.tr('crDone')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// One sent request, with a tracker: Sent, Reviewed, Registered.
  Widget _buildRequestCard(ChoirRegistrationRequest r) {
    final color = _statusColor(r.status);
    // How far along it is: sent is always done; reviewed once answered;
    // registered only when approved.
    final reviewed = r.status == 'approved' || r.status == 'rejected';
    final registered = r.status == 'approved';

    Widget dot(String label, bool done, {Color? doneColor}) => Expanded(
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done
                  ? (doneColor ?? AppColors.success)
                  : AppColors.gray200,
            ),
            child: done
                ? const Icon(Icons.check, size: 14, color: Colors.white)
                : null,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: done ? AppColors.gray800 : AppColors.gray500,
            ),
          ),
        ],
      ),
    );

    return SoftCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      accent: color,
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
              StatusPill(context.tr('crStatus_${r.status}'), color),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            DateFormat('d MMM yyyy').format(r.createdAt),
            style: const TextStyle(color: AppColors.gray500, fontSize: 12),
          ),
          if (r.status != 'cancelled') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                dot(context.tr('crProgSent'), true),
                dot(
                  context.tr('crProgReview'),
                  reviewed,
                  doneColor: r.status == 'rejected'
                      ? AppColors.error
                      : AppColors.success,
                ),
                dot(context.tr('crProgDone'), registered),
              ],
            ),
          ],
          if (r.status == 'rejected' && r.response.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('${context.tr('crReason')}: ${r.response}'),
            ),
          if (r.status == 'approved')
            Padding(
              padding: const EdgeInsets.only(top: 10),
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
    );
  }
}
