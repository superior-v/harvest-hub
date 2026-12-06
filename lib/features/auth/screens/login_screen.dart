import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/services/auth_service.dart';
import 'package:harvest/core/services/firestore_service.dart';
import 'package:harvest/core/services/user_preferences_service.dart';
import 'package:harvest/core/widgets/app_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();

  final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();

  bool _isLogin = true;
  bool _isLoading = false;
  bool _obscurePassword = true;
  String _selectedRole = 'donor';

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);

    return Scaffold(
      backgroundColor: AppColors.forest,
      resizeToAvoidBottomInset: false,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppOverlays.onHero,
        child: Stack(
          children: [
            // Forest ground with the furrow motif
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: AppColors.heroForestGradient),
                child: CustomPaint(painter: FurrowPainter()),
              ),
            ),
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  _buildBrandHeader(),
                  Expanded(
                    child: FadeSlideIn(
                      delay: const Duration(milliseconds: 120),
                      offset: const Offset(0, 40),
                      duration: const Duration(milliseconds: 520),
                      child: Container(
                        width: double.infinity,
                        decoration: const BoxDecoration(
                          color: AppColors.background,
                          borderRadius:
                              BorderRadius.vertical(top: Radius.circular(32)),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(
                            24,
                            24,
                            24,
                            24 + media.viewInsets.bottom + media.padding.bottom,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 430),
                              child: _buildForm(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrandHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 26),
      child: FadeSlideIn(
        offset: const Offset(0, -12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const BrandLogo(size: 44, shadow: false),
                const SizedBox(width: 12),
                Text.rich(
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
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: AnimatedSwitcher(
                duration: AppDurations.medium,
                switchInCurve: AppMotion.enter,
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topLeft,
                  children: [...previous, if (current != null) current],
                ),
                child: Column(
                  key: ValueKey(_isLogin),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isLogin ? 'Welcome back' : 'Join the harvest',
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
                      _isLogin
                          ? 'Login to continue your impact journey.'
                          : 'Create an account and start sharing with your community.',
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
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildModeToggle(),
          const SizedBox(height: 22),

          // Sign-up only: name
          AnimatedSize(
            duration: AppDurations.medium,
            curve: AppMotion.enter,
            alignment: Alignment.topCenter,
            child: _isLogin
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: _buildTextField(
                      controller: _nameController,
                      label: 'Full Name',
                      icon: Icons.person_outline_rounded,
                      textCapitalization: TextCapitalization.words,
                      autofillHints: const [AutofillHints.name],
                      validator: (value) {
                        if (!_isLogin && (value == null || value.trim().isEmpty)) {
                          return 'Please enter your name';
                        }
                        return null;
                      },
                    ),
                  ),
          ),

          _buildTextField(
            controller: _emailController,
            label: 'Email',
            icon: Icons.alternate_email_rounded,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Please enter your email';
              }
              if (!value.contains('@')) {
                return 'Please enter a valid email';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            autofillHints: [
              _isLogin ? AutofillHints.password : AutofillHints.newPassword,
            ],
            onFieldSubmitted: (_) {
              if (!_isLoading) _handleSubmit();
            },
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                onPressed: () {
                  setState(() {
                    _obscurePassword = !_obscurePassword;
                  });
                },
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Please enter your password';
              }
              if (!_isLogin && value.length < 6) {
                return 'Password must be at least 6 characters';
              }
              return null;
            },
          ),

          // Login: forgot password · Sign-up: role picker
          AnimatedSize(
            duration: AppDurations.medium,
            curve: AppMotion.enter,
            alignment: Alignment.topCenter,
            child: _isLogin
                ? Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _isLoading ? null : _handleForgotPassword,
                      child: const Text('Forgot Password?'),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: _buildRolePicker(),
                  ),
          ),

          SizedBox(height: _isLogin ? 8 : 24),
          GradientButton(
            label: _isLogin ? 'Login' : 'Create Account',
            icon: Icons.arrow_forward_rounded,
            trailingIcon: true,
            loading: _isLoading,
            onPressed: _handleSubmit,
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'or',
                  style: GoogleFonts.inter(fontSize: 12.5, color: AppColors.mediumGray),
                ),
              ),
              const Expanded(child: Divider()),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.pushReplacementNamed(context, '/role-selection');
              },
              icon: const Icon(Icons.explore_outlined, size: 19),
              label: const Text('Continue as Guest'),
            ),
          ),
        ],
      ),
    );
  }

  /// Sliding two-way switch between Login and Sign Up.
  Widget _buildModeToggle() {
    Widget tab(String label, bool login) {
      final selected = _isLogin == login;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _isLoading || selected
              ? null
              : () {
                  setState(() {
                    _isLogin = login;
                  });
                },
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: AppDurations.fast,
              style: GoogleFonts.outfit(
                fontSize: 14.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppColors.forest : AppColors.mediumGray,
              ),
              child: Text(label),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.mist,
        borderRadius: BorderRadius.circular(AppDimensions.radiusM + 2),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: AppDurations.medium,
            curve: AppMotion.enter,
            alignment: _isLogin ? Alignment.centerLeft : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusM - 2),
                  boxShadow: AppColors.subtleShadow,
                ),
              ),
            ),
          ),
          Row(children: [tab('Login', true), tab('Sign Up', false)]),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required String? Function(String?) validator,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.none,
    Iterable<String>? autofillHints,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      textInputAction: TextInputAction.next,
      autofillHints: autofillHints,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
      ),
    );
  }

  Widget _buildRolePicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select role',
          style: GoogleFonts.outfit(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 10),
        _buildRoleOption(
          'donor',
          'Donor',
          'I want to donate',
          Icons.volunteer_activism_rounded,
        ),
        _buildRoleOption(
          'recipient',
          'Recipient (NGO)',
          'I need donations',
          Icons.groups_rounded,
        ),
        _buildRoleOption(
          'farmer',
          'Farmer',
          'I need organic waste',
          Icons.agriculture_rounded,
        ),
      ],
    );
  }

  Widget _buildRoleOption(String value, String title, String subtitle, IconData icon) {
    final isSelected = _selectedRole == value;
    final roleColor = RolePalette.of(value).mid;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        haptic: true,
        pressedScale: 0.98,
        onTap: () {
          setState(() {
            _selectedRole = value;
          });
        },
        child: AnimatedContainer(
          duration: AppDurations.fast,
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isSelected ? roleColor.withValues(alpha: 0.08) : Colors.white,
            borderRadius: BorderRadius.circular(AppDimensions.radiusM),
            border: Border.all(
              color: isSelected ? roleColor : AppColors.border,
              width: isSelected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              IconBadge(icon: icon, color: roleColor, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.inter(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: GoogleFonts.inter(fontSize: 12.5, color: AppColors.slate),
                    ),
                  ],
                ),
              ),
              AnimatedSwitcher(
                duration: AppDurations.fast,
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  key: ValueKey(isSelected),
                  color: isSelected ? roleColor : AppColors.border,
                  size: 24,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      if (_isLogin) {
        final credential = await _authService.signInWithEmailPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
        );

        if (credential?.user != null) {
          final user = credential!.user!;
          String? userRole;

          try {
            final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();

            if (userDoc.exists) {
              final data = userDoc.data();
              userRole = data?['role'] as String?;
            } else {
              // Older accounts can exist in Auth without a profile doc.
              // Auto-create a minimal profile to unblock login.
              await _firestoreService.createUserProfile(
                uid: user.uid,
                email: user.email ?? _emailController.text.trim(),
                name: user.displayName ?? 'User',
                role: 'recipient',
              );
              userRole = 'recipient';
            }
          } catch (e) {
            debugPrint('Error fetching user role: $e');
          }

          // Cache session and role locally
          await UserPreferencesService.saveUserSession(
            uid: user.uid,
            email: user.email ?? _emailController.text.trim(),
            name: user.displayName,
            role: userRole,
          );

          if (mounted) {
            if (userRole != null && userRole.isNotEmpty) {
              _navigateToRoleDashboard(userRole);
            } else {
              Navigator.pushReplacementNamed(context, '/role-selection');
            }
          }
        }
      } else {
        // SIGNUP
        final user = await _authService.signUpWithEmailPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
          name: _nameController.text.trim(),
        );

        if (user != null) {
          // Create user profile in Firestore
          try {
            await _firestoreService.createUserProfile(
              uid: user.uid,
              email: _emailController.text.trim(),
              name: _nameController.text.trim(),
              role: _selectedRole,
            );
          } catch (e) {
            debugPrint('Error creating user profile: $e');
          }

          // Cache session and selected role locally
          await UserPreferencesService.saveUserSession(
            uid: user.uid,
            email: _emailController.text.trim(),
            name: _nameController.text.trim(),
            role: _selectedRole,
          );

          if (mounted) {
            _navigateToRoleDashboard(_selectedRole);
          }
        }
      }
    } catch (e) {
      debugPrint('Error: $e');

      if (mounted) {
        AppSnack.show(
          context,
          _friendlyError(e),
          type: AppSnackType.error,
          duration: const Duration(seconds: 4),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _navigateToRoleDashboard(String role) {
    String route;
    switch (role.toLowerCase()) {
      case 'donor':
        route = '/donor-dashboard';
        break;
      case 'recipient':
        route = '/recipient-dashboard';
        break;
      case 'farmer':
        route = '/recipient-dashboard';
        break;
      default:
        route = '/role-selection';
    }

    Navigator.pushReplacementNamed(context, route);
  }

  Future<void> _handleForgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      AppSnack.warning(
        context,
        'Enter a valid email first, then tap Forgot Password.',
      );
      return;
    }

    try {
      await _authService.resetPassword(email);
      if (!mounted) return;
      AppSnack.success(context, 'Password reset email sent.');
    } catch (e) {
      if (!mounted) return;
      AppSnack.error(context, _friendlyError(e));
    }
  }

  String _friendlyError(Object e) {
    final message = e.toString();
    if (message.startsWith('Exception: ')) {
      return message.replaceFirst('Exception: ', '');
    }
    return message;
  }
}
