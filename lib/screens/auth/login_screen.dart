import 'package:flutter/material.dart';
import '../../config/app_theme.dart';
import '../../config/responsive_utils.dart';
import '../../services/api_service.dart';
import '../../services/app_settings.dart';
import '../../services/passcode_service.dart';
import '../../widgets/auth_illusion_container.dart';
import '../../widgets/spend_hike_logo.dart';
import 'create_passcode_screen.dart';
import 'labour_login_screen.dart';

class LoginScreen extends StatefulWidget {

  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _obscurePassword = true;
  bool _isMobileAuthMode = false;
  bool _otpSent = false;
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _forgotEmailController = TextEditingController();
  final _mobileController = TextEditingController();
  final _otpController = TextEditingController();
  final _nameController = TextEditingController();

  String _tr(String text) => AppSettings.instance.tr(text);

  Future<void> _handlePostLoginNavigation([Map<String, dynamic>? userData]) async {
    final role = userData?['role']?.toString() ?? ApiService.currentUser?.role;
    if (role == 'Labour') {
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(context, '/labour-panel', (route) => false);
      return;
    }

    final isPasscodeConfigured = await PasscodeService.isPasscodeConfigured();
    if (!mounted) return;
    if (isPasscodeConfigured) {
      Navigator.pushReplacementNamed(context, '/main');
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const CreatePasscodeScreen()),
      );
    }
  }

  @override
  void dispose() {

    _emailController.dispose();
    _passwordController.dispose();
    _forgotEmailController.dispose();
    _mobileController.dispose();
    _otpController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = ResponsiveUtils.isDesktop(context);
    final isCompact = ResponsiveUtils.isCompact(context);

    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        final colors = AppTheme.of(context);
        return Scaffold(
          backgroundColor: colors.background,
          body: SafeArea(
            child: Row(
              children: [
                // Left side: Login Form
                Expanded(
                  flex: isDesktop ? 5 : 1,
                  child: AuthIllusionBackground(
                    child: Center(
                      child: ScrollConfiguration(
                        behavior: const ScrollBehavior().copyWith(scrollbars: false),
                        child: SingleChildScrollView(
                          physics: const ClampingScrollPhysics(),
                          padding: EdgeInsets.symmetric(
                            horizontal: isCompact ? 14.0 : 20.0,
                            vertical: 16.0,
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _buildHeader(),
                                const SizedBox(height: 16),
                                _buildLoginForm(),
                                const SizedBox(height: 20),
                                _buildFooter(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Right side: Fast Native Visual Showcase (Desktop only)
                if (isDesktop)
                  Expanded(
                    flex: 4,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: colors.isDark
                              ? [const Color(0xFF0A192F), const Color(0xFF0F294A)]
                              : [const Color(0xFFEFF6FF), const Color(0xFFDBEAFE)],
                        ),
                        border: Border(
                          left: BorderSide(color: colors.border),
                        ),
                      ),
                      padding: const EdgeInsets.all(48),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: colors.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.bolt_rounded, color: colors.primary, size: 18),
                                const SizedBox(width: 6),
                                Text(
                                  _tr('LIGHT & FAST LEDGER'),
                                  style: TextStyle(
                                    color: colors.primary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            _tr('Real-time Financial Control'),
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _tr('Track site expenses, manage digital ledgers, and automate financial reports seamlessly across all your devices.'),
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: 15,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 32),
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: colors.border),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                _buildFeatureRow(
                                  Icons.account_balance_wallet_outlined,
                                  _tr('Multi-Site Group Ledgers'),
                                  _tr('Real-time credit & debit tracking with role permissions'),
                                  colors,
                                ),
                                Divider(height: 24, color: colors.border),
                                _buildFeatureRow(
                                  Icons.engineering_outlined,
                                  _tr('Dihadi & Attendance Automation'),
                                  _tr('GPS site verification and instant wage calculation'),
                                  colors,
                                ),
                                Divider(height: 24, color: colors.border),
                                _buildFeatureRow(
                                  Icons.picture_as_pdf_outlined,
                                  _tr('One-Click PDF & CSV Reports'),
                                  _tr('Instant audit-ready statements and analytics'),
                                  colors,
                                ),
                              ],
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
      },
    );
  }

  Widget _buildFeatureRow(IconData icon, String title, String subtitle, AppSemanticColors colors) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: colors.primary, size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    final colors = AppTheme.of(context);
    return Column(
      children: [
        SpendHikeLogo(
          isVertical: false,
          iconSize: 36,
          fontSize: 26,
          walletColor: colors.textPrimary,
          arrowColor: colors.primary,
          textColor: colors.textPrimary,
        ),
        const SizedBox(height: 6),
        Text(
          _tr('Smart Finance Intelligence'),
          style: TextStyle(fontSize: 13, color: colors.textSecondary),
        ),
      ],
    );
  }

  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;
  String? _errorMessage;

  Widget _buildLoginForm() {
    final colors = AppTheme.of(context);
    return AuthIllusionCard(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Modern Segmented Pill Switcher
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: colors.isDark ? const Color(0xFF0B1020) : colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border.withValues(alpha: 0.6)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() {
                        _isMobileAuthMode = false;
                        _errorMessage = null;
                      }),
                      borderRadius: BorderRadius.circular(9),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: !_isMobileAuthMode ? colors.primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: !_isMobileAuthMode
                              ? [BoxShadow(color: colors.primary.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 2))]
                              : null,
                        ),
                        child: Center(
                          child: Text(
                            _tr('Email & Password'),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: !_isMobileAuthMode ? Colors.white : colors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() {
                        _isMobileAuthMode = true;
                        _errorMessage = null;
                      }),
                      borderRadius: BorderRadius.circular(9),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _isMobileAuthMode ? colors.primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: _isMobileAuthMode
                              ? [BoxShadow(color: colors.primary.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 2))]
                              : null,
                        ),
                        child: Center(
                          child: Text(
                            _tr('Mobile & OTP'),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: _isMobileAuthMode ? Colors.white : colors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_errorMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFDAD6),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFBA1A1A)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Color(0xFFBA1A1A), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: Color(0xFF93000A), fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (!_isMobileAuthMode) ...[
              _buildTextField(
                label: _tr('EMAIL ADDRESS'),
                hint: 'name@company.com',
                icon: Icons.mail_outline,
                controller: _emailController,
                validator: (val) {
                  final clean = (val ?? '').trim();
                  if (clean.isEmpty) return _tr('Please enter your email address');
                  final emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
                  if (!emailRegex.hasMatch(clean)) return _tr('Please enter a valid email address');
                  return null;
                },
              ),
              const SizedBox(height: 12),
              _buildTextField(
                label: _tr('PASSWORD'),
                hint: '••••••••',
                icon: Icons.lock_outline,
                isPassword: true,
                controller: _passwordController,
                validator: (val) {
                  final clean = (val ?? '').trim();
                  if (clean.isEmpty) return _tr('Please enter your password');
                  return null;
                },
                trailingAction: GestureDetector(
                  onTap: _showForgotPasswordDialog,
                  child: Text(
                    _tr('Forgot Password?'),
                    style: const TextStyle(color: Color(0xFF0453CD), fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _isLoading
                    ? null
                    : () async {
                        setState(() => _errorMessage = null);
                        if (!_formKey.currentState!.validate()) return;
                        setState(() => _isLoading = true);
                        final res = await ApiService.login(
                          _emailController.text.trim(),
                          _passwordController.text.trim(),
                        );
                        if (mounted) setState(() => _isLoading = false);
                        if (res['success'] == true && mounted) {
                          await _handlePostLoginNavigation(res['user']);
                        } else if (mounted) {

                          setState(() {
                            _errorMessage = _tr(res['message'] ?? 'Login failed. Please check your credentials.');
                          });
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0453CD),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 2,
                ),
                child: _isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(_tr('Login'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                          const SizedBox(width: 8),
                          const Icon(Icons.arrow_forward, size: 20),
                        ],
                      ),
              ),
            ] else ...[
              if (!_otpSent) ...[
                _buildTextField(
                  label: _tr('MOBILE NUMBER'),
                  hint: '9876543210',
                  icon: Icons.phone_android,
                  controller: _mobileController,
                  validator: (val) {
                    final clean = (val ?? '').replaceAll(RegExp(r'\D'), '');
                    if (clean.length < 10) return _tr('Please enter a valid 10-digit mobile number');
                    return null;
                  },
                ),
                const SizedBox(height: 32),
                ElevatedButton(
                  onPressed: _isLoading
                      ? null
                      : () async {
                          setState(() => _errorMessage = null);
                          if (!_formKey.currentState!.validate()) return;
                          setState(() => _isLoading = true);
                          final res = await ApiService.sendOtp(_mobileController.text.trim());
                          if (mounted) setState(() => _isLoading = false);
                          if (res['success'] == true && mounted) {
                            setState(() => _otpSent = true);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(_tr(res['message'] ?? 'OTP sent successfully! (Demo OTP: ${res['otp'] ?? '123456'})')),
                                backgroundColor: const Color(0xFF0453CD),
                              ),
                            );
                          } else if (mounted) {
                            setState(() {
                              _errorMessage = _tr(res['message'] ?? 'Failed to send OTP.');
                            });
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0453CD),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    elevation: 2,
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(_tr('Send OTP'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                            const SizedBox(width: 8),
                            const Icon(Icons.send, size: 18),
                          ],
                        ),
                ),
              ] else ...[
                Text(
                  '${_tr('OTP sent to')} +91 ${_mobileController.text.trim()}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0453CD)),
                ),
                const SizedBox(height: 16),
                _buildTextField(
                  label: _tr('6-DIGIT VERIFICATION OTP'),
                  hint: '123456',
                  icon: Icons.lock_clock,
                  controller: _otpController,
                  validator: (val) {
                    final clean = (val ?? '').trim();
                    if (clean.length != 6) return _tr('Enter the 6-digit code');
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                _buildTextField(
                  label: _tr('YOUR NAME (FOR NEW ACCOUNT)'),
                  hint: _tr('Full Name'),
                  icon: Icons.person_outline,
                  controller: _nameController,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _isLoading
                      ? null
                      : () async {
                          setState(() => _errorMessage = null);
                          if (!_formKey.currentState!.validate()) return;
                          setState(() => _isLoading = true);
                          final res = await ApiService.verifyOtp(
                            _mobileController.text.trim(),
                            _otpController.text.trim(),
                            _nameController.text.trim(),
                          );
                          if (mounted) setState(() => _isLoading = false);
                          if (res['success'] == true && mounted) {
                            await _handlePostLoginNavigation(res['user']);
                          } else if (mounted) {

                            setState(() {
                              _errorMessage = _tr(res['message'] ?? 'Invalid OTP code.');
                            });
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    elevation: 2,
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(_tr('Verify OTP & Sign In'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                            const SizedBox(width: 8),
                            const Icon(Icons.check_circle_outline, size: 20),
                          ],
                        ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => setState(() {
                    _otpSent = false;
                    _errorMessage = null;
                  }),
                  child: Text(_tr('Change Number / Resend OTP'), style: const TextStyle(color: Color(0xFF0453CD))),
                ),
              ],
            ],
            const SizedBox(height: 14),
            const Divider(color: Color(0xFFC4C6CD), height: 1),
            const SizedBox(height: 12),
            InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LabourLoginScreen()),
                );
              },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0453CD).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF0453CD).withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.engineering, size: 18, color: Color(0xFF0453CD)),
                    const SizedBox(width: 8),
                    Text(
                      _tr('Labour / Worker Login Portal →'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0453CD),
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

  Widget _buildTextField({
    required String label,
    required String hint,
    required IconData icon,
    bool isPassword = false,
    Widget? trailingAction,
    TextEditingController? controller,
    String? Function(String?)? validator,
  }) {
    final colors = AppTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
                letterSpacing: 1.2,
              ),
            ),
            if (trailingAction != null) trailingAction,
          ],
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          obscureText: isPassword && _obscurePassword,
          validator: validator,
          style: TextStyle(color: colors.textPrimary),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: colors.textMuted),
            prefixIcon: Icon(icon, color: colors.textSecondary),
            suffixIcon: isPassword
                ? IconButton(
                    icon: Icon(
                      _obscurePassword ? Icons.visibility : Icons.visibility_off,
                      color: colors.textSecondary,
                    ),
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                  )
                : null,
            filled: true,
            fillColor: colors.surfaceSubtle,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: colors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: colors.primary, width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
      ],
    );
  }

  Widget _buildFooter() {
    final colors = AppTheme.of(context);
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(_tr("Don't have an account? "), style: TextStyle(color: colors.textSecondary)),
            GestureDetector(
              onTap: () => Navigator.pushReplacementNamed(context, '/signup'),
              child: Text(
                _tr('Create an Account'),
                style: TextStyle(color: colors.primary, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 20,
            children: [
              _buildFooterLink(_tr('Privacy Policy'), _showPrivacyPolicyDialog),
              _buildFooterLink(_tr('Terms of Service'), _showTermsDialog),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFooterLink(String text, VoidCallback onTap) {
    final colors = AppTheme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: colors.primary,
          decoration: TextDecoration.underline,
          decorationColor: colors.primary,
        ),
      ),
    );
  }

  // ─── Dialogs ─────────────────────────────────────────────────────────────────

  void _showForgotPasswordDialog() {
    final colors = AppTheme.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.lock_reset, color: colors.primary),
            const SizedBox(width: 10),
            Text(_tr('Forgot Password'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: colors.textPrimary)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _tr('Enter your registered email address. We will send you a link to reset your password.'),
              style: TextStyle(color: colors.textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _forgotEmailController,
              keyboardType: TextInputType.emailAddress,
              style: TextStyle(color: colors.textPrimary),
              decoration: InputDecoration(
                labelText: _tr('Email Address'),
                labelStyle: TextStyle(color: colors.textSecondary),
                prefixIcon: Icon(Icons.mail_outline, color: colors.primary),
                filled: true,
                fillColor: colors.surfaceSubtle,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: colors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: colors.primary, width: 2),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_tr('Cancel'), style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              final email = _forgotEmailController.text.trim();
              if (email.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(_tr('Please enter your email address')),
                    backgroundColor: Colors.red.shade700,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                return;
              }

              Navigator.pop(ctx);
              
              // Show sending indicator
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Row(
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      Text(_tr('Sending reset link...')),
                    ],
                  ),
                  backgroundColor: colors.primary,
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 2),
                ),
              );

              final res = await ApiService.forgotPassword(email);

              if (!mounted) return;
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Row(
                    children: [
                      Icon(
                        res['success'] == true ? Icons.check_circle : Icons.error_outline,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _tr(res['message'] ?? (res['success'] == true ? 'Reset email sent!' : 'Failed to send reset email')),
                        ),
                      ),
                    ],
                  ),
                  backgroundColor: res['success'] == true ? const Color(0xFF10b981) : Colors.red.shade700,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: Text(_tr('Send Reset Link')),
          ),
        ],
      ),
    );
  }



  void _showPrivacyPolicyDialog() {
    _showPolicyDialog(
      title: 'Privacy Policy',
      icon: Icons.privacy_tip_outlined,
      content: '''SpendHike is committed to protecting your privacy.

1. DATA COLLECTION
We collect personal information such as name, email, mobile number, and financial transaction data that you voluntarily provide.

2. DATA USAGE
Your data is used to provide and improve the SpendHike service, generate financial reports, and send relevant notifications.

3. DATA SECURITY
All data is encrypted using AES-256 encryption. We never sell your personal data to third parties.

4. DATA RETENTION
Your data is retained as long as your account is active. You may request deletion at any time.

5. COOKIES
We use minimal cookies for session management and security purposes only.

6. CONTACT US
For privacy concerns, email: privacy@spendhike.com

Last updated: August 2026''',
    );
  }

  void _showTermsDialog() {
    _showPolicyDialog(
      title: 'Terms of Service',
      icon: Icons.gavel_outlined,
      content: '''Welcome to SpendHike. By using this app, you agree to the following terms:

1. ACCEPTANCE
By accessing SpendHike, you agree to be bound by these Terms of Service and applicable laws.

2. USE LICENSE
SpendHike grants you a limited, non-exclusive license to use the application for personal or business financial tracking.

3. DISCLAIMER
SpendHike provides financial tracking tools and is not a licensed financial advisor. Always consult a professional for financial decisions.

4. LIMITATIONS
SpendHike is not liable for any indirect, incidental, or consequential damages arising from use of the service.

5. ACCOUNT RESPONSIBILITY
You are responsible for maintaining the confidentiality of your account credentials.

6. MODIFICATIONS
SpendHike reserves the right to modify these terms at any time with prior notice.

7. GOVERNING LAW
These terms are governed by the laws of India.

Contact: legal@spendhike.com
Last updated: August 2026''',
    );
  }

  void _showPolicyDialog({
    required String title,
    required IconData icon,
    required String content,
  }) {
    final colors = AppTheme.of(context);
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500, maxHeight: 600),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: colors.surfaceSubtle,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                ),
                child: Row(
                  children: [
                    Icon(icon, color: colors.primary, size: 28),
                    const SizedBox(width: 12),
                    Text(
                      title,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: colors.textPrimary),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(Icons.close, color: colors.textSecondary),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    content,
                    style: TextStyle(fontSize: 14, color: colors.textSecondary, height: 1.6),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('I Understand'),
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
