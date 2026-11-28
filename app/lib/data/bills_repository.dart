import 'dart:async';

import 'package:nestcore_flutter/nestcore_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Everything the app asks of the bills-demo backend. Row level security on
/// the server decides what each signed-in user can see; the app never sends a
/// user id for itself (the server takes it from the session).
class BillsRepository {
  BillsRepository(this.nc);
  final NestCoreClient nc;

  static const _lastHousehold = 'last_household_id';

  String? get myId => nc.auth.currentUser?.id;
  String? get myEmail => nc.auth.currentUser?.email;
  bool get signedIn => nc.auth.isAuthenticated;

  /// The SDK restores a stored session asynchronously after start-up. Wait until
  /// that settles (signed in, or definitely signed out) before choosing a screen.
  Future<bool> restoreSession({Duration timeout = const Duration(seconds: 8)}) async {
    bool settled(AuthState s) => s is! AuthInitialState && s is! AuthLoadingState;
    if (settled(nc.auth.state)) return nc.auth.isAuthenticated;
    try {
      await nc.auth.onAuthStateChange.firstWhere(settled).timeout(timeout);
    } catch (_) {}
    return nc.auth.isAuthenticated;
  }

  // ── Auth: email code ─────────────────────────────────────────────────────
  Future<void> sendCode(String email) => nc.auth.signInWithEmail(email.trim().toLowerCase());

  Future<void> verifyCode(String email, String code, {bool newAccount = false}) => newAccount
      ? nc.auth.verifySignUp(email: email.trim().toLowerCase(), otp: code.trim())
      : nc.auth.verifySignIn(email: email.trim().toLowerCase(), otp: code.trim());

  /// First sign-in for an email with no account yet: sends a sign-up code instead.
  Future<void> startNewAccount(String email) => nc.auth.signUpWithEmail(email.trim().toLowerCase());

  static bool isUnknownUser(Object e) => e.toString().toLowerCase().contains('user not found');

  Future<void> signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lastHousehold);
    await nc.auth.signOut();
  }

  // ── Households ───────────────────────────────────────────────────────────
  Future<List<Household>> myHouseholds() async {
    final rows = await nc.sql(
      'SELECT h.id, h.name, h.join_code FROM public.households h '
      'JOIN public.household_members m ON m.household_id = h.id '
      r'WHERE m.user_id = $1 ORDER BY m.joined_at',
      parameters: [myId],
    );
    return rows.map(Household.fromRow).toList();
  }

  Future<Household?> lastHousehold() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_lastHousehold);
    final mine = await myHouseholds();
    if (mine.isEmpty) return null;
    return mine.firstWhere((h) => h.id == id, orElse: () => mine.first);
  }

  Future<void> remember(Household h) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastHousehold, h.id);
  }

  /// Clients may only send the name: id, join code and owner come from the server.
  Future<Household> createHousehold(String name) async {
    final res = await nc.database.insert('households', {'name': name.trim()});
    final row = res.data.isNotEmpty ? res.data.first : null;
    if (row != null && row['id'] != null && row['join_code'] != null) {
      return Household.fromRow(row);
    }
    final mine = await myHouseholds();
    return mine.lastWhere((h) => h.name == name.trim());
  }

  /// The join code is checked on the server by join_household(code).
  Future<Household> joinHousehold(String code) async {
    final rows = await nc.sql(r'SELECT public.join_household($1) AS household_id', parameters: [code.trim()]);
    final id = rows.first['household_id'] as String;
    final mine = await myHouseholds();
    return mine.firstWhere((h) => h.id == id);
  }

  /// Leaving is checked on the server by leave_household(id): balance must be
  /// zero, and the creator can only leave as the last member.
  Future<void> leaveHousehold(String householdId) async {
    await nc.sql(r'SELECT public.leave_household($1)', parameters: [householdId]);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_lastHousehold) == householdId) await prefs.remove(_lastHousehold);
  }

  // ── Members and balances ─────────────────────────────────────────────────
  /// Current members only. People who left keep their rows (and history) on
  /// the server; their past bills show as "Former member".
  Future<List<Member>> members(String householdId) async {
    final rows = await nc.sql(
      'SELECT user_id, role FROM public.household_members '
      r'WHERE household_id = $1 AND left_at IS NULL ORDER BY joined_at, user_id',
      parameters: [householdId],
    );
    var n = 1;
    final out = <Member>[];
    for (var i = 0; i < rows.length; i++) {
      final uid = rows[i]['user_id'] as String;
      final isMe = uid == myId;
      out.add(Member(
        userId: uid,
        role: rows[i]['role'] as String,
        label: isMe ? 'You' : 'Flatmate ${++n}',
        index: i,
      ));
    }
    return out;
  }

  Future<List<Balance>> balances(String householdId, List<Member> members) async {
    final rows = await nc.sql(
      r'SELECT user_id, balance_cents FROM public.household_balances($1)',
      parameters: [householdId],
    );
    final byId = {for (final m in members) m.userId: m};
    return [
      for (final r in rows)
        if (byId[r['user_id']] != null)
          Balance(member: byId[r['user_id']]!, cents: asInt(r['balance_cents'])),
    ];
  }

  // ── Bills ────────────────────────────────────────────────────────────────
  Future<List<Bill>> bills(String householdId) async {
    final rows = await nc.sql(
      'SELECT id, title, amount_cents, paid_by, created_at, note FROM public.bills '
      r'WHERE household_id = $1 ORDER BY created_at DESC LIMIT 100',
      parameters: [householdId],
    );
    return rows.map(Bill.fromRow).toList();
  }

  /// Adds a bill paid by me and splits it equally between every member.
  Future<Bill> addBill({
    required String householdId,
    required String title,
    required int amountCents,
    required List<Member> members,
    String? note,
  }) async {
    final res = await nc.database.insert('bills', {
      'household_id': householdId,
      'title': title.trim(),
      'amount_cents': amountCents,
      'paid_by': myId,
      'note': ?((note ?? '').trim().isEmpty ? null : note!.trim()),
    });
    final bill = Bill.fromRow(res.data.first);
    final n = members.length;
    final base = amountCents ~/ n;
    var rest = amountCents - base * n;
    for (final m in members) {
      final share = base + (rest-- > 0 ? 1 : 0);
      await nc.database.insert('bill_shares', {
        'bill_id': bill.id,
        'household_id': householdId,
        'user_id': m.userId,
        'amount_cents': share,
      });
    }
    return bill;
  }

  /// New bills in this household, live. RLS applies to the socket, so a
  /// non-member never receives another household's rows.
  Future<RealtimeChannel> watchBills(String householdId, void Function() onChange) async {
    final channel = nc.realtime.channel('bills:$householdId');
    channel.onPostgresChanges(
      event: PgEvent.insert,
      table: 'bills',
      filter: RealtimeFilter(column: 'household_id', op: 'eq', value: householdId),
      callback: (_) => onChange(),
    );
    await channel.subscribe();
    return channel;
  }
}

/// Turns server errors into short, human messages.
String friendlyError(Object e) {
  // ignore: avoid_print
  print('PipFlat error: ${e.runtimeType}: ${e.toString().split('\n').first}');
  final s = e.toString().toLowerCase();
  if (s.contains('invalid join code')) return "That code doesn't match any household. Check it and try again.";
  if (s.contains('settle up before leaving')) return 'Settle up first: you can leave once your balance is zero.';
  if (s.contains('cannot leave while others are still in it')) {
    return 'You created this household, so you can leave once everyone else has left.';
  }
  if (s.contains('can only involve current members')) return 'Someone on this bill has left the household.';
  if (s.contains('otp') || s.contains('code') && s.contains('invalid')) return "That code didn't work. Try again.";
  if (s.contains('network') || s.contains('socket') || s.contains('failed host')) {
    return "Can't reach the server. Check your connection.";
  }
  return 'Something went wrong. Please try again.';
}
