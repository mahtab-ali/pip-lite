import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:nestcore_flutter/nestcore_flutter.dart' show RealtimeChannel;
import 'package:orbitnest_ui_kit/orbitnest_ui_kit.dart';

import '../app/pip_colors.dart';
import '../data/models.dart';
import '../main.dart';
import '../widgets/bill_row.dart';
import '../widgets/glass.dart';
import 'add_bill_screen.dart';
import 'bill_detail_screen.dart';
import 'bill_list_screen.dart';
import 'sign_in_screen.dart';

/// Screen 3: the household home, with balances that count up.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.household});
  final Household household;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  List<Member> _members = [];
  List<Balance> _balances = [];
  List<Bill> _bills = [];
  final Set<String> _fresh = {};
  bool _loading = true;
  RealtimeChannel? _live;
  Timer? _poll;

  Household get h => widget.household;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load(first: true);
    repo.watchBills(h.id, _load).then<void>((c) {
      _live = c;
    }).catchError((_) {});
    // Belt and braces next to the live socket: refresh every few seconds.
    _poll = Timer.periodic(const Duration(seconds: 4), (_) => _load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _live?.unsubscribe();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load({bool first = false}) async {
    try {
      final members = await repo.members(h.id);
      final results = await Future.wait([repo.balances(h.id, members), repo.bills(h.id)]);
      if (!mounted) return;
      final bills = results[1] as List<Bill>;
      final known = _bills.map((b) => b.id).toSet();
      setState(() {
        _members = members;
        _balances = results[0] as List<Balance>;
        if (!first) _fresh.addAll(bills.where((b) => !known.contains(b.id)).map((b) => b.id));
        _bills = bills;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _myBalance => _balances.where((b) => b.member.label == 'You').fold(0, (s, b) => s + b.cents);

  String labelFor(String userId) =>
      _members.firstWhere((m) => m.userId == userId, orElse: () => Member(userId: userId, role: '', label: 'Former member', index: 0)).label;

  Future<void> _addBill() async {
    final added = await Navigator.of(context).push<Bill>(pipRoute(AddBillScreen(household: h, members: _members)));
    if (added != null) {
      _fresh.add(added.id);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final mine = _myBalance;
    return Scaffold(
      extendBody: true,
      body: PipBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              GlassBar(
                title: h.name,
                subtitle: '${_members.length} ${_members.length == 1 ? 'member' : 'members'}',
                leading: const Padding(padding: EdgeInsets.only(left: 4), child: PipMascot('pip_hero', size: 40)),
                trailing: GlassIconButton(
                  icon: IconsaxPlusLinear.logout,
                  tooltip: 'Sign out',
                  onTap: () async {
                    await repo.signOut();
                    if (!context.mounted) return;
                    Navigator.of(context).pushAndRemoveUntil(pipRoute(const SignInScreen()), (_) => false);
                  },
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  color: PipColors.peaDark,
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                    children: [
                      // Your balance
                      GlassCard(
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(mine >= 0 ? 'You are owed' : 'You owe',
                                      style: text.bodyMedium?.copyWith(color: PipColors.gray500)),
                                  const SizedBox(height: 4),
                                  CountUpMoney(
                                    cents: mine.abs(),
                                    style: text.displaySmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: mine >= 0 ? PipColors.owed : PipColors.owes,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            PipMascot(mine >= 0 ? 'pip_celebrate' : 'pip_peek', size: 72),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Everyone's balance
                      GlassCard(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Balances', style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 8),
                            if (_loading)
                              const Padding(
                                padding: EdgeInsets.all(16),
                                child: Center(child: ThreeDotsLoader(color: PipColors.peaDark)),
                              ),
                            for (final b in _balances)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Row(
                                  children: [
                                    memberAvatar(b.member.label, b.member.index, size: 38),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(b.member.label + (b.member.role == 'owner' ? '  ·  owner' : ''),
                                          style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                                    ),
                                    CountUpMoney(
                                      cents: b.cents,
                                      signed: true,
                                      style: text.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: b.cents >= 0 ? PipColors.owed : PipColors.owes,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Join code to share
                      GlassCard(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: h.joinCode));
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Join code copied')));
                        },
                        child: Row(
                          children: [
                            const Icon(IconsaxPlusLinear.user_add, color: PipColors.violet),
                            const SizedBox(width: 12),
                            Expanded(child: Text('Join code', style: text.bodyLarge)),
                            Text(h.joinCode,
                                style: text.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800, letterSpacing: 1.5, color: PipColors.violet)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(child: Text('Recent bills', style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
                          TextButton(
                            onPressed: () => Navigator.of(context).push(pipRoute(BillListScreen(
                              household: h,
                              members: _members,
                            ))),
                            child: const Text('See all'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      if (!_loading && _bills.isEmpty)
                        GlassCard(
                          child: Column(
                            children: [
                              const PipMascot('pip_split', size: 90),
                              const SizedBox(height: 8),
                              Text('No bills yet', style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                              Text('Add the first one and Pip splits it.',
                                  style: text.bodyMedium?.copyWith(color: PipColors.gray500)),
                            ],
                          ),
                        ),
                      for (final b in _bills.take(5))
                        Padding(
                          key: ValueKey(b.id),
                          padding: const EdgeInsets.only(bottom: 10),
                          child: SpringIn(
                            enabled: _fresh.contains(b.id),
                            child: BillRow(
                              bill: b,
                              paidByLabel: labelFor(b.paidBy),
                              onTap: () => Navigator.of(context).push(pipRoute(
                                BillDetailScreen(bill: b, paidByLabel: labelFor(b.paidBy), members: _members),
                              )),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: _AddButton(onTap: _addBill),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        width: 220,
        child: PrimaryButton(text: 'Add a bill', iconData: IconsaxPlusLinear.add, isFullWidth: true, onPressed: onTap),
      ),
    );
  }
}
