import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:orbitnest_ui_kit/orbitnest_ui_kit.dart';

import '../app/pip_colors.dart';
import '../data/bills_repository.dart';
import '../main.dart';
import '../widgets/glass.dart';
import 'home_screen.dart';
import 'sign_in_screen.dart';

/// Screen 2: create a household, or join one with its code.
class HouseholdSetupScreen extends StatefulWidget {
  const HouseholdSetupScreen({super.key});
  @override
  State<HouseholdSetupScreen> createState() => _HouseholdSetupScreenState();
}

class _HouseholdSetupScreenState extends State<HouseholdSetupScreen> {
  final _name = TextEditingController();
  final _code = TextEditingController();
  bool _joining = false;
  bool _busy = false;
  String? _error;

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final h = _joining ? await repo.joinHousehold(_code.text) : await repo.createHousehold(_name.text);
      await repo.remember(h);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(pipRoute(HomeScreen(household: h)), (_) => false);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: PipBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              GlassBar(
                title: 'Your household',
                subtitle: 'Create one or join your flatmates',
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
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Column(
                    children: [
                      PipMascot(_joining ? 'pip_key' : 'pip_duo', size: 140),
                      const SizedBox(height: 18),
                      _Segmented(
                        joining: _joining,
                        onChanged: (v) => setState(() {
                          _joining = v;
                          _error = null;
                        }),
                      ),
                      const SizedBox(height: 16),
                      GlassCard(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 280),
                          child: Column(
                            key: ValueKey(_joining),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(_joining ? 'Join with a code' : 'Start a household',
                                  style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 4),
                              Text(
                                _joining
                                    ? 'Ask a flatmate for the code on their home screen.'
                                    : "You'll get a code to share with your flatmates.",
                                style: text.bodyMedium?.copyWith(color: PipColors.gray500),
                              ),
                              const SizedBox(height: 16),
                              if (_joining)
                                AppTextField(
                                  label: 'Join code',
                                  hint: 'A1B2C3D4E5',
                                  controller: _code,
                                  textCapitalization: TextCapitalization.characters,
                                  prefixIcon: const Icon(IconsaxPlusLinear.key),
                                )
                              else
                                AppTextField(
                                  label: 'Household name',
                                  hint: 'Flat 4B',
                                  controller: _name,
                                  textCapitalization: TextCapitalization.words,
                                  prefixIcon: const Icon(IconsaxPlusLinear.home),
                                ),
                              if (_error != null) ...[
                                const SizedBox(height: 12),
                                Text(_error!, style: text.bodyMedium?.copyWith(color: PipColors.coral)),
                              ],
                              const SizedBox(height: 18),
                              PrimaryButton(
                                text: _joining ? 'Join household' : 'Create household',
                                isLoading: _busy,
                                isFullWidth: true,
                                onPressed: () {
                                  if (!_busy) _go();
                                },
                              ),
                            ],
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
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.joining, required this.onChanged});
  final bool joining;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(String label, bool value) {
      final on = joining == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: on ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              boxShadow: on ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 12)] : null,
            ),
            alignment: Alignment.center,
            child: Text(label,
                style: TextStyle(fontWeight: FontWeight.w700, color: on ? PipColors.peaDark : PipColors.gray500)),
          ),
        ),
      );
    }

    return GlassCard(
      padding: const EdgeInsets.all(5),
      radius: 20,
      child: Row(children: [seg('Create', false), seg('Join', true)]),
    );
  }
}
