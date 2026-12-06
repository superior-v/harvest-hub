import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/services/auth_service.dart';
import 'package:harvest/core/services/firestore_service.dart';
import 'package:harvest/core/services/user_preferences_service.dart';
import 'package:harvest/core/widgets/app_ui.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();

  Map<String, dynamic>? _userProfile;
  bool _isLoading = true;

  /// Tint follows the user's role: forest for donors, ocean for recipients,
  /// clay for farmers. Falls back to the cached role until the profile loads.
  RolePalette get _palette => RolePalette.of(
        (_userProfile?['role'] as String?) ??
            UserPreferencesService.getUserRoleSync(),
      );

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
  }

  Future<void> _loadUserProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final doc = await _firestoreService.getUserProfile(user.uid);
        if (!mounted) return;
        if (doc.exists) {
          setState(() {
            _userProfile = doc.data() as Map<String, dynamic>?;
            _isLoading = false;
          });
        } else {
          setState(() {
            _isLoading = false;
          });
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
        });
        debugPrint('Error loading profile: $e');
      }
    } else {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final palette = _palette;

    // If no user, show login prompt
    if (user == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            AppHeroHeader(
              gradient: palette.hero,
              showBack: Navigator.canPop(context),
              title: 'My Profile',
            ),
            Expanded(
              child: AppEmptyState(
                icon: Icons.person_off_outlined,
                color: palette.mid,
                title: 'Not Logged In',
                message: 'Please login to view your profile',
                actionLabel: 'Login',
                actionIcon: Icons.login_rounded,
                onAction: () {
                  Navigator.pushReplacementNamed(context, '/login');
                },
              ),
            ),
          ],
        ),
      );
    }

    // Loading state
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            AppHeroHeader(
              gradient: palette.hero,
              showBack: Navigator.canPop(context),
              title: 'My Profile',
            ),
            const Expanded(child: _ProfileSkeleton()),
          ],
        ),
      );
    }

    // Get user data
    final userData = _userProfile ??
        {
          'name': user.displayName ?? 'User',
          'email': user.email ?? 'No email',
          'role': 'User',
          'totalDonations': 0,
          'totalRequests': 0,
          'impactPoints': 0,
        };

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        onRefresh: _loadUserProfile,
        color: palette.mid,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            children: [
              // Header with Avatar + stats
              _buildProfileHeader(userData),

              Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  24,
                  20,
                  32 + MediaQuery.of(context).padding.bottom,
                ),
                child: Column(
                  children: [
                    FadeSlideIn(index: 2, child: _buildInfoSection(userData)),
                    const SizedBox(height: 24),
                    FadeSlideIn(index: 3, child: _buildSettingsSection()),
                    const SizedBox(height: 24),
                    FadeSlideIn(index: 4, child: _buildLogoutButton()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileHeader(Map<String, dynamic> userData) {
    final String userName = (userData['name'] ?? 'User').toString();
    final String userRole = (userData['role'] ?? 'User').toString();
    final palette = _palette;

    // Get creation date from Firebase user
    final user = FirebaseAuth.instance.currentUser;
    final joinedDate = user?.metadata.creationTime != null
        ? '${_getMonthName(user!.metadata.creationTime!.month)} ${user.metadata.creationTime!.year}'
        : 'Recently';

    return AppHeroHeader(
      gradient: palette.hero,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        children: [
          Row(
            children: [
              if (Navigator.canPop(context))
                HeaderIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Back',
                  onTap: () => Navigator.maybePop(context),
                ),
              const Spacer(),
              HeaderIconButton(
                icon: Icons.edit_outlined,
                tooltip: 'Edit profile',
                onTap: () => _showEditProfile(userData),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FadeSlideIn(
            child: Column(
              children: [
                AppAvatar(
                  name: userName,
                  imageUrl: user?.photoURL,
                  size: 92,
                  color: palette.bright,
                  ring: true,
                ),
                const SizedBox(height: 14),
                Text(
                  userName,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: Colors.white,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius:
                            BorderRadius.circular(AppDimensions.radiusRound),
                      ),
                      child: Text(
                        _formatRole(userRole),
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Text(
                      'Member since $joinedDate',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          FadeSlideIn(index: 1, child: _buildStatsSection(userData)),
        ],
      ),
    );
  }

  /// Three headline numbers in one translucent strip on the hero.
  Widget _buildStatsSection(Map<String, dynamic> userData) {
    num n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppDimensions.radiusL),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _buildStatCard(
                icon: Icons.volunteer_activism_rounded,
                label: 'Donations',
                value: n(userData['totalDonations']),
              ),
            ),
            _statDivider(),
            Expanded(
              child: _buildStatCard(
                icon: Icons.inbox_rounded,
                label: 'Requests',
                value: n(userData['totalRequests']),
              ),
            ),
            _statDivider(),
            Expanded(
              child: _buildStatCard(
                icon: Icons.star_rounded,
                label: 'Impact',
                value: n(userData['impactPoints']),
                // The one wheat accent on the screen
                highlight: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statDivider() => VerticalDivider(
        width: 1,
        thickness: 1,
        color: Colors.white.withValues(alpha: 0.14),
      );

  Widget _buildStatCard({
    required IconData icon,
    required String label,
    required num value,
    bool highlight = false,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedCount(
          value: value,
          style: GoogleFonts.outfit(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: highlight ? AppColors.wheat : Colors.white,
            height: 1.1,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: Colors.white.withValues(alpha: 0.7)),
            const SizedBox(width: 4),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Colors.white.withValues(alpha: 0.78),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildInfoSection(Map<String, dynamic> userData) {
    final user = FirebaseAuth.instance.currentUser;
    final verified = user?.emailVerified ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Personal Information'),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            children: [
              _buildInfoItem(
                icon: Icons.alternate_email_rounded,
                label: 'Email',
                value: user?.email ?? 'No email',
              ),
              _buildDivider(),
              _buildInfoItem(
                icon: Icons.badge_outlined,
                label: 'User ID',
                value: user?.uid.substring(0, 8) ?? 'N/A',
              ),
              _buildDivider(),
              _buildInfoItem(
                icon: Icons.verified_user_outlined,
                label: 'Email Verified',
                value: verified ? 'Yes' : 'No',
                trailing: StatusPill(
                  label: verified ? 'Verified' : 'Not verified',
                  color: verified ? AppColors.success : AppColors.warning,
                  icon: verified
                      ? Icons.check_circle_rounded
                      : Icons.error_outline_rounded,
                  dense: true,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInfoItem({
    required IconData icon,
    required String label,
    required String value,
    Widget? trailing,
  }) {
    return InfoRow(
      icon: icon,
      label: label,
      value: value,
      color: _palette.mid,
      trailing: trailing,
    );
  }

  Widget _buildSettingsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Settings'),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _buildSettingsItem(
                icon: Icons.notifications_none_rounded,
                title: 'Notifications',
                subtitle: 'Push notifications & alerts',
                onTap: () {
                  AppSnack.info(context, 'Notifications settings (Coming soon)');
                },
              ),
              _buildDivider(indent: 70),
              _buildSettingsItem(
                icon: Icons.lock_outline_rounded,
                title: 'Privacy',
                subtitle: 'Control your privacy settings',
                onTap: () {
                  AppSnack.info(context, 'Privacy settings (Coming soon)');
                },
              ),
              _buildDivider(indent: 70),
              _buildSettingsItem(
                icon: Icons.help_outline_rounded,
                title: 'Help & Support',
                subtitle: 'Get help & contact us',
                onTap: () {
                  AppSnack.info(context, 'Help & Support (Coming soon)');
                },
              ),
              _buildDivider(indent: 70),
              _buildSettingsItem(
                icon: Icons.info_outline_rounded,
                title: 'About',
                subtitle: 'App version & information',
                onTap: () {
                  _showAboutDialog();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              IconBadge(icon: icon, color: _palette.mid, size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        color: AppColors.slate,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: AppColors.faint,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDivider({double indent = 48}) {
    return Divider(height: 1, indent: indent, color: AppColors.divider);
  }

  Widget _buildLogoutButton() {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: () => _showLogoutDialog(),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.error,
          backgroundColor: AppColors.errorPale,
          side: BorderSide(color: AppColors.error.withValues(alpha: 0.25)),
          minimumSize: const Size(0, 52),
        ),
        icon: const Icon(Icons.logout_rounded, size: 19),
        label: const Text('Logout'),
      ),
    );
  }

  void _showEditProfile(Map<String, dynamic> userData) {
    final nameController = TextEditingController(text: userData['name']);
    final palette = _palette;
    var saving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom +
                MediaQuery.of(context).padding.bottom,
            left: 20,
            right: 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SheetHandle(),
              const SizedBox(height: 8),
              Text(
                'Edit Profile',
                style: GoogleFonts.outfit(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'This is the name donors and recipients see.',
                style: GoogleFonts.inter(fontSize: 13, color: AppColors.slate),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
              ),
              const SizedBox(height: 20),
              GradientButton(
                label: 'Save Changes',
                loading: saving,
                gradient: LinearGradient(colors: [palette.mid, palette.deep]),
                glowColor: palette.mid,
                onPressed: () async {
                  setSheetState(() => saving = true);
                  try {
                    final user = FirebaseAuth.instance.currentUser;
                    if (user != null) {
                      await user.updateDisplayName(nameController.text);
                      await _loadUserProfile();
                    }
                    if (context.mounted) {
                      Navigator.pop(context);
                      AppSnack.success(context, 'Profile updated successfully!');
                    }
                  } catch (e) {
                    if (context.mounted) {
                      setSheetState(() => saving = false);
                      AppSnack.error(context, 'Error updating profile: $e');
                    }
                  }
                },
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: const IconBadge(
          icon: Icons.logout_rounded,
          color: AppColors.error,
          size: 52,
        ),
        title: const Text('Logout', textAlign: TextAlign.center),
        content: const Text(
          'Are you sure you want to logout?',
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.ink,
                  ),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: () async {
                    try {
                      await _authService.signOut();
                      if (context.mounted) {
                        Navigator.pop(context); // Close dialog
                        Navigator.pushNamedAndRemoveUntil(
                          context,
                          '/login',
                          (route) => false,
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        AppSnack.error(context, 'Error logging out: $e');
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.error,
                    minimumSize: const Size(0, 48),
                  ),
                  child: const Text('Logout'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showAboutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: const BrandLogo(size: 60),
        title: const Text('About HarvestHub', textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const StatusPill(
              label: 'Version: 1.0.0',
              color: AppColors.deepGreen,
              icon: Icons.tag_rounded,
            ),
            const SizedBox(height: 14),
            const Text(
              'HarvestHub connects donors with those in need, '
              'reducing food waste and helping communities.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            Text(
              'Built with Flutter & Firebase',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 12.5, color: AppColors.mediumGray),
            ),
            const SizedBox(height: 4),
            Text(
              '© 2024 HarvestHub. All rights reserved.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 12.5, color: AppColors.mediumGray),
            ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ),
        ],
      ),
    );
  }

  String _formatRole(String role) {
    switch (role.toLowerCase()) {
      case 'donor':
        return 'Donor';
      case 'recipient':
        return 'Recipient (NGO)';
      case 'farmer':
        return 'Farmer';
      default:
        return 'User';
    }
  }

  String _getMonthName(int month) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December'
    ];
    return months[month - 1];
  }
}

/// Shape of the profile page while it loads.
class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      children: const [
        Center(child: Skeleton(width: 92, height: 92, radius: 46)),
        SizedBox(height: 16),
        Center(child: Skeleton(width: 160, height: 18)),
        SizedBox(height: 10),
        Center(child: Skeleton(width: 110, height: 12)),
        SizedBox(height: 28),
        Skeleton(height: 76, radius: 18),
        SizedBox(height: 28),
        SkeletonCard(showThumbnail: false),
        SizedBox(height: 12),
        SkeletonCard(showThumbnail: false),
      ],
    );
  }
}
