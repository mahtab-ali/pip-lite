import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:orbitnest_ui_kit/orbitnest_ui_kit.dart';

import '../app/pip_colors.dart';
import '../data/models.dart';
import '../main.dart';
import '../widgets/bill_row.dart';
import '../widgets/glass.dart';
import 'bill_detail_screen.dart';

/// Screen 5: every bill in the household, newest first.
class BillListScreen extends StatefulWidget {
  const BillListScreen({super.key, required this.household, required this.members});
  final Household household;
  final List<Member> members;
  @override
  State<BillListScreen> createState() => _BillListScreenState();
}

class _BillListScreenState extends State<BillListScreen> {
  List<Bill>? _bills;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bills = await repo.bills(widget.household.id);
    if (mounted) setState(() => _bills = bills);
  }

  String _label(String id) => widget.members
      .firstWhere((m) => m.userId == id, orElse: () => Member(userId: id, role: '', label: 'Former member', index: 0))
      .label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final bills = _bills;
    final total = (bills ?? []).fold<int>(0, (s, b) => s + b.amountCents);
    return Scaffold(
      body: PipBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              GlassBar(
                title: 'Bills',
                subtitle: bills == null ? widget.household.name : '${bills.length} ${bills.length == 1 ? 'bill' : 'bills'} · ${money(total)} in total',
                leading: GlassIconButton(icon: IconsaxPlusLinear.arrow_left, onTap: () => Navigator.of(context).pop()),
              ),
              Expanded(
                child: bills == null
                    ? const Center(child: ThreeDotsLoader(color: PipColors.peaDark, dotSize: 8))
                    : RefreshIndicator(
                        color: PipColors.peaDark,
                        onRefresh: _load,
                        child: bills.isEmpty
                            ? ListView(children: [
                                const SizedBox(height: 80),
                                const Center(child: PipMascot('pip_peek', size: 120)),
                                const SizedBox(height: 12),
                                Center(child: Text('No bills yet', style: text.titleMedium)),
                              ])
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                                itemCount: bills.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 10),
                                itemBuilder: (_, i) {
                                  final b = bills[i];
                                  return BillRow(
                                    bill: b,
                                    paidByLabel: _label(b.paidBy),
                                    onTap: () => Navigator.of(context).push(pipRoute(
                                      BillDetailScreen(bill: b, paidByLabel: _label(b.paidBy), members: widget.members),
                                    )),
                                  );
                                },
                              ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
