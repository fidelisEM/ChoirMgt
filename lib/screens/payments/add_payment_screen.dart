import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/member_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../controllers/payment_controller.dart';
import '../../models/contribution_model.dart';
import '../../models/models.dart';
import '../../services/contribution_service.dart';
import '../../utils/allocation_rules.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/currency_utils.dart';
import '../../utils/helpers.dart';
import '../../utils/member_summaries.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';
import '../../widgets/search_picker.dart';

/// Records a payment received from a member. Only people who manage payments
/// can use it; the database checks the same.
///
/// A Treasurer of a parish, decania, jimbo or taifa can pick any choir and
/// member in their unit. Opened from a contribution, the form starts filled in
/// for it and the payment is counted towards it as soon as it is saved.
class AddPaymentScreen extends StatefulWidget {
  const AddPaymentScreen({
    super.key,
    this.choirId,
    this.memberId,
    this.forContribution,
  });

  final String? choirId;
  final String? memberId;

  /// When recording from a contribution: the member's obligation the payment
  /// is for.
  final ContributionBalance? forContribution;

  @override
  State<AddPaymentScreen> createState() => _AddPaymentScreenState();
}

class _AddPaymentScreenState extends State<AddPaymentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _referenceController = TextEditingController();
  final _notesController = TextEditingController();

  String? _selectedChoirId;
  String? _selectedMemberId;
  PaymentType _selectedType = PaymentType.monthly;
  PaymentMethod _selectedMethod = PaymentMethod.cash;
  String _selectedCurrency = CurrencyUtils.getDefaultCurrency();
  bool _isLoading = false;
  DateTime _paymentDate = DateTime.now();

  /// One id for this form. If the same form is submitted twice (a double tap,
  /// a retry after a slow connection) the second one returns the first
  /// payment instead of recording another.
  String _requestId = const Uuid().v4();

  /// The description the screen filled in itself, so changing the type can
  /// update it without overwriting what the person typed.
  String _autoDescription = '';

  List<ChoirModel> _choirs = [];
  List<Map<String, dynamic>> _members = [];

  /// The choirs and members of the Treasurer's whole unit (parish, decania,
  /// jimbo or taifa), when they hold such a role; otherwise empty and only
  /// their own choirs are offered. The database enforces the same limits.
  List<ScopeChoir> _scopeChoirs = [];
  List<ScopeMember> _scopeMembers = [];

  @override
  void initState() {
    super.initState();
    _selectedChoirId = widget.choirId;
    _selectedMemberId = widget.memberId;
    final c = widget.forContribution;
    if (c != null) {
      _amountController.text = c.outstanding.round().toString();
      _descriptionController.text = c.title;
      _selectedCurrency = c.currency;
      _selectedType = c.kind == ContributionKind.monthly
          ? PaymentType.monthly
          : PaymentType.special;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (c == null) _applyAutoDescription();
      _loadInitialData();
    });
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    _referenceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  /// "Monthly fee", "Special contribution"... as the description, unless the
  /// person has written their own.
  void _applyAutoDescription() {
    final text = _descriptionController.text.trim();
    if (text.isEmpty || text == _autoDescription) {
      _autoDescription = _getPaymentTypeLabel(_selectedType);
      _descriptionController.text = _autoDescription;
    }
  }

  // ---------------------------------------------------------------- loading

  Future<void> _loadInitialData() async {
    await _loadChoirs();
    await _loadScope();
    if (_selectedChoirId != null) {
      await _loadMembers(_selectedChoirId!);
    }
  }

  Future<void> _loadChoirs() async {
    try {
      final choirController = Provider.of<ChoirController>(
        context,
        listen: false,
      );
      await choirController.loadChoirs();
      if (!mounted) return;
      setState(() {
        _choirs = choirController.choirs;
        // Never guess: a choir is chosen only when one was passed in, or when
        // there is nothing else to choose.
        if (_selectedChoirId == null && _choirs.length == 1) {
          _selectedChoirId = _choirs.first.id;
        }
      });
    } catch (e) {
      if (mounted) {
        Helpers.showErrorSnackbar('${context.tr('payFailedLoadChoirs')}: $e');
      }
    }
  }

  Future<void> _loadScope() async {
    final anchor =
        widget.choirId ??
        Provider.of<ChoirController>(
          context,
          listen: false,
        ).selectedChoir?.id ??
        (_choirs.isNotEmpty ? _choirs.first.id : null);
    if (anchor == null) return;
    final service = ContributionService();
    final levels = await service.scopeLevelsFor(anchor);
    // The widest level they hold decides how far they can record payments.
    if (levels.isEmpty || levels.last == 'choir') return;
    final widest = levels.last;
    final choirs = await service.scopeChoirs(anchor, widest);
    final members = await service.scopeMembers(anchor, widest);
    if (!mounted) return;
    setState(() {
      _scopeChoirs = choirs;
      _scopeMembers = members;
    });
  }

  Future<void> _loadMembers(String choirId) async {
    if (_scopeChoirs.any((c) => c.id == choirId)) {
      setState(() {
        _members = [
          for (final m in _scopeMembers)
            if (m.choirId == choirId)
              {
                'id': m.id,
                'user_id': m.userId,
                'registration_number': m.registrationNumber,
                'users': {'full_name': m.name, 'id': m.userId},
              },
        ];
      });
      return;
    }
    try {
      final memberController = Provider.of<MemberController>(
        context,
        listen: false,
      );
      await memberController.loadChoirMembers(choirId);
      if (!mounted) return;
      setState(() {
        // Only members who are active can be paying; one chosen on purpose
        // (opened from their profile or a contribution) is kept.
        _members = [
          for (final m in memberController.membersWithUserInfo)
            if ((m['status'] ?? 'active') == 'active' ||
                m['id'] == widget.memberId)
              m,
        ];
      });
    } catch (e) {
      if (mounted) {
        Helpers.showErrorSnackbar('${context.tr('payFailedLoadMembers')}: $e');
      }
    }
  }

  List<PickerItem<String>> get _choirItems {
    final seen = <String>{};
    final items = <PickerItem<String>>[];
    for (final c in _scopeChoirs) {
      if (seen.add(c.id)) {
        items.add(PickerItem(value: c.id, title: c.name, subtitle: c.parish));
      }
    }
    for (final c in _choirs) {
      if (seen.add(c.id)) {
        items.add(
          PickerItem(value: c.id, title: c.name, subtitle: c.parish ?? ''),
        );
      }
    }
    items.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    return items;
  }

  List<PickerItem<String>> get _memberItems => [
    for (final m in _members)
      PickerItem(
        value: '${m['id']}',
        title: '${(m['users'] ?? {})['full_name'] ?? m['registration_number']}',
        subtitle: '${m['registration_number'] ?? ''}',
      ),
  ];

  Map<String, dynamic>? get _selectedMember {
    for (final m in _members) {
      if (m['id'] == _selectedMemberId) return m;
    }
    return null;
  }

  String get _selectedMemberName {
    final m = _selectedMember;
    if (m == null) return '';
    final name = (m['users'] ?? {})['full_name'];
    return '${name ?? m['registration_number'] ?? ''}';
  }

  String get _selectedChoirName {
    for (final item in _choirItems) {
      if (item.value == _selectedChoirId) return item.title;
    }
    return '';
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final allowed = context.watch<MyChoirPermissions>().canAnywhere(
      ChoirPermission.managePayments,
    );
    if (!allowed) {
      return Scaffold(
        backgroundColor: Sky.bg,
        appBar: AppBar(
          title: Text(context.tr('recordPayment')),
          backgroundColor: Sky.strong,
          foregroundColor: Colors.white,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(context.tr('payNoAccess'), textAlign: TextAlign.center),
          ),
        ),
      );
    }

    final field = InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Sky.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Sky.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Sky.strong, width: 2),
      ),
    );

    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: Theme.of(
          context,
        ).colorScheme.copyWith(primary: Sky.strong),
        inputDecorationTheme: field,
      ),
      child: Scaffold(
        backgroundColor: Sky.bg,
        appBar: AppBar(
          title: Text(context.tr('recordPayment')),
          backgroundColor: Sky.strong,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: PageColumn(
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SkySection(
                      number: 1,
                      title: context.tr('paySecWho'),
                      child: Column(
                        children: [
                          SearchPickerField<String>(
                            label: context.tr('payChoirLabel'),
                            icon: Icons.music_note,
                            items: _choirItems,
                            value: _selectedChoirId,
                            validator: (v) => v == null || v.isEmpty
                                ? context.tr('payErrChoir')
                                : null,
                            onChanged: (value) {
                              if (!mounted) return;
                              setState(() {
                                _selectedChoirId = value;
                                _selectedMemberId = null;
                              });
                              if (value != null) {
                                WidgetsBinding.instance.addPostFrameCallback(
                                  (_) => _loadMembers(value),
                                );
                              }
                            },
                          ),
                          const SizedBox(height: 14),
                          SearchPickerField<String>(
                            key: ValueKey('member-$_selectedChoirId'),
                            label: context.tr('payMemberLabel'),
                            icon: Icons.person,
                            items: _memberItems,
                            value: _selectedMemberId,
                            validator: (v) => v == null || v.isEmpty
                                ? context.tr('payErrMember')
                                : null,
                            onChanged: (value) {
                              if (mounted) {
                                setState(() => _selectedMemberId = value);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    SkySection(
                      number: 2,
                      title: context.tr('paySecPayment'),
                      child: _paymentFields(),
                    ),
                    SkySection(
                      number: 3,
                      title: context.tr('paySecDetails'),
                      child: _detailFields(),
                    ),
                    if (_isLoading)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Center(
                          child: CircularProgressIndicator(color: Sky.strong),
                        ),
                      )
                    else ...[
                      SkyButton(
                        expand: true,
                        icon: Icons.check_circle_outline,
                        label: context.tr('recordPayment'),
                        onPressed: () => _submit(),
                      ),
                      if (widget.forContribution == null)
                        TextButton(
                          onPressed: () => _submit(another: true),
                          child: Text(context.tr('payRecordAnother')),
                        ),
                    ],
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _paymentFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('payPaymentTypeLabel'),
          style: const TextStyle(fontSize: 12, color: Sky.mute),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in PaymentType.values)
              SkyChip(
                label: _getPaymentTypeLabel(type),
                selected: _selectedType == type,
                onTap: () => setState(() {
                  _selectedType = type;
                  _applyAutoDescription();
                }),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*$')),
                ],
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
                decoration: InputDecoration(
                  labelText: context.tr('amount'),
                  prefixText:
                      '${CurrencyUtils.getCurrencySymbol(_selectedCurrency)} ',
                ),
                validator: (value) {
                  final v = double.tryParse((value ?? '').trim());
                  if ((value ?? '').trim().isEmpty) {
                    return context.tr('payErrAmount');
                  }
                  if (v == null || v <= 0) {
                    return context.tr('payErrAmountInvalid');
                  }
                  return null;
                },
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 110,
              child: DropdownButtonFormField<String>(
                initialValue: _selectedCurrency,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: context.tr('payCurrencyLabel'),
                ),
                items: [
                  for (final currency in CurrencyUtils.getSupportedCurrencies())
                    DropdownMenuItem(
                      value: currency,
                      child: Text(
                        '${CurrencyUtils.getCurrencyFlag(currency)} $currency',
                      ),
                    ),
                ],
                onChanged: (value) {
                  if (mounted && value != null) {
                    setState(() => _selectedCurrency = value);
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          context.tr('payPaymentMethodLabel'),
          style: const TextStyle(fontSize: 12, color: Sky.mute),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final method in PaymentMethod.values)
              SkyChip(
                label: _getPaymentMethodLabel(method),
                selected: _selectedMethod == method,
                onTap: () => setState(() => _selectedMethod = method),
              ),
          ],
        ),
        const SizedBox(height: 16),
        SkyChip(
          label:
              '${context.tr('payPaymentDateLabel')}: ${Helpers.formatDate(_paymentDate)}',
          icon: Icons.event,
          selected: false,
          onTap: _selectPaymentDate,
        ),
      ],
    );
  }

  Widget _detailFields() {
    return Column(
      children: [
        TextFormField(
          controller: _descriptionController,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: context.tr('payPaymentDescriptionLabel'),
          ),
          validator: (v) =>
              (v ?? '').trim().isEmpty ? context.tr('payErrDescription') : null,
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _referenceController,
          decoration: InputDecoration(
            labelText: context.tr('payTransactionReferenceLabel'),
            hintText: context.tr('payMpesaHint'),
          ),
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _notesController,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: context.tr('payAdditionalNotesLabel'),
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------------- save

  Future<void> _selectPaymentDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _paymentDate,
      // Past payments are recorded late as well, so the range is wide.
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 5)),
      lastDate: DateTime.now(),
    );
    if (date != null && mounted) setState(() => _paymentDate = date);
  }

  /// Shows what is about to be recorded and asks to confirm.
  Future<bool> _confirm(double amount) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(context.tr('payConfirmTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              formatMoney(amount, _selectedCurrency),
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: Sky.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(_selectedMemberName),
            Text(
              _selectedChoirName,
              style: const TextStyle(color: Sky.mute, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Text(
              '${_getPaymentMethodLabel(_selectedMethod)} · ${Helpers.formatDate(_paymentDate)}',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.tr('recordPayment')),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _submit({bool another = false}) async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedChoirId == null || _selectedMemberId == null) {
      Helpers.showErrorSnackbar(context.tr('payPleaseSelectChoirAndMember'));
      return;
    }
    final amount = double.parse(_amountController.text.trim());
    if (!await _confirm(amount) || !mounted) return;

    // Resolve translated strings before any async gap so we don't touch
    // BuildContext after an await.
    final authRequiredMessage = context.tr('payAuthenticationRequired');
    final successMessage = context.tr('paySuccessRecorded');
    final failureMessage = context.tr('payFailedRecordPayment');
    final errorPrefix = context.tr('error');
    final allocatedMessage = context.tr('ctRecordedAndAllocated');
    final notAllocatedPrefix = context.tr('ctSavedNotAllocated');
    final keptCurrencyMessage = context.tr('ctKeptCurrency');
    final keptOverpaymentMessage = context.tr('ctKeptOverpayment');
    final duplicateMessage = context.tr('payAlreadyRecorded');

    final paymentController = Provider.of<PaymentController>(
      context,
      listen: false,
    );
    final currentUser = Provider.of<AuthController>(
      context,
      listen: false,
    ).currentUser;
    if (currentUser == null) {
      Helpers.showErrorSnackbar(authRequiredMessage);
      return;
    }

    setState(() => _isLoading = true);
    try {
      // The payment belongs to the member's own account. A member with no
      // login has none, and is not recorded under whoever typed it in.
      final member = _selectedMember;
      final paymentUserId =
          '${member?['user_id'] ?? member?['users']?['id'] ?? ''}';

      // Keep the time of day for today's payments; an earlier day is noon.
      final now = DateTime.now();
      final sameDay =
          _paymentDate.year == now.year &&
          _paymentDate.month == now.month &&
          _paymentDate.day == now.day;
      final when = sameDay
          ? now
          : DateTime(
              _paymentDate.year,
              _paymentDate.month,
              _paymentDate.day,
              12,
            );

      final success = await paymentController.createPayment(
        choirId: _selectedChoirId!,
        memberId: _selectedMemberId!,
        userId: paymentUserId,
        amount: amount,
        type: _selectedType,
        method: _selectedMethod,
        description: _descriptionController.text.trim(),
        reference: _referenceController.text.trim().isNotEmpty
            ? _referenceController.text.trim()
            : null,
        receivedBy: currentUser.fullName.trim().isNotEmpty
            ? currentUser.fullName.trim()
            : currentUser.email,
        currency: _selectedCurrency,
        memberName: _selectedMemberName,
        paymentDate: when,
        notes: _notesController.text.trim(),
        requestId: _requestId,
        intendedAssignmentId: widget.forContribution?.assignmentId,
      );

      if (!success) {
        Helpers.showErrorSnackbar(failureMessage);
        return;
      }

      // Recorded from a contribution: count it towards that contribution
      // straight away (only as much as is still owed, and only in the same
      // currency; the database checks both).
      final c = widget.forContribution;
      String? allocationNote;
      if (c != null && !paymentController.lastWasDuplicate) {
        // Count what is still owed, in the contribution's own currency. The
        // rest (an overpayment, or a payment in another currency) is kept as
        // unallocated and listed for review; nothing is discarded or
        // converted.
        final plan = planAllocation(
          paymentAmount: amount,
          paymentCurrency: _selectedCurrency,
          outstanding: c.outstanding,
          obligationCurrency: c.currency,
        );
        final id = paymentController.lastCreatedPaymentId;
        if (id != null && plan.allocate > 0) {
          final error = await ContributionService().allocate(
            paymentId: id,
            assignmentId: c.assignmentId,
            amount: plan.allocate,
          );
          if (error != null) allocationNote = '$notAllocatedPrefix $error';
        }
        if (allocationNote == null && plan.needsReview) {
          allocationNote = plan.currencyMismatch
              ? keptCurrencyMessage
              : '$keptOverpaymentMessage ${formatMoney(plan.unallocated, _selectedCurrency)}';
        }
      }
      final wasDuplicate = paymentController.lastWasDuplicate;

      if (another && c == null) {
        // Stay for the next one: same choir, same date, same method.
        if (!mounted) return;
        setState(() {
          _selectedMemberId = null;
          _amountController.clear();
          _referenceController.clear();
          _notesController.clear();
          _descriptionController.text = _autoDescription;
          _requestId = const Uuid().v4();
        });
        Helpers.showSuccessSnackbar(
          wasDuplicate ? duplicateMessage : successMessage,
        );
        return;
      }

      // Pop first: Get.back() right after a snackbar pops the snackbar route
      // instead of this page, leaving the form open.
      Get.back(result: true);
      if (wasDuplicate) {
        Helpers.showSuccessSnackbar(duplicateMessage);
      } else if (allocationNote != null) {
        Helpers.showErrorSnackbar(allocationNote);
      } else {
        Helpers.showSuccessSnackbar(
          c == null ? successMessage : allocatedMessage,
        );
      }
    } catch (e) {
      Helpers.showErrorSnackbar('$errorPrefix: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _getPaymentTypeLabel(PaymentType type) {
    switch (type) {
      case PaymentType.registration:
        return context.tr('payRegistrationFee');
      case PaymentType.monthly:
        return context.tr('payMonthlyFee');
      case PaymentType.quarterly:
        return context.tr('payQuarterlyFee');
      case PaymentType.annual:
        return context.tr('payAnnualFee');
      case PaymentType.special:
        return context.tr('paySpecialFee');
      case PaymentType.other:
        return context.tr('payOther');
    }
  }

  String _getPaymentMethodLabel(PaymentMethod method) {
    switch (method) {
      case PaymentMethod.cash:
        return context.tr('payCash');
      case PaymentMethod.bankTransfer:
        return context.tr('payBankTransfer');
      case PaymentMethod.mobilePayment:
        return context.tr('payMobilePayment');
      case PaymentMethod.other:
        return context.tr('payOther');
    }
  }
}
