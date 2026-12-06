import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/services/user_preferences_service.dart';
import 'package:harvest/core/widgets/app_ui.dart';

class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key});

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  bool _isSavingRole = false;

  /// The role whose card was tapped, so only that card shows the spinner.
  String? _pendingRole;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppOverlays.onHero,
        child: Column(
          children: [
            AppHeroHeader(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 30),
              child: FadeSlideIn(
                offset: const Offset(0, -12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const BrandLogo(size: 44, shadow: false),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'HarvestHub',
                              style: GoogleFonts.outfit(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                color: Colors.white,
                                height: 1.1,
                              ),
                            ),
                            Text(
                              'Connect. Share. Impact.',
                              style: GoogleFonts.inter(
                                fontSize: 12.5,
                                color: Colors.white.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 26),
                    Text(
                      'Select Your Role',
                      style: GoogleFonts.outfit(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.7,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Pick how you will use HarvestHub. This sets up your home screen.',
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        color: Colors.white.withValues(alpha: 0.78),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  24,
                  20,
                  24 + MediaQuery.of(context).padding.bottom,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      children: [
                        FadeSlideIn(
                          index: 1,
                          child: _buildRoleCard(
                            role: 'donor',
                            title: 'Donor',
                            subtitle: 'I want to donate items',
                            detail: 'Post surplus food and goods, track pickups',
                            icon: Icons.volunteer_activism_rounded,
                            onTap: () async {
                              await _handleRoleSelection('donor', '/donor-dashboard');
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        FadeSlideIn(
                          index: 2,
                          child: _buildRoleCard(
                            role: 'recipient',
                            title: 'Recipient (NGO)',
                            subtitle: 'I need donations',
                            detail: 'Browse what is nearby and request it',
                            icon: Icons.groups_rounded,
                            onTap: () async {
                              await _handleRoleSelection(
                                  'recipient', '/recipient-dashboard');
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        FadeSlideIn(
                          index: 3,
                          child: _buildRoleCard(
                            role: 'farmer',
                            title: 'Farmer',
                            subtitle: 'I need organic waste',
                            detail: 'Collect food scraps for compost and feed',
                            icon: Icons.agriculture_rounded,
                            onTap: () async {
                              await _handleRoleSelection(
                                  'farmer', '/recipient-dashboard');
                            },
                          ),
                        ),
                        const SizedBox(height: 20),
                        FadeSlideIn(
                          index: 4,
                          child: TextButton.icon(
                            onPressed: _isSavingRole
                                ? null
                                : () {
                                    Navigator.pushReplacementNamed(
                                        context, '/recipient-dashboard');
                                  },
                            icon: const Icon(Icons.explore_outlined, size: 19),
                            label: const Text('Continue as Guest'),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.slate,
                              minimumSize: const Size(0, 48),
                            ),
                          ),
                        ),
                      ],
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

  Future<void> _handleRoleSelection(String role, String route) async {
    if (_isSavingRole) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, route);
      return;
    }

    setState(() {
      _isSavingRole = true;
      _pendingRole = role;
    });

    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'uid': user.uid,
        'email': user.email ?? '',
        'name': user.displayName ?? 'User',
        'role': role,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Cache the role and session info locally for fast launches
      await UserPreferencesService.saveUserSession(
        uid: user.uid,
        email: user.email,
        name: user.displayName,
        role: role,
      );

      if (!mounted) return;
      Navigator.pushReplacementNamed(context, route);
    } catch (e) {
      if (!mounted) return;
      AppSnack.error(context, 'Failed to save role. Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _isSavingRole = false;
          _pendingRole = null;
        });
      }
    }
  }

  Widget _buildRoleCard({
    required String role,
    required String title,
    required String subtitle,
    required String detail,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final palette = RolePalette.of(role);
    final saving = _pendingRole == role;
    final dimmed = _isSavingRole && !saving;

    return AnimatedOpacity(
      duration: AppDurations.fast,
      opacity: dimmed ? 0.45 : 1,
      child: Pressable(
        haptic: true,
        onTap: _isSavingRole ? null : onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppDimensions.radiusL + 2),
            border: Border.all(
              color: saving ? palette.mid : AppColors.border,
              width: saving ? 1.6 : 1,
            ),
            boxShadow: AppColors.subtleShadow,
          ),
          child: Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  gradient: palette.hero,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(icon, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.outfit(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.slate,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      detail,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: AppColors.mediumGray,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 36,
                height: 36,
                child: AnimatedSwitcher(
                  duration: AppDurations.fast,
                  child: saving
                      ? Padding(
                          key: const ValueKey('saving'),
                          padding: const EdgeInsets.all(7),
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            valueColor: AlwaysStoppedAnimation(palette.mid),
                          ),
                        )
                      : Container(
                          key: const ValueKey('arrow'),
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: palette.pale,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            color: palette.mid,
                            size: 19,
                          ),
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
