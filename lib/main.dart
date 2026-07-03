import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import 'presentation/screens/rider_verification_screen.dart';
import 'presentation/screens/vendor_dashboard_screen.dart';
import 'presentation/screens/login_screen.dart';
import 'presentation/screens/buyer_checkout_screen.dart';
import 'presentation/screens/onboarding_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // We initialize Firebase here. You must run `flutterfire configure` to generate the options file.
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'RelayPay Vendor Dashboard',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF004D25), // Nomba deep green
        ),
        scaffoldBackgroundColor: Colors.white,
        textTheme: GoogleFonts.interTextTheme(
          Theme.of(context).textTheme,
        ),
        useMaterial3: true,
      ),
      routerConfig: _router,
    );
  }
}

final GoRouter _router = GoRouter(
  initialLocation: '/onboarding',
  routes: [
    GoRoute(
      path: '/onboarding',
      builder: (context, state) => const OnboardingScreen(),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: '/',
      builder: (context, state) => const VendorDashboardScreen(),
    ),
    GoRoute(
      path: '/rider',
      builder: (context, state) {
        final token = state.uri.queryParameters['token'];
        return RiderVerificationScreen(relayLinkToken: token);
      },
    ),
    GoRoute(
      path: '/pay/:orderRef',
      builder: (context, state) {
        final orderRef = state.pathParameters['orderRef']!;
        return BuyerCheckoutScreen(orderRef: orderRef);
      },
    ),
  ],
);
