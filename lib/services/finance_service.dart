import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/finance_model.dart';
import '../models/year_statement_model.dart';

/// Expenses, the cash book and daily closing (migration 058). The database
/// checks permission, refuses changes to a closed day and records every
/// action.
class FinanceService {
  SupabaseClient get _supabase => Supabase.instance.client;

  String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _message(Object e) {
    if (e is PostgrestException && e.message.isNotEmpty) return e.message;
    return e.toString();
  }

  Future<({CashBook? book, String? error})> cashBook({
    required String choirId,
    required String currency,
    required DateTime from,
    required DateTime to,
    String level = 'choir',
  }) async {
    try {
      final result = await _supabase.rpc(
        'cash_book',
        params: {
          'p_choir': choirId,
          'p_currency': currency,
          'p_from': _day(from),
          'p_to': _day(to),
          'p_level': level,
        },
      );
      return (
        book: CashBook.fromJson(Map<String, dynamic>.from(result as Map)),
        error: null,
      );
    } catch (e) {
      return (book: null, error: _message(e));
    }
  }

  /// Records an expense. [requestId] makes a second submission of the same
  /// form return the first. Returns an error message, or null.
  Future<String?> recordExpense({
    required String choirId,
    required DateTime date,
    required double amount,
    required String currency,
    required String category,
    required String payee,
    required String description,
    required String method,
    String? reference,
    String? attachmentPath,
    required String requestId,
    String level = 'choir',
  }) async {
    try {
      await _supabase.rpc(
        'record_expense',
        params: {
          'p_choir': choirId,
          'p_date': _day(date),
          'p_amount': amount,
          'p_currency': currency,
          'p_category': category,
          'p_payee': payee,
          'p_description': description,
          'p_method': method,
          'p_reference': reference,
          'p_attachment': attachmentPath,
          'p_request_id': requestId,
          'p_level': level,
        },
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  Future<String?> voidExpense(String id, String reason) async {
    try {
      await _supabase.rpc(
        'void_expense',
        params: {'p_expense': id, 'p_reason': reason},
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  Future<String?> setOpening({
    required String choirId,
    required String currency,
    required DateTime asOf,
    required double amount,
    String level = 'choir',
  }) async {
    try {
      await _supabase.rpc(
        'set_cash_opening',
        params: {
          'p_choir': choirId,
          'p_currency': currency,
          'p_as_of': _day(asOf),
          'p_amount': amount,
          'p_level': level,
        },
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  /// Closes a day. Returns the book balance, the cash counted and the
  /// difference, or an error message.
  Future<({Map<String, dynamic>? result, String? error})> closeDay({
    required String choirId,
    required String currency,
    required DateTime date,
    required double counted,
    String? note,
    String level = 'choir',
  }) async {
    try {
      final r = await _supabase.rpc(
        'close_cash_day',
        params: {
          'p_choir': choirId,
          'p_currency': currency,
          'p_date': _day(date),
          'p_counted': counted,
          'p_note': note,
          'p_level': level,
        },
      );
      return (result: Map<String, dynamic>.from(r as Map), error: null);
    } catch (e) {
      return (result: null, error: _message(e));
    }
  }

  /// The consolidated cash position of a wider unit the person is Treasurer
  /// of.
  Future<({UnitCashSummary? summary, String? error})> unitCash({
    required String anchorChoir,
    required String level,
    required String currency,
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final r = await _supabase.rpc(
        'unit_cash_summary',
        params: {
          'p_anchor': anchorChoir,
          'p_level': level,
          'p_currency': currency,
          'p_from': _day(from),
          'p_to': _day(to),
        },
      );
      return (
        summary: UnitCashSummary.fromJson(Map<String, dynamic>.from(r as Map)),
        error: null,
      );
    } catch (e) {
      return (summary: null, error: _message(e));
    }
  }

  /// Writes a handover note into the choir's audit trail (migration 071).
  Future<String?> recordHandover(String choirId, String note) async {
    try {
      await _supabase.rpc(
        'record_handover',
        params: {'p_choir': choirId, 'p_note': note},
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  /// Every money record of a choir, for safekeeping (migration 067).
  Future<({Map<String, dynamic>? backup, String? error})> choirBackup(
    String choirId,
  ) async {
    try {
      final r = await _supabase.rpc(
        'choir_backup',
        params: {'p_choir': choirId},
      );
      return (backup: Map<String, dynamic>.from(r as Map), error: null);
    } catch (e) {
      return (backup: null, error: _message(e));
    }
  }

  /// The year-end statement of a member ('member') or a choir as a payer
  /// ('choir'), worked out from the actual records (migration 063).
  Future<({YearStatement? statement, String? error})> yearStatement({
    required String kind,
    required String subjectId,
    required int year,
  }) async {
    try {
      final r = await _supabase.rpc(
        'year_statement',
        params: {'p_kind': kind, 'p_subject': subjectId, 'p_year': year},
      );
      return (
        statement: YearStatement.fromJson(Map<String, dynamic>.from(r as Map)),
        error: null,
      );
    } catch (e) {
      return (statement: null, error: _message(e));
    }
  }

  Future<List<ExpenseRow>> expenses(
    String choirId, {
    required DateTime from,
    required DateTime to,
    String level = 'choir',
  }) async {
    try {
      final rows = await _supabase.rpc(
        'list_expenses',
        params: {
          'p_anchor': choirId,
          'p_level': level,
          'p_from': _day(from),
          'p_to': _day(to),
        },
      );
      return [
        for (final r in (rows as List))
          ExpenseRow.fromJson(Map<String, dynamic>.from(r as Map)),
      ];
    } catch (e) {
      debugPrint('Could not load the expenses: $e');
      return [];
    }
  }

  Future<ExpenseTotals> totals({
    required String anchorChoir,
    required String level,
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final r = await _supabase.rpc(
        'treasurer_expenses',
        params: {
          'p_anchor': anchorChoir,
          'p_level': level,
          'p_from': _day(from),
          'p_to': _day(to),
        },
      );
      return ExpenseTotals.fromJson(Map<String, dynamic>.from(r as Map));
    } catch (e) {
      debugPrint('Could not load the expense totals: $e');
      return ExpenseTotals.empty;
    }
  }

  /// Uploads a receipt photo or PDF and returns its path, or null when it
  /// could not be stored (the expense can still be recorded without it).
  Future<String?> uploadAttachment({
    required String choirId,
    required String requestId,
    required Uint8List bytes,
    required String extension,
  }) async {
    try {
      final path = '$choirId/$requestId.$extension';
      await _supabase.storage
          .from('expense-receipts')
          .uploadBinary(path, bytes);
      return path;
    } on StorageException catch (e) {
      // The same form sent again after the file was already stored.
      if (e.statusCode == '409' || e.message.toLowerCase().contains('exists')) {
        return '$choirId/$requestId.$extension';
      }
      debugPrint('Could not upload the receipt file: $e');
      return null;
    } catch (e) {
      debugPrint('Could not upload the receipt file: $e');
      return null;
    }
  }

  /// A short-lived link to a stored receipt file.
  Future<String?> attachmentUrl(String path) async {
    try {
      return await _supabase.storage
          .from('expense-receipts')
          .createSignedUrl(path, 3600);
    } catch (e) {
      debugPrint('Could not open the receipt file: $e');
      return null;
    }
  }
}
