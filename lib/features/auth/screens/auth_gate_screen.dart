import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/services/user_preferences_service.dart';
import 'package:harvest/core/widgets/app_ui.dart';

/// Smart Route Guard & Animated Splash Auth Gate.
///
/// Picks up exactly where the native launch screen leaves off (same forest
/// ground, same mark, same position), then brings in the wordmark while it
/// resolves auth state and the locally cached role.
class AuthGateScreen extends StatefulWidget {
  const AuthGateScreen({super.key});

  @override
  State<AuthGateScreen> createState() => _AuthGateScreenState();
}

class _AuthGateScreenState extends State<AuthGateScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  // The mark is already on screen from the native splash, so it only
  // settles slightly; the text and progress line are what arrive.
  late final Animation<double> _markScale = Tween(begin: 1.0, end: 1.06).animate(
    CurvedAnimation(parent: _c, curve: const Interval(0, 0.55, curve: Curves.easeOutCubic)),
  );
  late final Animation<double> _furrows = CurvedAnimation(
    parent: _c,
    curve: const Interval(0, 0.6, curve: Curves.easeOut),
  );
  late final Animation<double> _word = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.18, 0.62, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _tagline = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.36, 0.8, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _progress = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.55, 1, curve: Curves.easeOut),
  );

  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _c.forward();

    // Start resolution and guarantee the splash is visible for ~1.8s
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startSplashAndRoute();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _startSplashAndRoute() async {
    // Run route resolution and minimum splash duration in parallel
    final results = await Future.wait([
      _resolveTargetRoute(),
      Future.delayed(const Duration(milliseconds: 1800)),
    ]);

    final targetRoute = results[0] as String;
    _navigateTo(targetRoute);
  }

  Future<String> _resolveTargetRoute() async {
    try {
      // 1. Check current Firebase Auth user
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        return '/login';
      }

      // 2. Check locally cached role first (instant)
      final cachedRole = UserPreferencesService.getUserRoleSync() ??
          await UserPreferencesService.getUserRole().timeout(
            const Duration(milliseconds: 800),
            onTimeout: () => null,
          );

      if (cachedRole != null && cachedRole.isNotEmpty) {
        debugPrint('🚀 Fast-routing with cached role: $cachedRole');
        return UserPreferencesService.getDashboardRouteForRole(cachedRole);
      }

      // 3. Role is not in local cache -> fetch from Firestore with timeout
      debugPrint('🔍 Local role cache miss. Querying Firestore for uid: ${user.uid}');
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get()
          .timeout(const Duration(seconds: 2));

      if (doc.exists) {
        final data = doc.data();
        final role = data?['role'] as String?;

        if (role != null && role.isNotEmpty) {
          await UserPreferencesService.saveUserRole(role);
          return UserPreferencesService.getDashboardRouteForRole(role);
        }
      }

      return '/role-selection';
    } catch (e) {
      debugPrint('❌ Error resolving user on launch: $e');
      return '/login';
    }
  }

  void _navigateTo(String route) {
    if (!mounted || _navigated) return;
    _navigated = true;
    Navigator.pushReplacementNamed(context, route);
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppOverlays.onDark,
      child: Scaffold(
        // Same colour as android/.../values/colors.xml › launch_background
        backgroundColor: const Color(0xFF16432A),
        body: Stack(
          fit: StackFit.expand,
          children: [
            FadeTransition(
              opacity: _furrows,
              child: const CustomPaint(painter: FurrowPainter()),
            ),

            // The mark: dead centre, the same size as on the native splash.
            Center(
              child: ScaleTransition(
                scale: _markScale,
                child: Image.asset(
                  'assets/images/logo.png',
                  width: 165,
                  height: 165,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.eco_rounded,
                    size: 96,
                    color: AppColors.wheat,
                  ),
                ),
              ),
            ),

            // Wordmark and tagline arrive beneath it.
            Align(
              alignment: const Alignment(0, 0.42),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Rise(
                    animation: _word,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Harvest'),
                          TextSpan(
                            text: 'Hub',
                            style: GoogleFonts.outfit(color: AppColors.wheat),
                          ),
                        ],
                      ),
                      style: GoogleFonts.outfit(
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _Rise(
                    animation: _tagline,
                    child: Text(
                      'Connecting donors, farmers & communities',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // A slim indeterminate line instead of a spinner.
            Align(
              alignment: const Alignment(0, 0.86),
              child: FadeTransition(
                opacity: _progress,
                child: SizedBox(
                  width: 120,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      backgroundColor: Colors.white.withValues(alpha: 0.14),
                      valueColor:
                          const AlwaysStoppedAnimation<Color>(AppColors.wheat),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Rise extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;

  const _Rise({required this.animation, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) => Opacity(
        opacity: animation.value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - animation.value)),
          child: child,
        ),
      ),
    );
  }
}
