import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/widgets/app_ui.dart';
import 'package:harvest/core/services/user_preferences_service.dart';
import 'package:harvest/features/auth/screens/auth_gate_screen.dart';
import 'package:harvest/features/auth/screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'features/donor/screens/donor_dashboard_screen.dart';
import 'package:harvest/features/recipient/screens/recipient_dashboard_screen.dart';
import 'package:harvest/features/donor/screens/post_donation_screen.dart';
import 'package:harvest/features/donor/screens/donation_tracking_screen.dart';
import 'package:harvest/features/recipient/screens/requests_screen.dart';
import 'package:harvest/features/auth/screens/role_selection_screen.dart';
import 'features/profile/screens/profile_screen.dart';
import 'package:harvest/features/donor/screens/map_view_screen.dart';

import 'package:harvest/core/theme/app_theme.dart';

// Remove or comment out this line if firebase_options.dart doesn't exist:
// import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(AppOverlays.onLight);

  try {
    // Initialize Firebase
    await Firebase.initializeApp();
    debugPrint('✅ Firebase initialized successfully');
  } catch (e) {
    debugPrint('❌ Firebase initialization error: $e');
  }

  // Initialize local persistent cache for user role and session
  await UserPreferencesService.init();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'HarvestHub',
      theme: AppTheme.lightTheme,
      initialRoute: '/',
      routes: {
        '/': (context) => const AuthGateScreen(),
        '/login': (context) => const LoginScreen(),
        '/home': (context) => HomeScreen(), // Remove 'const' here
        '/role-selection': (context) => const RoleSelectionScreen(),
        '/donor-dashboard': (context) => const DonorDashboardScreen(),
        '/recipient-dashboard': (context) => const RecipientDashboardScreen(),
        '/post-donation': (context) => const PostDonationScreen(),
        '/donation-tracking': (context) => const DonationTrackingScreen(),
        '/requests': (context) => const RequestsScreen(),
        '/profile': (context) => const ProfileScreen(),
        '/map-view': (context) => const MapViewScreen(),
      },
      onUnknownRoute: (settings) {
        debugPrint('⚠️ Unknown route requested: ${settings.name}');
        return MaterialPageRoute(
          builder: (context) => Scaffold(
            backgroundColor: AppColors.background,
            body: SafeArea(
              child: AppEmptyState(
                icon: Icons.explore_off_outlined,
                color: AppColors.warning,
                title: 'Page not found',
                message: 'Route not found: ${settings.name}',
                actionLabel: 'Go to Login',
                actionIcon: Icons.login_rounded,
                onAction: () => Navigator.pushNamedAndRemoveUntil(
                  context,
                  '/login',
                  (route) => false,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
