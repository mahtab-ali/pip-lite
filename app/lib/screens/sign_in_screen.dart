import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:orbitnest_ui_kit/orbitnest_ui_kit.dart';

import '../app/pip_colors.dart';
import '../data/bills_repository.dart';
import '../main.dart';
import '../widgets/glass.dart';
import 'home_screen.dart';
import 'household_setup_screen.dart';

/// Screen 1: sign in with an email code.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _newAccount = false;
  bool _busy = false;
  String? _error;

  Future<void> _send() async {
    if (!_email.text.contains('@')) {
      setState(() => _error = 'Enter your email address.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await repo.sendCode(_email.text);
      setState(() => _codeSent = true);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await repo.verifyCode(_email.text, _code.text, newAccount: _newAccount);
      final h = await repo.lastHousehold();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        pipRoute(h == null ? const HouseholdSetupScreen() : HomeScreen(household: h)),
      );
    } catch (e) {
      if (!_newAccount && BillsRepository.isUnknownUser(e)) {
        // No account for this email yet: create one with a fresh code.
        try {
          await repo.startNewAccount(_email.text);
          _code.clear();
          setState(() => _newAccount = true);
        } catch (e2) {
          setState(() => _error = friendlyError(e2));
        }
        return;
      }
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: PipBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const PipMascot('pip_wave', size: 150),
                  const SizedBox(height: 12),
                  Text('Pip Flat', style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: PipColors.ink)),
                  const SizedBox(height: 6),
                  Text('Shared bills for flatmates', style: text.bodyLarge?.copyWith(color: PipColors.gray500)),
                  const SizedBox(height: 28),
                  GlassCard(
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(_newAccount ? 'Welcome to Pip Flat' : _codeSent ? 'Check your email' : 'Sign in with your email',
                              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(
                            _newAccount ? 'New here? We sent a code to ${_email.text.trim()} to create your account.' : _codeSent ? 'We sent a code to ${_email.text.trim()}.' : "We'll email you a one-time code.",
                            style: text.bodyMedium?.copyWith(color: PipColors.gray500),
                          ),
                          const SizedBox(height: 18),
                          AppTextField(
                            label: 'Email',
                            hint: 'you@example.com',
                            controller: _email,
                            enabled: !_codeSent,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            prefixIcon: const Icon(IconsaxPlusLinear.sms),
                          ),
                          if (_codeSent) ...[
                            const SizedBox(height: 12),
                            AppTextField(
                              label: 'Code',
                              hint: '1234',
                              controller: _code,
                              keyboardType: TextInputType.number,
                              autofillHints: const [AutofillHints.oneTimeCode],
                              prefixIcon: const Icon(IconsaxPlusLinear.key),
                              onFieldSubmitted: (_) => _verify(),
                            ),
                          ],
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Text(_error!, style: text.bodyMedium?.copyWith(color: PipColors.coral)),
                          ],
                          const SizedBox(height: 18),
                          PrimaryButton(
                            text: _codeSent ? 'Sign in' : 'Email me a code',
                            isLoading: _busy,
                            isFullWidth: true,
                            onPressed: () {
                              if (!_busy) _codeSent ? _verify() : _send();
                            },
                          ),
                          if (_codeSent)
                            TextButton(
                              onPressed: _busy ? null : () => setState(() {
                                _codeSent = false;
                                _newAccount = false;
                                _code.clear();
                              }),
                              child: const Text('Use a different email'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
