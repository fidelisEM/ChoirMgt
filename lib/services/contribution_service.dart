import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/paged_query.dart';
import '../models/waiver_model.dart';
import '../models/contribution_schedule_model.dart';
import '../models/reminder_status.dart';
import '../models/contribution_model.dart';

/// A payment that still has money not yet allocated to any contribution.
class PaymentWithRoom {
  const PaymentWithRoom({
    required this.id,
    required this.amount,
    required this.remaining,
    required this.currency,
    required this.date,
    required this.description,
  });

  final String id;
  final double amount;
  final double remaining;
  final String currency;
  final DateTime? date;
  final String description;
}

/// A choir inside a Treasurer's unit, as listed when collecting from choirs.
class ScopeChoir {
  const ScopeChoir({
    required this.id,
    required this.name,
    required this.parish,
    required this.decania,
    required this.memberCount,
    this.diocese = '',
    this.country = '',
  });

  final String id;
  final String name;
  final String diocese;
  final String country;
  final String parish;
  final String decania;
  final int memberCount;
}

/// A member inside a Treasurer's unit, as listed when collecting from members.
class ScopeMember {
  const ScopeMember({
    required this.id,
    required this.choirId,
    required this.choirName,
    required this.name,
    required this.registrationNumber,
    required this.role,
    required this.voicePart,
    this.userId = '',
  });

  final String userId;
  final String id;
  final String choirId;
  final String choirName;
  final String name;
  final String registrationNumber;
  final String role;
  final String? voicePart;
}

/// One line of a contribution's payment history: a payment, how much of it
/// counted towards this contribution, and any part that was kept unallocated.
class PaymentHistoryLine {
  const PaymentHistoryLine({
    required this.paymentId,
    this.allocationId,
    required this.payer,
    required this.isChoir,
    required this.counted,
    required this.countedCurrency,
    required this.paymentAmount,
    required this.paymentCurrency,
    required this.date,
    required this.method,
    required this.reference,
    required this.reversed,
    this.reversalReason = '',
    this.unallocated = 0,
    this.assignmentId = '',
    this.payerId = '',
  });

  /// The obligation this counted towards, and who paid (member or choir id).
  final String assignmentId;
  final String payerId;

  final String paymentId;

  /// Null for a payment that has nothing counted yet (kept for review).
  final String? allocationId;

  /// The member's or the choir's name.
  final String payer;
  final bool isChoir;

  /// How much counted towards this contribution, in its currency.
  final double counted;
  final String countedCurrency;

  /// The whole payment, in the currency it was paid in.
  final double paymentAmount;
  final String paymentCurrency;
  final DateTime? date;
  final String method;
  final String reference;

  /// The payment was reversed, so none of it counts.
  final bool reversed;
  final String reversalReason;

  /// Money from this payment that counts towards nothing (for review).
  final double unallocated;
}

/// A payment, from a member or a choir, with money that counts towards
/// nothing, waiting for someone to allocate it or say it was reviewed.
class ReviewItem {
  const ReviewItem({
    required this.paymentId,
    required this.isChoir,
    required this.payer,
    required this.amount,
    required this.currency,
    required this.unallocated,
    required this.contribution,
    required this.contributionCurrency,
    required this.reason,
    required this.memberId,
    required this.choirId,
  });

  final String paymentId;
  final bool isChoir;
  final String payer;
  final double amount;
  final String currency;
  final double unallocated;
  final String contribution;
  final String contributionCurrency;

  /// 'overpayment' or 'currency'.
  final String reason;
  final String memberId;
  final String choirId;
}

/// Contributions, who owes what, and how payments are allocated (migration 045).
/// The existing payments are only read here, never changed.
class ContributionService {
  SupabaseClient get _supabase => Supabase.instance.client;

  Future<List<Contribution>> contributions(String choirId) async {
    try {
      final rows = await _supabase
          .from('contributions')
          .select()
          .eq('choir_id', choirId)
          .order('due_date', ascending: false);
      return rows.map<Contribution>(Contribution.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load contributions: $e');
      return [];
    }
  }

  /// Every member's position on every contribution of the choir. Null when it
  /// could not be loaded, so the screen can say so instead of showing zeros.
  Future<List<ContributionBalance>?> choirBalances(String choirId) async {
    try {
      final rows = await fetchAllRows(
        (from, to) => _supabase
            .from('contribution_balances')
            .select()
            .eq('choir_id', choirId)
            .order('assignment_id')
            .range(from, to),
      );
      return rows
          .map<ContributionBalance>(ContributionBalance.fromJson)
          .toList();
    } catch (e) {
      debugPrint('Could not load contribution balances: $e');
      return null;
    }
  }

  Future<List<ContributionBalance>?> memberBalances(String memberId) async {
    try {
      final rows = await _supabase
          .from('contribution_balances')
          .select()
          .eq('member_id', memberId);
      return rows
          .map<ContributionBalance>(ContributionBalance.fromJson)
          .toList();
    } catch (e) {
      debugPrint('Could not load the member\'s contributions: $e');
      return null;
    }
  }

  /// The levels the signed-in person may collect at around [anchorChoir]: the
  /// choir itself and any wider unit they are the Treasurer of.
  Future<List<String>> scopeLevelsFor(String anchorChoir) async {
    try {
      final result = await _supabase.rpc(
        'scope_levels_for',
        params: {'p_anchor': anchorChoir},
      );
      return [for (final l in (result as List)) l as String];
    } catch (e) {
      debugPrint('Could not load the collecting levels: $e');
      return [];
    }
  }

  Future<List<ScopeChoir>> scopeChoirs(String anchorChoir, String level) async {
    try {
      final rows = await fetchAllRows(
        (from, to) => _supabase
            .rpc(
              'scope_choirs',
              params: {'p_anchor': anchorChoir, 'p_level': level},
            )
            .order('name')
            .order('id')
            .range(from, to),
      );
      return [
        for (final r in rows)
          ScopeChoir(
            id: r['id'] as String,
            name: '${r['name'] ?? ''}',
            parish: '${r['parish'] ?? ''}',
            decania: '${r['decania'] ?? ''}',
            diocese: '${r['diocese'] ?? ''}',
            country: '${r['country'] ?? ''}',
            memberCount: ((r['member_count'] ?? 0) as num).toInt(),
          ),
      ];
    } catch (e) {
      debugPrint('Could not load the choirs of the unit: $e');
      return [];
    }
  }

  /// Choirs left out of the unit, with their stored place names. Only a global
  /// admin can ask; anyone else gets an empty list.
  Future<List<ScopeChoir>> scopeExcluded(
    String anchorChoir,
    String level,
  ) async {
    try {
      final rows = await _supabase.rpc(
        'scope_excluded_choirs',
        params: {'p_anchor': anchorChoir, 'p_level': level},
      );
      return [
        for (final r in (rows as List))
          ScopeChoir(
            id: r['id'] as String,
            name: '${r['name'] ?? ''}',
            parish: '${r['parish'] ?? ''}',
            decania: '${r['decania'] ?? ''}',
            diocese: '${r['diocese'] ?? ''}',
            country: '${r['country'] ?? ''}',
            memberCount: 0,
          ),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<List<ScopeMember>> scopeMembers(
    String anchorChoir,
    String level,
  ) async {
    try {
      final rows = await fetchAllRows(
        (from, to) => _supabase
            .rpc(
              'scope_members',
              params: {'p_anchor': anchorChoir, 'p_level': level},
            )
            .order('choir_name')
            .order('full_name')
            .order('member_id')
            .range(from, to),
      );
      return [
        for (final r in rows)
          ScopeMember(
            id: r['member_id'] as String,
            choirId: r['choir_id'] as String,
            choirName: '${r['choir_name'] ?? ''}',
            name: '${r['full_name'] ?? ''}',
            registrationNumber: '${r['registration_number'] ?? ''}',
            role: '${r['role'] ?? 'choir'}',
            voicePart: r['voice_part'] as String?,
            userId: '${r['user_id'] ?? ''}',
          ),
      ];
    } catch (e) {
      debugPrint('Could not load the members of the unit: $e');
      return [];
    }
  }

  /// Creates a contribution. [scopeLevel] is the level collecting, [anchorChoir]
  /// the choir the Treasurer acts from, and [amountById] says who owes how much
  /// (member ids, or choir ids when [target] is choirs). Returns an error
  /// message to show, or null when it worked.
  Future<String?> create({
    required String anchorChoir,
    required String scopeLevel,
    required ContributionTarget target,
    required ContributionKind kind,
    required String title,
    required String description,
    DateTime? period,
    DateTime? dueDate,
    required String currency,
    double? defaultAmount,
    required Map<String, double> amountById,
  }) async {
    final key = target == ContributionTarget.choirs ? 'choir_id' : 'member_id';
    try {
      await _supabase.rpc(
        'create_contribution',
        params: {
          'p_choir': anchorChoir,
          'p_scope': scopeLevel,
          'p_target': target.name,
          'p_kind': kind.name,
          'p_title': title,
          'p_description': description,
          'p_period': period == null ? null : _day(period),
          'p_due': dueDate == null ? null : _day(dueDate),
          'p_currency': currency,
          'p_default': defaultAmount,
          'p_assignments': [
            for (final e in amountById.entries) {key: e.key, 'amount': e.value},
          ],
        },
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  Future<String?> addAssignees(
    Contribution contribution,
    Map<String, double> amountById,
  ) async {
    final key = contribution.target == ContributionTarget.choirs
        ? 'choir_id'
        : 'member_id';
    try {
      await _supabase.rpc(
        'add_contribution_assignees',
        params: {
          'p_contribution': contribution.id,
          'p_assignments': [
            for (final e in amountById.entries) {key: e.key, 'amount': e.value},
          ],
        },
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  /// Contributions for the choir's own view: the ones this choir's Treasurer
  /// created, and any wider unit's contribution that its members or the choir
  /// itself owe.
  Future<List<Contribution>> contributionsForChoir(String choirId) async {
    try {
      final ids = <String>{};
      final own = await _supabase
          .from('contributions')
          .select()
          .eq('choir_id', choirId)
          .eq('scope_level', 'choir');
      final members = await fetchAllRows(
        (from, to) => _supabase
            .from('contribution_balances')
            .select('contribution_id, assignment_id')
            .eq('choir_id', choirId)
            .order('assignment_id')
            .range(from, to),
      );
      final choirs = await fetchAllRows(
        (from, to) => _supabase
            .from('choir_contribution_balances')
            .select('contribution_id, assignment_id')
            .eq('choir_id', choirId)
            .order('assignment_id')
            .range(from, to),
      );
      for (final r in [...members, ...choirs]) {
        ids.add(r['contribution_id'] as String);
      }
      final others = ids.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await _supabase
                  .from('contributions')
                  .select()
                  .inFilter('id', ids.toList()),
            );
      final byId = {
        for (final r in [...own, ...others]) r['id'] as String: r,
      };
      final list = byId.values.map(Contribution.fromJson).toList()
        ..sort(
          (a, b) =>
              (b.dueDate ?? b.createdAt).compareTo(a.dueDate ?? a.createdAt),
        );
      return list;
    } catch (e) {
      debugPrint('Could not load contributions: $e');
      return [];
    }
  }

  /// Contributions collected at [level] by the unit the [choirIds] make up.
  Future<List<Contribution>> contributionsForUnit(
    String level,
    List<String> choirIds,
  ) async {
    if (choirIds.isEmpty) return [];
    try {
      final rows = await _supabase
          .from('contributions')
          .select()
          .eq('scope_level', level)
          .inFilter('choir_id', choirIds)
          .order('due_date', ascending: false);
      return rows.map<Contribution>(Contribution.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load contributions: $e');
      return [];
    }
  }

  /// Members' positions on the given contributions; null when not loadable.
  Future<List<ContributionBalance>?> balancesFor(
    List<String> contributionIds,
  ) async {
    if (contributionIds.isEmpty) return [];
    try {
      final rows = await fetchAllRows(
        (from, to) => _supabase
            .from('contribution_balances')
            .select()
            .inFilter('contribution_id', contributionIds)
            .order('assignment_id')
            .range(from, to),
      );
      return rows
          .map<ContributionBalance>(ContributionBalance.fromJson)
          .toList();
    } catch (e) {
      debugPrint('Could not load contribution balances: $e');
      return null;
    }
  }

  /// What choirs owe on the given contributions; null when not loadable.
  Future<List<ChoirContributionBalance>?> choirBalancesFor(
    List<String> contributionIds,
  ) async {
    if (contributionIds.isEmpty) return [];
    try {
      final rows = await fetchAllRows(
        (from, to) => _supabase
            .from('choir_contribution_balances')
            .select()
            .inFilter('contribution_id', contributionIds)
            .order('assignment_id')
            .range(from, to),
      );
      return rows
          .map<ChoirContributionBalance>(ChoirContributionBalance.fromJson)
          .toList();
    } catch (e) {
      debugPrint('Could not load what choirs owe: $e');
      return null;
    }
  }

  /// What one choir owes upward, across every contribution asked of it.
  Future<List<ChoirContributionBalance>?> choirOwes(String choirId) async {
    try {
      final rows = await fetchAllRows(
        (from, to) => _supabase
            .from('choir_contribution_balances')
            .select()
            .eq('choir_id', choirId)
            .order('assignment_id')
            .range(from, to),
      );
      return rows
          .map<ChoirContributionBalance>(ChoirContributionBalance.fromJson)
          .toList();
    } catch (e) {
      debugPrint('Could not load what the choir owes: $e');
      return null;
    }
  }

  /// Records money a choir paid. Whatever the obligation still allows, in the
  /// same currency, is counted at once; the rest is kept for review. [requestId]
  /// makes a second submission of the same form return the first payment.
  /// Returns an error message or null.
  Future<String?> recordChoirPayment({
    required String assignmentId,
    required double amount,
    required String method,
    String? reference,
    DateTime? paidOn,
    String? notes,
    String? requestId,
    String? currency,
  }) async {
    try {
      await _supabase.rpc(
        'record_choir_contribution_payment',
        params: {
          'p_assignment': assignmentId,
          'p_amount': amount,
          'p_method': method,
          'p_reference': reference,
          'p_paid_on': paidOn == null ? null : _day(paidOn),
          'p_notes': notes,
          'p_request_id': requestId,
          'p_currency': currency,
        },
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  /// Reverses a choir's payment; none of it counts afterwards. A reason is
  /// required and is recorded in the audit trail.
  Future<String?> voidChoirPayment(String paymentId, String reason) => _call(
    'void_choir_contribution_payment',
    {'p_payment': paymentId, 'p_reason': reason},
  );

  Future<String?> correctChoirPayment({
    required String paymentId,
    required double amount,
    String? method,
    String? reference,
    DateTime? paidOn,
    String? notes,
    required String reason,
  }) => _call('correct_choir_payment', {
    'p_payment': paymentId,
    'p_amount': amount,
    'p_method': method,
    'p_reference': reference,
    'p_paid_on': paidOn == null ? null : _day(paidOn),
    'p_notes': notes,
    'p_reason': reason,
  });

  /// Counts part of a choir's payment towards one of its obligations. For
  /// another currency, [paymentAmount] says how much of the payment is used.
  Future<String?> allocateChoirPayment({
    required String paymentId,
    required String assignmentId,
    required double amount,
    required double paymentAmount,
  }) => _call('allocate_choir_payment', {
    'p_payment': paymentId,
    'p_assignment': assignmentId,
    'p_amount': amount,
    'p_payment_amount': paymentAmount,
  });

  Future<String?> unallocateChoirPayment(String allocationId, String reason) =>
      _call('unallocate_choir_payment', {
        'p_allocation': allocationId,
        'p_reason': reason,
      });

  Future<String?> reallocateChoirPayment({
    required String allocationId,
    required String toAssignment,
    required double amount,
    required double paymentAmount,
    required String reason,
  }) => _call('reallocate_choir_payment', {
    'p_allocation': allocationId,
    'p_to_assignment': toAssignment,
    'p_amount': amount,
    'p_payment_amount': paymentAmount,
    'p_reason': reason,
  });

  Future<String?> resolveChoirReview(String paymentId, String note) => _call(
    'resolve_choir_payment_review',
    {'p_payment': paymentId, 'p_note': note},
  );

  /// Runs a database function that returns nothing; an error message or null.
  Future<String?> _call(String function, Map<String, dynamic> params) async {
    try {
      await _supabase.rpc(function, params: params);
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  /// Cancelling keeps the record and the payments; it just stops counting.
  Future<bool> setActive(String contributionId, bool active) async {
    try {
      final rows = await _supabase
          .from('contributions')
          .update({'status': active ? 'active' : 'cancelled'})
          .eq('id', contributionId)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not change the contribution: $e');
      return false;
    }
  }

  /// Changes what one member owes. The database refuses to go below what has
  /// already been paid.
  Future<String?> setAmountDue(String assignmentId, double amount) async {
    try {
      final rows = await _supabase
          .from('contribution_assignments')
          .update({'amount_due': amount})
          .eq('id', assignmentId)
          .select('id');
      return rows.isEmpty ? 'Not allowed' : null;
    } catch (e) {
      return _message(e);
    }
  }

  /// Counts [amount] of a payment towards a contribution. When the payment is
  /// in another currency, [paymentAmount] says how much of the payment is used
  /// (nothing is converted unless the person says so). Returns an error
  /// message, or null when it worked.
  Future<String?> allocate({
    required String paymentId,
    required String assignmentId,
    required double amount,
    double? paymentAmount,
  }) async {
    try {
      await _supabase.from('payment_allocations').insert({
        'payment_id': paymentId,
        'assignment_id': assignmentId,
        'amount': amount,
        if (paymentAmount != null) 'payment_amount': paymentAmount,
        // Filled in by the database; the policy needs a value to check.
        'choir_id': (await _choirOfAssignment(assignmentId)),
      });
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  /// Takes an allocation back (the money returns to the payment, unallocated).
  /// A reason is required and recorded.
  Future<String?> removeAllocation(String allocationId, String reason) => _call(
    'unallocate_payment',
    {'p_allocation': allocationId, 'p_reason': reason},
  );

  Future<String?> reallocate({
    required String allocationId,
    required String toAssignment,
    required double amount,
    required double paymentAmount,
    required String reason,
  }) => _call('reallocate_payment', {
    'p_allocation': allocationId,
    'p_to_assignment': toAssignment,
    'p_amount': amount,
    'p_payment_amount': paymentAmount,
    'p_reason': reason,
  });

  /// Reverses a member's payment; none of it counts afterwards.
  Future<String?> reversePayment(String paymentId, String reason) =>
      _call('reverse_payment', {'p_payment': paymentId, 'p_reason': reason});

  Future<String?> correctPayment({
    required String paymentId,
    required double amount,
    String? method,
    String? reference,
    DateTime? paidOn,
    String? notes,
    required String reason,
  }) => _call('correct_payment', {
    'p_payment': paymentId,
    'p_amount': amount,
    'p_method': method,
    'p_reference': reference,
    'p_paid_on': paidOn?.toUtc().toIso8601String(),
    'p_notes': notes,
    'p_reason': reason,
  });

  Future<String?> resolveReview(String paymentId, String note) =>
      _call('resolve_payment_review', {'p_payment': paymentId, 'p_note': note});

  /// The member's completed payments that still have money not allocated to
  /// anything, in any currency (a different currency is handled by allocating
  /// explicitly, never silently).
  Future<List<PaymentWithRoom>> paymentsWithRoom(
    String memberId, {
    String? currency,
  }) async {
    try {
      var query = _supabase
          .from('payments')
          .select('id, amount, currency, payment_date, description')
          .eq('member_id', memberId)
          .eq('status', 'completed');
      if (currency != null) query = query.eq('currency', currency);
      final payments = await query.order('payment_date', ascending: false);
      if (payments.isEmpty) return [];
      final ids = [for (final p in payments) p['id'] as String];
      final used = await _supabase
          .from('payment_allocations')
          .select('payment_id, amount, payment_amount')
          .inFilter('payment_id', ids);
      final usedBy = <String, double>{};
      for (final u in used) {
        final id = u['payment_id'] as String;
        final taken = ((u['payment_amount'] ?? u['amount'] ?? 0) as num)
            .toDouble();
        usedBy[id] = (usedBy[id] ?? 0) + taken;
      }
      return [
        for (final p in payments)
          if (((p['amount'] ?? 0) as num).toDouble() - (usedBy[p['id']] ?? 0) >
              0)
            PaymentWithRoom(
              id: p['id'] as String,
              amount: ((p['amount'] ?? 0) as num).toDouble(),
              remaining:
                  ((p['amount'] ?? 0) as num).toDouble() -
                  (usedBy[p['id']] ?? 0),
              currency: (p['currency'] ?? 'TZS') as String,
              date: DateTime.tryParse('${p['payment_date'] ?? ''}')?.toLocal(),
              description: '${p['description'] ?? ''}',
            ),
      ];
    } catch (e) {
      debugPrint('Could not load the member\'s payments: $e');
      return [];
    }
  }

  /// A choir's completed payments with money not allocated to anything.
  Future<List<PaymentWithRoom>> choirPaymentsWithRoom(String choirId) async {
    try {
      final payments = await _supabase
          .from('choir_contribution_payments')
          .select('id, amount, currency, paid_on, reference')
          .eq('choir_id', choirId)
          .eq('status', 'completed')
          .order('paid_on', ascending: false);
      if (payments.isEmpty) return [];
      final ids = [for (final p in payments) p['id'] as String];
      final used = await _supabase
          .from('choir_payment_allocations')
          .select('payment_id, payment_amount')
          .inFilter('payment_id', ids);
      final usedBy = <String, double>{};
      for (final u in used) {
        final id = u['payment_id'] as String;
        usedBy[id] =
            (usedBy[id] ?? 0) + ((u['payment_amount'] ?? 0) as num).toDouble();
      }
      return [
        for (final p in payments)
          if (((p['amount'] ?? 0) as num).toDouble() - (usedBy[p['id']] ?? 0) >
              0)
            PaymentWithRoom(
              id: p['id'] as String,
              amount: ((p['amount'] ?? 0) as num).toDouble(),
              remaining:
                  ((p['amount'] ?? 0) as num).toDouble() -
                  (usedBy[p['id']] ?? 0),
              currency: (p['currency'] ?? 'TZS') as String,
              date: DateTime.tryParse('${p['paid_on'] ?? ''}')?.toLocal(),
              description: '${p['reference'] ?? ''}',
            ),
      ];
    } catch (e) {
      debugPrint('Could not load the choir payments: $e');
      return [];
    }
  }

  /// Every payment that counted towards this contribution, and the ones
  /// recorded for it that are waiting for review, newest first. Member and
  /// choir payments are never mixed: a contribution is asked of one or the
  /// other.
  Future<List<PaymentHistoryLine>> historyFor(
    Contribution contribution,
    Map<String, String> memberNames,
  ) async {
    try {
      final lines = <PaymentHistoryLine>[];
      if (contribution.target == ContributionTarget.choirs) {
        final rows = await fetchAllRows(
          (from, to) => _supabase
              .from('choir_payment_allocations')
              .select(
                'id, amount, payment_amount, created_at, payment_id, assignment_id, choir_id, '
                'choir_contribution_payments(id, amount, currency, paid_on, method, reference, status, reversal_reason, choirs(name)), '
                'contribution_choir_assignments!inner(contribution_id)',
              )
              .eq(
                'contribution_choir_assignments.contribution_id',
                contribution.id,
              )
              .order('id')
              .range(from, to),
        );
        for (final r in rows) {
          final p = (r['choir_contribution_payments'] as Map?) ?? {};
          lines.add(
            PaymentHistoryLine(
              paymentId: '${r['payment_id']}',
              allocationId: r['id'] as String,
              assignmentId: '${r['assignment_id']}',
              payerId: '${r['choir_id']}',
              payer: '${(p['choirs'] as Map?)?['name'] ?? ''}',
              isChoir: true,
              counted: ((r['amount'] ?? 0) as num).toDouble(),
              countedCurrency: contribution.currency,
              paymentAmount: ((p['amount'] ?? 0) as num).toDouble(),
              paymentCurrency: '${p['currency'] ?? contribution.currency}',
              date: DateTime.tryParse('${p['paid_on'] ?? ''}'),
              method: '${p['method'] ?? ''}',
              reference: '${p['reference'] ?? ''}',
              reversed: p['status'] == 'voided',
              reversalReason: '${p['reversal_reason'] ?? ''}',
            ),
          );
        }
      } else {
        final rows = await fetchAllRows(
          (from, to) => _supabase
              .from('payment_allocations')
              .select(
                'id, amount, payment_amount, created_at, payment_id, assignment_id, '
                'payments(id, amount, currency, payment_date, method, reference, status, reversal_reason), '
                'contribution_assignments!inner(member_id, contribution_id)',
              )
              .eq('contribution_assignments.contribution_id', contribution.id)
              .order('id')
              .range(from, to),
        );
        for (final r in rows) {
          final p = (r['payments'] as Map?) ?? {};
          final memberId =
              '${(r['contribution_assignments'] as Map?)?['member_id']}';
          lines.add(
            PaymentHistoryLine(
              paymentId: '${r['payment_id']}',
              allocationId: r['id'] as String,
              assignmentId: '${r['assignment_id']}',
              payerId: memberId,
              payer: memberNames[memberId] ?? '-',
              isChoir: false,
              counted: ((r['amount'] ?? 0) as num).toDouble(),
              countedCurrency: contribution.currency,
              paymentAmount: ((p['amount'] ?? 0) as num).toDouble(),
              paymentCurrency: '${p['currency'] ?? contribution.currency}',
              date: DateTime.tryParse('${p['payment_date'] ?? ''}')?.toLocal(),
              method: '${p['method'] ?? ''}',
              reference: '${p['reference'] ?? ''}',
              reversed: p['status'] == 'refunded',
              reversalReason: '${p['reversal_reason'] ?? ''}',
            ),
          );
        }
      }
      for (final item in await reviewItems(
        contributionId: contribution.id,
        memberNames: memberNames,
      )) {
        lines.add(
          PaymentHistoryLine(
            paymentId: item.paymentId,
            payerId: item.isChoir ? item.choirId : item.memberId,
            payer: item.payer,
            isChoir: item.isChoir,
            counted: 0,
            countedCurrency: contribution.currency,
            paymentAmount: item.amount,
            paymentCurrency: item.currency,
            date: null,
            method: '',
            reference: '',
            reversed: false,
            unallocated: item.unallocated,
          ),
        );
      }
      lines.sort(
        (a, b) =>
            (b.date ?? DateTime(1970)).compareTo(a.date ?? DateTime(1970)),
      );
      return lines;
    } catch (e) {
      debugPrint('Could not load the payment history: $e');
      return [];
    }
  }

  /// Payments that have money counted towards nothing: an overpayment, or a
  /// payment in another currency. For one contribution, or for everything the
  /// person may see.
  Future<List<ReviewItem>> reviewItems({
    String? contributionId,
    Map<String, String> memberNames = const {},
  }) async {
    try {
      final out = <ReviewItem>[];
      final members = await _supabase.from('payments_needing_review').select();
      final choirs = await _supabase
          .from('choir_payments_needing_review')
          .select();

      // Which obligations belong to the contribution asked about.
      Set<String>? assignmentIds;
      if (contributionId != null) {
        final a = await _supabase
            .from('contribution_assignments')
            .select('id')
            .eq('contribution_id', contributionId);
        final b = await _supabase
            .from('contribution_choir_assignments')
            .select('id')
            .eq('contribution_id', contributionId);
        assignmentIds = {
          for (final r in [...a, ...b]) r['id'] as String,
        };
      }

      final names = <String, String>{...memberNames};
      final missing = [
        for (final r in members)
          if ('${r['member_id']}'.isNotEmpty &&
              !names.containsKey('${r['member_id']}'))
            '${r['member_id']}',
      ];
      if (missing.isNotEmpty) {
        final rows = await _supabase
            .from('choir_members')
            .select('id, registration_number, users(full_name)')
            .inFilter('id', missing);
        for (final r in rows) {
          final n = (r['users'] as Map?)?['full_name'] as String?;
          names['${r['id']}'] = (n == null || n.isEmpty)
              ? '${r['registration_number'] ?? ''}'
              : n;
        }
      }

      for (final r in members) {
        if (assignmentIds != null &&
            !assignmentIds.contains('${r['intended_assignment_id']}')) {
          continue;
        }
        out.add(
          ReviewItem(
            paymentId: '${r['payment_id']}',
            isChoir: false,
            payer: names['${r['member_id']}'] ?? '-',
            amount: ((r['amount'] ?? 0) as num).toDouble(),
            currency: '${r['currency'] ?? 'TZS'}',
            unallocated: ((r['unallocated'] ?? 0) as num).toDouble(),
            contribution: '${r['contribution_title'] ?? ''}',
            contributionCurrency: '${r['contribution_currency'] ?? 'TZS'}',
            reason: '${r['reason']}',
            memberId: '${r['member_id']}',
            choirId: '${r['choir_id']}',
          ),
        );
      }
      for (final r in choirs) {
        if (assignmentIds != null &&
            !assignmentIds.contains('${r['intended_assignment_id']}')) {
          continue;
        }
        out.add(
          ReviewItem(
            paymentId: '${r['payment_id']}',
            isChoir: true,
            payer: '${r['choir_name'] ?? ''}',
            amount: ((r['amount'] ?? 0) as num).toDouble(),
            currency: '${r['currency'] ?? 'TZS'}',
            unallocated: ((r['unallocated'] ?? 0) as num).toDouble(),
            contribution: '${r['contribution_title'] ?? ''}',
            contributionCurrency: '${r['contribution_currency'] ?? 'TZS'}',
            reason: '${r['reason']}',
            memberId: '',
            choirId: '${r['choir_id']}',
          ),
        );
      }
      return out;
    } catch (e) {
      debugPrint('Could not load the payments for review: $e');
      return [];
    }
  }

  /// How much of each payment (by id) has been allocated so far.
  Future<Map<String, double>> allocatedByPayment(
    List<String> paymentIds,
  ) async {
    if (paymentIds.isEmpty) return {};
    try {
      final rows = await _supabase
          .from('payment_allocations')
          .select('payment_id, amount, payment_amount')
          .inFilter('payment_id', paymentIds);
      final result = <String, double>{};
      for (final r in rows) {
        final id = r['payment_id'] as String;
        result[id] =
            (result[id] ?? 0) +
            ((r['payment_amount'] ?? r['amount'] ?? 0) as num).toDouble();
      }
      return result;
    } catch (e) {
      debugPrint('Could not load allocations: $e');
      return {};
    }
  }

  /// Sends a reminder to everyone who still owes. Returns how many were told,
  /// or an error message.
  Future<({int? sent, String? error})> sendReminders(
    String contributionId,
  ) async {
    try {
      final n = await _supabase.rpc(
        'send_contribution_reminders',
        params: {'p_contribution': contributionId},
      );
      return (sent: (n as num?)?.toInt() ?? 0, error: null);
    } catch (e) {
      return (sent: null, error: _message(e));
    }
  }

  /// What members of a choir still owe on active contributions, by currency.
  Future<Map<String, double>> outstandingByCurrency(String choirId) async {
    try {
      final rows = await _supabase
          .from('contribution_balances')
          .select('due, paid, currency, contribution_status')
          .eq('choir_id', choirId);
      final out = <String, double>{};
      for (final r in rows) {
        if (r['contribution_status'] != 'active') continue;
        final left = ((r['due'] ?? 0) as num) - ((r['paid'] ?? 0) as num);
        if (left > 0) {
          final c = '${r['currency'] ?? 'TZS'}';
          out[c] = (out[c] ?? 0) + left.toDouble();
        }
      }
      return out;
    } catch (e) {
      debugPrint('Could not work out what is owed: $e');
      return {};
    }
  }

  /// What members of a choir were asked for, paid, and still owe on active
  /// contributions, by currency. The same computation [outstandingByCurrency]
  /// uses, with the asked and paid totals kept too (for a collection rate);
  /// the Reports module uses this instead of the old stored
  /// `choir_members.outstanding_fees`/`total_paid` columns, which have no
  /// currency of their own and go stale as soon as a payment is reversed or
  /// reallocated.
  Future<Map<String, ({double due, double paid, double outstanding})>>
  balanceTotalsByCurrency(String choirId) async {
    try {
      final rows = await _supabase
          .from('contribution_balances')
          .select('due, paid, currency, contribution_status')
          .eq('choir_id', choirId);
      final due = <String, double>{};
      final paid = <String, double>{};
      for (final r in rows) {
        if (r['contribution_status'] != 'active') continue;
        final c = '${r['currency'] ?? 'TZS'}';
        due[c] = (due[c] ?? 0) + ((r['due'] ?? 0) as num).toDouble();
        paid[c] = (paid[c] ?? 0) + ((r['paid'] ?? 0) as num).toDouble();
      }
      return {
        for (final c in due.keys)
          c: (
            due: due[c] ?? 0,
            paid: paid[c] ?? 0,
            outstanding: (due[c] ?? 0) - (paid[c] ?? 0) > 0
                ? (due[c] ?? 0) - (paid[c] ?? 0)
                : 0,
          ),
      };
    } catch (e) {
      debugPrint('Could not work out the balances: $e');
      return {};
    }
  }

  /// Each member's own due/paid/outstanding on active contributions, in
  /// [currency]. Same source and the same "never add currencies together"
  /// rule as [balanceTotalsByCurrency], just kept per member instead of
  /// totalled for the whole choir — for the members list, which (like its
  /// chip's currency label) shows one figure per member in one currency.
  Future<Map<String, ({double due, double paid, double outstanding})>>
  memberBalanceTotals(String choirId, {required String currency}) async {
    try {
      final rows = await fetchAllRows(
        (from, to) => _supabase
            .from('contribution_balances')
            .select('member_id, due, paid, currency, contribution_status')
            .eq('choir_id', choirId)
            .order('assignment_id')
            .range(from, to),
      );
      final due = <String, double>{};
      final paid = <String, double>{};
      for (final r in rows) {
        if (r['contribution_status'] != 'active') continue;
        if ('${r['currency'] ?? 'TZS'}' != currency) continue;
        final id = r['member_id'] as String;
        due[id] = (due[id] ?? 0) + ((r['due'] ?? 0) as num).toDouble();
        paid[id] = (paid[id] ?? 0) + ((r['paid'] ?? 0) as num).toDouble();
      }
      return {
        for (final id in due.keys)
          id: (
            due: due[id] ?? 0,
            paid: paid[id] ?? 0,
            outstanding: (due[id] ?? 0) - (paid[id] ?? 0) > 0
                ? (due[id] ?? 0) - (paid[id] ?? 0)
                : 0,
          ),
      };
    } catch (e) {
      debugPrint('Could not work out member balances: $e');
      return {};
    }
  }

  /// Debts written off for a contribution, newest first (migration 072).
  Future<List<Waiver>> waivers(String contributionId) async {
    try {
      final rows = await _supabase
          .from('obligation_waivers')
          .select()
          .eq('contribution_id', contributionId)
          .order('created_at', ascending: false);
      return rows.map<Waiver>(Waiver.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load the write-offs: $e');
      return [];
    }
  }

  /// Forgives all or part of what a member ([isChoir] false) or a choir still
  /// owes, with a reason. Returns an error message, or null.
  Future<String?> waive({
    required bool isChoir,
    required String assignmentId,
    required double amount,
    required String reason,
  }) async {
    try {
      await _supabase.rpc(
        'waive_obligation',
        params: {
          'p_kind': isChoir ? 'choir' : 'member',
          'p_assignment': assignmentId,
          'p_amount': amount,
          'p_reason': reason,
        },
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  Future<String?> undoWaiver(String id, String reason) async {
    try {
      await _supabase.rpc(
        'undo_waiver',
        params: {'p_waiver': id, 'p_reason': reason},
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  /// The monthly schedules of a choir, newest first.
  Future<List<ContributionSchedule>> schedules(String choirId) async {
    try {
      final rows = await _supabase
          .from('contribution_schedules')
          .select()
          .eq('choir_id', choirId)
          .order('created_at', ascending: false);
      return rows
          .map<ContributionSchedule>(ContributionSchedule.fromJson)
          .toList();
    } catch (e) {
      debugPrint('Could not load the schedules: $e');
      return [];
    }
  }

  Future<String?> saveSchedule({
    required String choirId,
    required String title,
    required double amount,
    required String currency,
    required int dueDay,
    required DateTime start,
  }) async {
    try {
      await _supabase.rpc(
        'save_contribution_schedule',
        params: {
          'p_choir': choirId,
          'p_title': title,
          'p_amount': amount,
          'p_currency': currency,
          'p_due_day': dueDay,
          'p_start':
              '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-01',
        },
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  Future<String?> setScheduleActive(String id, bool active) async {
    try {
      await _supabase.rpc(
        'set_schedule_active',
        params: {'p_schedule': id, 'p_active': active},
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  /// Creates the months that are due. Safe to call often; returns how many
  /// contributions were made (0 when the schedules are not set up).
  Future<int> runSchedules(String choirId) async {
    try {
      final n = await _supabase.rpc(
        'run_contribution_schedules',
        params: {'p_choir': choirId},
      );
      return (n as num?)?.toInt() ?? 0;
    } catch (e) {
      debugPrint('Could not run the schedules: $e');
      return 0;
    }
  }

  /// Whether the daily reminders are scheduled. Null when it cannot be read
  /// (migration 062 not run).
  Future<ReminderStatus?> reminderStatus() async {
    try {
      final r = await _supabase.rpc('reminder_status');
      return ReminderStatus.fromJson(Map<String, dynamic>.from(r as Map));
    } catch (e) {
      debugPrint('Could not read the reminder status: $e');
      return null;
    }
  }

  /// Switches the daily reminders on or off (a global admin, with pg_cron).
  /// Returns an error message, or null.
  Future<String?> setReminderSchedule(bool on) async {
    try {
      await _supabase.rpc('set_reminder_schedule', params: {'p_on': on});
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  /// Names for some user ids, as far as the signed-in person may read them.
  Future<Map<String, String>> userNames(List<String> ids) async {
    if (ids.isEmpty) return {};
    try {
      final rows = await _supabase
          .from('users')
          .select('id, full_name')
          .inFilter('id', ids);
      return {
        for (final r in rows)
          r['id'] as String: '${r['full_name'] ?? ''}'.trim(),
      };
    } catch (_) {
      return {};
    }
  }

  /// Who did what to contributions and allocations, newest first.
  Future<List<Map<String, dynamic>>> audit(
    String choirId, {
    int limit = 50,
  }) async {
    try {
      final rows = await _supabase
          .from('contribution_audit')
          .select()
          .eq('choir_id', choirId)
          .order('created_at', ascending: false)
          .limit(limit);
      return List<Map<String, dynamic>>.from(rows);
    } catch (e) {
      debugPrint('Could not load the audit trail: $e');
      return [];
    }
  }

  Future<String?> _choirOfAssignment(String assignmentId) async {
    final row = await _supabase
        .from('contribution_assignments')
        .select('choir_id')
        .eq('id', assignmentId)
        .single();
    return row['choir_id'] as String?;
  }

  String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// The database words its refusals for people ("That is more than the member
  /// owes"), so its message is shown as it is.
  String _message(Object e) {
    if (e is PostgrestException && e.message.isNotEmpty) return e.message;
    return e.toString();
  }
}
