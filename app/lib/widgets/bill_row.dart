import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../app/pip_colors.dart';
import '../data/models.dart';
import 'glass.dart';

/// Picks a Pip-style line icon from the bill's title.
IconData billIcon(String title) {
  final t = title.toLowerCase();
  if (t.contains('internet') || t.contains('wifi') || t.contains('broadband')) return IconsaxPlusLinear.wifi;
  if (t.contains('rent') || t.contains('home')) return IconsaxPlusLinear.home;
  if (t.contains('food') || t.contains('grocer') || t.contains('shop')) return IconsaxPlusLinear.shopping_cart;
  if (t.contains('electric') || t.contains('power') || t.contains('gas')) return IconsaxPlusLinear.flash_1;
  if (t.contains('coffee')) return IconsaxPlusLinear.coffee;
  if (t.contains('car') || t.contains('taxi') || t.contains('uber')) return IconsaxPlusLinear.car;
  return IconsaxPlusLinear.receipt_2;
}

/// A bill row. The icon tile and the amount fly to the detail screen (Hero).
class BillRow extends StatelessWidget {
  const BillRow({super.key, required this.bill, required this.paidByLabel, required this.onTap});
  final Bill bill;
  final String paidByLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      radius: 22,
      child: Row(
        children: [
          Hero(tag: 'bill-icon-${bill.id}', child: BillIconTile(title: bill.title, size: 46)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Hero(
                  tag: 'bill-title-${bill.id}',
                  child: Material(
                    type: MaterialType.transparency,
                    child: Text(bill.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: PipColors.gray900)),
                  ),
                ),
                const SizedBox(height: 2),
                Text('Paid by $paidByLabel', style: text.bodySmall?.copyWith(color: PipColors.gray500)),
              ],
            ),
          ),
          Hero(
            tag: 'bill-amount-${bill.id}',
            child: Material(
              type: MaterialType.transparency,
              child: Text(money(bill.amountCents),
                  style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: PipColors.gray900)),
            ),
          ),
        ],
      ),
    );
  }
}

class BillIconTile extends StatelessWidget {
  const BillIconTile({super.key, required this.title, this.size = 46});
  final String title;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.32),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [PipColors.peaLight, PipColors.pea],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
      ),
      child: Icon(billIcon(title), color: PipColors.peaDarker, size: size * 0.48),
    );
  }
}
