import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/surf_tokens.dart';
import '../../ui/surfeye_logo_animation.dart';

/// Splash: the animated logo plays inside a white badge (the logo's navy
/// parts need a light ground), then the v0 intro copy and "Mulai" fade in.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _introVisible = false;

  void _showIntro() {
    if (mounted) setState(() => _introVisible = true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Center(
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final d = math.min(
                        math.min(c.maxWidth, c.maxHeight),
                        340.0,
                      );
                      return Container(
                        width: d,
                        height: d,
                        padding: EdgeInsets.all(d * 0.12),
                        decoration: BoxDecoration(
                          color: SurfTokens.paper,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: SurfTokens.water.withValues(alpha: 0.18),
                              blurRadius: 40,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: Center(
                          child: SurfEyeLogoAnimation(
                            progress: reduceMotion ? 1 : null,
                            onCompleted: _showIntro,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              AnimatedOpacity(
                opacity: _introVisible || reduceMotion ? 1 : 0,
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOut,
                child: AnimatedSlide(
                  offset: _introVisible || reduceMotion
                      ? Offset.zero
                      : const Offset(0, 0.08),
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOutCubic,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CONTACT ANGLE ANALYZER',
                        style: SurfFonts.monoStyle(
                          fontSize: 12,
                          color: t.mutedForeground,
                        ).copyWith(letterSpacing: 2.4),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Ukur sudut kontak tetesan dari satu foto, lalu '
                        'klasifikasikan keterbasahan permukaanmu dalam '
                        'hitungan detik.',
                        style: textTheme.bodyLarge?.copyWith(
                          color: t.mutedForeground,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: () => context.go(Routes.home),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        child: const Text('Mulai'),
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
