import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../app/pip_colors.dart';
import '../data/models.dart';
import '../widgets/bill_row.dart';
import '../widgets/glass.dart';

/// Bill detail: the target of the shared-element transition from a bill row.
class BillDetailScreen extends StatelessWidget {
  const BillDetailScreen({super.key, required this.bill, required this.paidByLabel, required this.members});
  final Bill bill;
  final String paidByLabel;
  final List<Member> members;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final n = members.isEmpty ? 1 : members.length;
    final each = (bill.amountCents / n).round();
    final d = bill.createdAt;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return Scaffold(
      body: PipBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              GlassBar(
                title: 'Bill',
                leading: GlassIconButton(icon: IconsaxPlusLinear.arrow_left, onTap: () => Navigator.of(context).pop()),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  children: [
                    GlassCard(
                      padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
                      child: Column(
                        children: [
                          Hero(tag: 'bill-icon-${bill.id}', child: BillIconTile(title: bill.title, size: 84)),
                          const SizedBox(height: 16),
                          Hero(
                            tag: 'bill-title-${bill.id}',
                            child: Material(
                              type: MaterialType.transparency,
                              child: Text(bill.title,
                                  textAlign: TextAlign.center,
                                  style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: PipColors.gray900)),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Hero(
                            tag: 'bill-amount-${bill.id}',
                            child: Material(
                              type: MaterialType.transparency,
                              child: Text(money(bill.amountCents),
                                  style: text.displaySmall?.copyWith(fontWeight: FontWeight.w800, color: PipColors.peaDark)),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text('${d.day} ${months[d.month - 1]} ${d.year}',
                              style: text.bodyMedium?.copyWith(color: PipColors.gray500)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    GlassCard(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _line(context, IconsaxPlusLinear.wallet_3, 'Paid by', paidByLabel),
                          _line(context, IconsaxPlusLinear.people, 'Split', 'Equally between $n'),
                          if ((bill.note ?? '').isNotEmpty) _line(context, IconsaxPlusLinear.note_2, 'Note', bill.note!),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    GlassCard(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Shares', style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          for (final m in members)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: [
                                  memberAvatar(m.label, m.index, size: 34),
                                  const SizedBox(width: 12),
                                  Expanded(child: Text(m.label, style: text.bodyLarge)),
                                  Text(money(each), style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _line(BuildContext context, IconData icon, String label, String value) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20, color: PipColors.violet),
          const SizedBox(width: 12),
          Text(label, style: text.bodyMedium?.copyWith(color: PipColors.gray500)),
          const Spacer(),
          Flexible(child: Text(value, textAlign: TextAlign.right, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}
