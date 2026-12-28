import 'package:flutter/material.dart';
import '../../config/app_theme.dart';
import '../../config/responsive_utils.dart';
import '../../services/api_service.dart';
import '../../services/app_settings.dart';
import '../../widgets/spend_hike_logo.dart';
import '../auth/login_screen.dart';
import '../labour/labour_panel_screen.dart';
import '../../services/passcode_service.dart';
import '../auth/create_passcode_screen.dart';
import '../auth/passcode_lock_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progressAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    );

    _progressAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );

    _controller.forward();
    _navigateNext();
  }

  Future<void> _navigateNext() async {
    final isLoggedIn = ApiService.isLoggedIn || await ApiService.initSession();
    Widget targetPage;

    if (isLoggedIn) {
      final isLabour = ApiService.currentUser?.role == 'Labour';
      if (isLabour) {
        targetPage = const LabourPanelScreen();
      } else {
        final isPasscodeSet = await PasscodeService.isPasscodeConfigured();
        targetPage = isPasscodeSet
            ? const PasscodeLockScreen()
            : const CreatePasscodeScreen();
      }
    } else {
      targetPage = const LoginScreen();
    }

    // Wait only until the snappy progress animation finishes
    if (_controller.isAnimating) {
      await _controller.forward().orCancel.catchError((_) {});
    }

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => targetPage,
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 220),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppTheme.of(context);
    final isCompact = ResponsiveUtils.isCompact(context);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: isCompact ? 24.0 : 40.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Spacer(flex: 3),
                  SpendHikeLogo(
                    isVertical: true,
                    iconSize: isCompact ? 60 : 72,
                    fontSize: isCompact ? 28 : 34,
                    walletColor: colors.textPrimary,
                    arrowColor: colors.primary,
                    textColor: colors.textPrimary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    AppSettings.instance.tr('Smart Ledger. Clear Insights.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: isCompact ? 12 : 14,
                      fontWeight: FontWeight.w500,
                      color: colors.textSecondary,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const Spacer(flex: 3),
                  AnimatedBuilder(
                    animation: _progressAnimation,
                    builder: (context, _) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: _progressAnimation.value,
                          backgroundColor: colors.border,
                          valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
                          minHeight: 4,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 36),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
