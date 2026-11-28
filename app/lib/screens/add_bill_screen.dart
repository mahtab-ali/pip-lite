import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:orbitnest_ui_kit/orbitnest_ui_kit.dart';

import '../app/pip_colors.dart';
import '../data/bills_repository.dart';
import '../data/models.dart';
import '../main.dart';
import '../widgets/glass.dart';

/// Screen 4: add a bill. You paid; it's split equally between everyone.
class AddBillScreen extends StatefulWidget {
  const AddBillScreen({super.key, required this.household, required this.members});
  final Household household;
  final List<Member> members;
  @override
  State<AddBillScreen> createState() => _AddBillScreenState();
}

class _AddBillScreenState extends State<AddBillScreen> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  int? get _cents {
    final v = double.tryParse(_amount.text.replaceAll(',', '').trim());
    if (v == null || v <= 0) return null;
    return (v * 100).round();
  }

  Future<void> _save() async {
    final cents = _cents;
    if (_title.text.trim().isEmpty || cents == null) {
      setState(() => _error = 'Add a name and an amount.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bill = await repo.addBill(
        householdId: widget.household.id,
        title: _title.text,
        amountCents: cents,
        members: widget.members,
        note: _note.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(bill);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final n = widget.members.length;
    final each = _cents == null || n == 0 ? null : (_cents! / n).round();
    return Scaffold(
      body: PipBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              GlassBar(
                title: 'Add a bill',
                subtitle: widget.household.name,
                leading: GlassIconButton(icon: IconsaxPlusLinear.arrow_left, onTap: () => Navigator.of(context).pop()),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: [
                    const Center(child: PipMascot('pip_split', size: 110)),
                    const SizedBox(height: 12),
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppTextField(
                            label: 'What was it?',
                            hint: 'Internet',
                            controller: _title,
                            textCapitalization: TextCapitalization.sentences,
                            prefixIcon: const Icon(IconsaxPlusLinear.receipt_2),
                          ),
                          const SizedBox(height: 12),
                          AppTextField(
                            label: 'Amount',
                            hint: '300',
                            controller: _amount,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            prefixIcon: const Icon(IconsaxPlusLinear.wallet_3),
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 12),
                          AppTextField(
                            label: 'Note (optional)',
                            hint: 'November',
                            controller: _note,
                            prefixIcon: const Icon(IconsaxPlusLinear.note_2),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    GlassCard(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      child: Row(
                        children: [
                          const Icon(IconsaxPlusLinear.people, color: PipColors.violet),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text('You paid · split equally between $n',
                                style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                          ),
                          if (each != null)
                            Text('${money(each)} each',
                                style: text.bodyMedium?.copyWith(color: PipColors.gray500, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!, style: text.bodyMedium?.copyWith(color: PipColors.coral)),
                    ],
                    const SizedBox(height: 20),
                    PrimaryButton(
                      text: 'Add bill',
                      iconData: IconsaxPlusLinear.tick_circle,
                      isLoading: _busy,
                      isFullWidth: true,
                      onPressed: () {
                        if (!_busy) _save();
                      },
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
}
