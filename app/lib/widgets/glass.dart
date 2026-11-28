import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:orbitnest_ui_kit/orbitnest_ui_kit.dart';

import '../app/pip_colors.dart';

/// Soft gradient canvas with Pip's bokeh circles floating on it.
class PipBackdrop extends StatelessWidget {
  const PipBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [PipColors.peaPale, Color(0xFFF6F4FF), PipColors.violetSoft],
        ),
      ),
      child: BokehBackground(
        seed: 7,
        circleCount: 10,
        colors: const [PipColors.pea, PipColors.violet, PipColors.cyan, PipColors.amber],
        child: child,
      ),
    );
  }
}

/// Apple-style frosted card: translucent white over a blur, thin light border.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 26,
    this.onTap,
    this.tint,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return ClipRRect(
      borderRadius: shape,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Material(
          color: (tint ?? Colors.white).withValues(alpha: 0.58),
          shape: RoundedRectangleBorder(
            borderRadius: shape,
            side: BorderSide(color: Colors.white.withValues(alpha: 0.85), width: 1),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: shape,
            splashColor: PipColors.pea.withValues(alpha: 0.12),
            highlightColor: Colors.white.withValues(alpha: 0.2),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Frosted top bar used by every screen instead of a Material AppBar.
class GlassBar extends StatelessWidget {
  const GlassBar({super.key, required this.title, this.leading, this.trailing, this.subtitle});
  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: GlassCard(
        radius: 22,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            if (leading != null) leading! else const SizedBox(width: 8),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: PipColors.gray900)),
                  if (subtitle != null)
                    Text(subtitle!, style: text.bodySmall?.copyWith(color: PipColors.gray500)),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Round frosted icon button for bars.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({super.key, required this.icon, required this.onTap, this.tooltip});
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? '',
      child: Material(
        color: Colors.white.withValues(alpha: 0.7),
        shape: CircleBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.9))),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(10), child: Icon(icon, size: 22, color: PipColors.gray900)),
        ),
      ),
    );
  }
}

/// Pip's mascot art (copied SVGs from Pip's assets/mascots).
class PipMascot extends StatelessWidget {
  const PipMascot(this.name, {super.key, this.size = 120});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) =>
      SvgPicture.asset('assets/mascots/$name.svg', width: size, height: size);
}

/// Money in minor units, shown with two decimals.
String money(int cents) {
  final neg = cents < 0;
  final v = cents.abs();
  final whole = (v ~/ 100).toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  final frac = (v % 100).toString().padLeft(2, '0');
  return '${neg ? '-' : ''}$whole.$frac';
}

/// A balance that counts up from its previous value.
class CountUpMoney extends StatelessWidget {
  const CountUpMoney({super.key, required this.cents, this.style, this.signed = false});
  final int cents;
  final TextStyle? style;
  final bool signed;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: cents.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) {
        final c = v.round();
        final prefix = signed && c > 0 ? '+' : '';
        return Text('$prefix${money(c)}', style: style);
      },
    );
  }
}

/// Soft spring-in for something that just appeared (a new bill).
class SpringIn extends StatelessWidget {
  const SpringIn({super.key, required this.child, this.enabled = true});
  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.elasticOut,
      builder: (_, t, c) => Transform.scale(
        scale: 0.85 + 0.15 * t,
        child: Opacity(opacity: t.clamp(0, 1).toDouble(), child: c),
      ),
      child: child,
    );
  }
}

/// Initials avatar from the UI kit, coloured per member.
Widget memberAvatar(String label, int index, {double size = 40}) {
  const colors = AvatarColor.values;
  final initials = label.trim().isEmpty ? '?' : label.trim().substring(0, 1).toUpperCase();
  return AppAvatar(initials: initials, size: size, color: colors[index % colors.length]);
}

/// Smooth fade + slide page transition used for every push.
Route<T> pipRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 420),
    reverseTransitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (_, a, _, child) {
      final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(curved),
          child: child,
        ),
      );
    },
  );
}
