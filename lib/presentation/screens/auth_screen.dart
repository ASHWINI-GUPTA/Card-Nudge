import 'dart:math' as math;

import 'package:card_nudge/helper/app_localizations_extension.dart';
import 'package:card_nudge/presentation/theme/app_snack_bar.dart';
import 'package:card_nudge/presentation/theme/app_theme.dart';
import 'package:card_nudge/services/navigation_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/svg.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/supabase_provider.dart';
import '../providers/user_provider.dart';
import '../widgets/credit_card_color_dot_indicator.dart';

/// Welcome / sign-in. A due ring is the hero: the app's whole promise in one
/// picture. Spec: docs/redesign (screen 01).
class AuthScreen extends ConsumerWidget {
  const AuthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supabaseProvider = ref.watch(supabaseServiceProvider);

    ref.listen<AsyncValue<AuthState>>(authStateChangesProvider, (
      previous,
      next,
    ) {
      next.when(
        data: (authState) {
          if (authState.session != null) {
            NavigationService.goToRoute(context, '/sync');
          }
        },
        error: (error, stack) {
          ScaffoldMessenger.of(context).showSnackBar(
            AppSnackBar(
              content: Text(context.l10n.authError(error.toString())),
            ),
          );
        },
        loading: () {
          CreditCardColorDotIndicator();
        },
      );
    });

    final c = context.colors;
    final t = context.text;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.35),
            radius: 0.95,
            colors: [c.primary.withValues(alpha: 0.16), c.surface],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: IntrinsicHeight(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Image.asset(
                                'assets/icons/card_nudge.png',
                                width: 52,
                                height: 52,
                                semanticLabel: 'Card Nudge logo',
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Card Nudge',
                                style: t.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          Expanded(
                            child: Align(
                              alignment: const Alignment(0, 0.6),
                              child: SizedBox(
                                width: double.infinity,
                                height: 270,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    const Center(child: _DueRing()),
                                    Positioned(
                                      left: 0,
                                      top: 22,
                                      child: _OutlinedChip(
                                        icon: Icons.check_rounded,
                                        label: 'Paid on time',
                                        color: context.status.success,
                                      ),
                                    ),
                                    Positioned(
                                      right: 0,
                                      bottom: 18,
                                      child: _OutlinedChip(
                                        icon: Icons.sms_outlined,
                                        label: 'Bill detected',
                                        color: c.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 28),
                          Text(
                            "Know what's due.\nBefore it's late.",
                            style: t.displaySmall?.copyWith(
                              color: c.onSurface,
                              height: 1.12,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Every card and bill in one calm place.',
                            style: t.bodyLarge?.copyWith(
                              color: c.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 24),
                          _OAuthButton(
                            onPressed: () async {
                              try {
                                await supabaseProvider.signInWithGoogle();
                              } catch (e) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  AppSnackBar(
                                    content: Text(
                                      context.l10n.googleSignInFailed(
                                        e.toString(),
                                      ),
                                    ),
                                  ),
                                );
                              }
                            },
                            icon: SvgPicture.asset(
                              'assets/icons/google_icon.svg',
                              width: 22,
                              height: 22,
                              semanticsLabel: 'Google',
                            ),
                            text: 'Continue with Google',
                          ),
                          const SizedBox(height: 4),
                          Center(
                            child: TextButton(
                              onPressed: () async {
                                await ref
                                    .read(userProvider.notifier)
                                    .enableDemoMode();
                                if (context.mounted) {
                                  NavigationService.goToRoute(context, '/sync');
                                }
                              },
                              child: const Text('Explore the demo first'),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.lock_outline,
                                  size: 14,
                                  color: c.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Bank messages stay on your phone',
                                    style: t.bodySmall?.copyWith(
                                      color: c.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          const _Footer(),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _OutlinedChip extends StatelessWidget {
  const _OutlinedChip({
    required this.icon,
    required this.label,
    required this.color,
  });
  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainer.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: context.colors.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: context.text.labelMedium?.copyWith(
              fontWeight: FontWeight.w500,
              color: context.colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// The hero: a ring that sweeps to "78% of the cycle gone", amount in the
/// middle, urgency pill below it.
class _DueRing extends StatelessWidget {
  const _DueRing();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 0.78),
      duration: const Duration(milliseconds: 1400),
      curve: AppMotion.emphasizedDecelerate,
      builder: (context, v, _) {
        return SizedBox(
          width: 236,
          height: 236,
          child: CustomPaint(
            painter: _RingPainter(
              progress: v,
              track: c.surfaceContainerHighest,
              color: c.primary,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Next due',
                    style: t.labelLarge?.copyWith(color: c.onSurfaceVariant),
                  ),
                  const SizedBox(height: 4),
                  Text('₹48,320', style: t.displayMedium),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: context.status.warningContainer,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Text(
                      'in 3 days',
                      style: t.labelLarge?.copyWith(
                        color: context.status.onWarningContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.track,
    required this.color,
  });
  final double progress;
  final Color track, color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 18.0;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final base =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    final arc =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = color;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}

class _OAuthButton extends StatelessWidget {
  const _OAuthButton({
    required this.onPressed,
    required this.icon,
    required this.text,
  });
  final VoidCallback onPressed;
  final Widget icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(double.infinity, 56),
        shape: const StadiumBorder(),
        foregroundColor: context.colors.onSurface,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelLarge?.copyWith(fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final style = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FutureBuilder<PackageInfo>(
          future: PackageInfo.fromPlatform(),
          builder:
              (context, snap) => Text(
                snap.hasData ? 'v${snap.data!.version}' : '',
                style: style,
              ),
        ),
        Text('  ·  ', style: style),
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () async {
            final url = Uri.parse(
              'https://github.com/ASHWINI-GUPTA/Card-Nudge',
            );
            if (await canLaunchUrl(url)) {
              await launchUrl(url, mode: LaunchMode.externalApplication);
            } else {
              await launchUrl(url, mode: LaunchMode.inAppBrowserView);
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Text('Open source', style: style),
          ),
        ),
      ],
    );
  }
}
