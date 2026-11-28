import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nestcore_flutter/nestcore_flutter.dart';
import 'package:orbitnest_ui_kit/orbitnest_ui_kit.dart';

import 'app/pip_colors.dart';
import 'data/bills_repository.dart';
import 'screens/household_setup_screen.dart';
import 'screens/home_screen.dart';
import 'screens/sign_in_screen.dart';
import 'widgets/glass.dart';

late final BillsRepository repo;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The project's address and public (anon) key come from .env only.
  await EnvConfig.initialize();
  repo = BillsRepository(NestCoreClient.create());
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent));
  runApp(const PipFlatApp());
}

class PipFlatApp extends StatelessWidget {
  const PipFlatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return DesignSystemScope(
      designSystem: const DesignSystemConfig(radius: RadiusPreset.xl),
      child: MaterialApp(
        title: 'Pip Flat',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.createTheme(isDarkMode: false, colorOverrides: PipColors.overrides),
        home: const StartGate(),
      ),
    );
  }
}

/// Signed out → sign in. Signed in → last household, or create/join.
class StartGate extends StatefulWidget {
  const StartGate({super.key});
  @override
  State<StartGate> createState() => _StartGateState();
}

class _StartGateState extends State<StartGate> {
  @override
  void initState() {
    super.initState();
    _route();
  }

  Future<void> _route() async {
    Widget next = const SignInScreen();
    if (await repo.restoreSession()) {
      try {
        final h = await repo.lastHousehold();
        next = h == null ? const HouseholdSetupScreen() : HomeScreen(household: h);
      } catch (_) {
        next = const SignInScreen();
      }
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(pipRoute(next));
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: PipBackdrop(child: Center(child: ThreeDotsLoader(color: PipColors.peaDark, dotSize: 10))),
    );
  }
}
