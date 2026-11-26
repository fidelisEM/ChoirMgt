import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

/// One payment a choir made towards what it owes.
class ChoirPaymentRow {
  const ChoirPaymentRow({
    required this.id,
    required this.amount,
    required this.paidOn,
    required this.method,
    required this.reference,
    required this.voided,
  });

  final String id;
  final double amount;
  final DateTime? paidOn;
  final String method;
  final String reference;
  final bool voided;
}

/// One allocation of a payment towards a member's contribution.
class AllocationRow {
  const AllocationRow({
    required this.id,
    required this.amount,
    required this.date,
    required this.reference,
  });

  final String id;
  final double amount;
  final DateTime? date;
  final String reference;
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
      final rows = await _supabase
          .from('contribution_balances')
          .select()
          .eq('choir_id', choirId);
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
      final rows = await _supabase.rpc(
        'scope_choirs',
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
      final rows = await _supabase.rpc(
        'scope_members',
        params: {'p_anchor': anchorChoir, 'p_level': level},
      );
      return [
        for (final r in (rows as List))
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
      final members = await _supabase
          .from('contribution_balances')
          .select('contribution_id')
          .eq('choir_id', choirId);
      final choirs = await _supabase
          .from('choir_contribution_balances')
          .select('contribution_id')
          .eq('choir_id', choirId);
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
      final rows = await _supabase
          .from('contribution_balances')
          .select()
          .inFilter('contribution_id', contributionIds);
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
      final rows = await _supabase
          .from('choir_contribution_balances')
          .select()
          .inFilter('contribution_id', contributionIds);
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
      final rows = await _supabase
          .from('choir_contribution_balances')
          .select()
          .eq('choir_id', choirId);
      return rows
          .map<ChoirContributionBalance>(ChoirContributionBalance.fromJson)
          .toList();
    } catch (e) {
      debugPrint('Could not load what the choir owes: $e');
      return null;
    }
  }

  /// Records money a choir paid towards what it owes. Returns an error message
  /// or null.
  Future<String?> recordChoirPayment({
    required String assignmentId,
    required double amount,
    required String method,
    String? reference,
    DateTime? paidOn,
    String? notes,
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
        },
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  Future<bool> voidChoirPayment(String paymentId) async {
    try {
      final done = await _supabase.rpc(
        'void_choir_contribution_payment',
        params: {'p_payment': paymentId},
      );
      return done == true;
    } catch (e) {
      debugPrint('Could not void the payment: $e');
      return false;
    }
  }

  Future<List<ChoirPaymentRow>> choirPayments(String assignmentId) async {
    try {
      final rows = await _supabase
          .from('choir_contribution_payments')
          .select()
          .eq('assignment_id', assignmentId)
          .order('paid_on', ascending: false);
      return [
        for (final r in rows)
          ChoirPaymentRow(
            id: r['id'] as String,
            amount: ((r['amount'] ?? 0) as num).toDouble(),
            paidOn: DateTime.tryParse('${r['paid_on'] ?? ''}'),
            method: '${r['method'] ?? ''}',
            reference: '${r['reference'] ?? ''}',
            voided: r['status'] == 'voided',
          ),
      ];
    } catch (e) {
      debugPrint('Could not load the choir payments: $e');
      return [];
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

  /// Counts [amount] of a payment towards a contribution. Returns an error
  /// message, or null when it worked.
  Future<String?> allocate({
    required String paymentId,
    required String assignmentId,
    required double amount,
  }) async {
    try {
      await _supabase.from('payment_allocations').insert({
        'payment_id': paymentId,
        'assignment_id': assignmentId,
        'amount': amount,
        // Filled in by the database; the policy needs a value to check.
        'choir_id': (await _choirOfAssignment(assignmentId)),
      });
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  Future<bool> removeAllocation(String allocationId) async {
    try {
      final rows = await _supabase
          .from('payment_allocations')
          .delete()
          .eq('id', allocationId)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not remove the allocation: $e');
      return false;
    }
  }

  Future<List<AllocationRow>> allocationsFor(String assignmentId) async {
    try {
      final rows = await _supabase
          .from('payment_allocations')
          .select('id, amount, created_at, payments(payment_date, reference)')
          .eq('assignment_id', assignmentId)
          .order('created_at', ascending: false);
      return [
        for (final r in rows)
          AllocationRow(
            id: r['id'] as String,
            amount: ((r['amount'] ?? 0) as num).toDouble(),
            date: DateTime.tryParse(
              '${(r['payments'] as Map?)?['payment_date'] ?? r['created_at']}',
            )?.toLocal(),
            reference: '${(r['payments'] as Map?)?['reference'] ?? ''}',
          ),
      ];
    } catch (e) {
      debugPrint('Could not load allocations: $e');
      return [];
    }
  }

  /// The member's completed payments in [currency] that still have money not
  /// allocated to anything.
  Future<List<PaymentWithRoom>> paymentsWithRoom(
    String memberId,
    String currency,
  ) async {
    try {
      final payments = await _supabase
          .from('payments')
          .select('id, amount, currency, payment_date, description')
          .eq('member_id', memberId)
          .eq('status', 'completed')
          .eq('currency', currency)
          .order('payment_date', ascending: false);
      if (payments.isEmpty) return [];
      final ids = [for (final p in payments) p['id'] as String];
      final used = await _supabase
          .from('payment_allocations')
          .select('payment_id, amount')
          .inFilter('payment_id', ids);
      final usedBy = <String, double>{};
      for (final u in used) {
        final id = u['payment_id'] as String;
        usedBy[id] = (usedBy[id] ?? 0) + ((u['amount'] ?? 0) as num).toDouble();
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
              currency: (p['currency'] ?? currency) as String,
              date: DateTime.tryParse('${p['payment_date'] ?? ''}')?.toLocal(),
              description: '${p['description'] ?? ''}',
            ),
      ];
    } catch (e) {
      debugPrint('Could not load the member\'s payments: $e');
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
          .select('payment_id, amount')
          .inFilter('payment_id', paymentIds);
      final result = <String, double>{};
      for (final r in rows) {
        final id = r['payment_id'] as String;
        result[id] = (result[id] ?? 0) + ((r['amount'] ?? 0) as num).toDouble();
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
