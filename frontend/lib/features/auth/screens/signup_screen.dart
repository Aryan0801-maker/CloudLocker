import 'package:flutter/material.dart';
import '../../../shared/widgets/error_snackbar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/loading_overlay.dart';
import '../providers/auth_provider.dart';

class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  static final _emailRegex =
      RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

    ref.listen<AuthState>(authProvider, (previous, next) {
      if (next.status == AuthStatus.authenticated) {
        context.go('/dashboard');
      } else if (next.error != null && next.error != previous?.error) {
        showTimedSnackBar(context, 
          SnackBar(
            content: Text(next.error!),
            backgroundColor: AppColors.error,
          ),
        );
      }
    });

    return Scaffold(
      body: LoadingOverlay(
        isLoading: authState.status == AuthStatus.loading,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            color: AppColors.backgroundDark,
          ),
          child: Stack(
            children: [
              // Background wave decoration
              _buildBackgroundWaves(),
              // Main content
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: constraints.maxHeight),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: MediaQuery.of(context).size.width > 600 ? 48.0 : 32.0,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 480),
                              // Hugs its content so short screens scroll
                              // instead of overflowing.
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                        const SizedBox(height: 50),
                        // Logo
                        _buildLogo()
                            .animate()
                            .scale(duration: 500.ms, curve: Curves.easeOutBack),
                        const SizedBox(height: 16),
                        // App name
                        _buildAppName().animate().fadeIn(delay: 200.ms),
                        const SizedBox(height: 6),
                        // Tagline
                        Text(
                          'Secure. Private. Accessible.',
                          style: TextStyle(
                            color: AppColors.primary.withValues(alpha: 0.7),
                            fontSize: 13,
                            letterSpacing: 0.5,
                          ),
                        ).animate().fadeIn(delay: 300.ms),
                        const SizedBox(height: 36),
                        // Header
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Create Your Account',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ).animate().fadeIn(delay: 350.ms),
                        const SizedBox(height: 4),
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Get started with your secure cloud storage',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                        ).animate().fadeIn(delay: 400.ms),
                        const SizedBox(height: 28),
                        // Form
                        Form(
                          key: _formKey,
                          child: Column(
                            children: [
                              _buildTextField(
                                controller: _nameController,
                                hint: 'Full Name',
                                icon: Icons.person_outline,
                                validator: (val) =>
                                    val == null || val.trim().isEmpty
                                        ? 'Name required'
                                        : null,
                              )
                                  .animate()
                                  .fadeIn(delay: 450.ms)
                                  .slideX(begin: -0.05, end: 0),
                              const SizedBox(height: 16),
                              _buildTextField(
                                controller: _emailController,
                                hint: 'Email Address',
                                icon: Icons.email_outlined,
                                keyboardType: TextInputType.emailAddress,
                                validator: (val) {
                                  if (val == null || val.trim().isEmpty) {
                                    return 'Email required';
                                  }
                                  if (val.trim().length > 254) {
                                    return 'Email is too long';
                                  }
                                  if (val.contains('..')) {
                                    return 'Email contains consecutive dots';
                                  }
                                  if (!_emailRegex.hasMatch(val.trim())) {
                                    return 'Enter a valid email address';
                                  }
                                  return null;
                                },
                              )
                                  .animate()
                                  .fadeIn(delay: 500.ms)
                                  .slideX(begin: 0.05, end: 0),
                              const SizedBox(height: 16),
                              _buildTextField(
                                controller: _passwordController,
                                hint: 'Password',
                                icon: Icons.lock_outline,
                                obscureText: _obscurePassword,
                                showToggle: true,
                                onToggle: () => setState(
                                    () => _obscurePassword = !_obscurePassword),
                                validator: (val) {
                                  if (val == null || val.isEmpty) {
                                    return 'Password required';
                                  }
                                  if (val.length < 8) {
                                    return 'At least 8 characters';
                                  }
                                  if (!RegExp(r'[A-Z]').hasMatch(val)) {
                                    return 'Need an uppercase letter';
                                  }
                                  if (!RegExp(r'[a-z]').hasMatch(val)) {
                                    return 'Need a lowercase letter';
                                  }
                                  if (!RegExp(r'[0-9]').hasMatch(val)) {
                                    return 'Need a digit';
                                  }
                                  return null;
                                },
                              )
                                  .animate()
                                  .fadeIn(delay: 550.ms)
                                  .slideX(begin: -0.05, end: 0),
                              const SizedBox(height: 16),
                              _buildTextField(
                                controller: _confirmPasswordController,
                                hint: 'Confirm Password',
                                icon: Icons.lock_outline,
                                obscureText: _obscureConfirmPassword,
                                showToggle: true,
                                onToggle: () => setState(() =>
                                    _obscureConfirmPassword =
                                        !_obscureConfirmPassword),
                                validator: (val) {
                                  if (val == null || val.isEmpty) {
                                    return 'Please confirm your password';
                                  }
                                  if (val != _passwordController.text) {
                                    return 'Passwords do not match';
                                  }
                                  return null;
                                },
                              )
                                  .animate()
                                  .fadeIn(delay: 600.ms)
                                  .slideX(begin: 0.05, end: 0),
                            ],
                          ),
                        ),
                        const SizedBox(height: 32),
                        // Signup button
                        _buildPrimaryButton(
                          text: 'Sign Up',
                          onPressed: () {
                            if (_formKey.currentState!.validate()) {
                              ref.read(authProvider.notifier).register(
                                    _nameController.text.trim(),
                                    _emailController.text.trim(),
                                    _passwordController.text,
                                    null,
                                  );
                            }
                          },
                        )
                            .animate()
                            .fadeIn(delay: 650.ms)
                            .slideY(begin: 0.1, end: 0),
                        const SizedBox(height: 28),
                        // Bottom link
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              'Already have an account?  ',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 14,
                              ),
                            ),
                            GestureDetector(
                              onTap: () => context.pop(),
                              child: const Text(
                                'Log In',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ).animate().fadeIn(delay: 700.ms),
                        const SizedBox(height: 32),
                      ],
                              ), // Column
                            ), // ConstrainedBox (maxWidth 480)
                          ), // Center
                        ), // Padding
                      ), // ConstrainedBox (minHeight)
                    ); // SingleChildScrollView
                  },
                ), // LayoutBuilder
              ), // SafeArea
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBackgroundWaves() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: 250,
      child: CustomPaint(
        painter: _WavePainter(),
        size: Size.infinite,
      ),
    );
  }

  Widget _buildLogo() {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.4),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: const Icon(
        Icons.cloud_outlined,
        size: 32,
        color: Colors.white,
      ),
    );
  }

  Widget _buildAppName() {
    return RichText(
      text: const TextSpan(
        children: [
          TextSpan(
            text: 'cloud',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w300,
              color: Colors.white,
              letterSpacing: 1,
            ),
          ),
          TextSpan(
            text: 'Locker',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    bool obscureText = false,
    bool showToggle = false,
    VoidCallback? onToggle,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      validator: validator,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle:
            TextStyle(color: Colors.white.withValues(alpha: 0.3), fontSize: 15),
        prefixIcon: Icon(icon, color: AppColors.textSecondary, size: 20),
        suffixIcon: showToggle
            ? IconButton(
                icon: Icon(
                  obscureText
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
                onPressed: onToggle,
              )
            : null,
        filled: true,
        fillColor: const Color(0xFF1A1A2E),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.error, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildPrimaryButton({
    required String text,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 4,
          shadowColor: AppColors.primary.withValues(alpha: 0.4),
        ),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Dark blue wave 1
    final paint1 = Paint()
      ..color = const Color(0xFF1A2744)
      ..style = PaintingStyle.fill;

    final path1 = Path();
    path1.moveTo(0, 0);
    path1.lineTo(0, size.height * 0.6);
    path1.quadraticBezierTo(
      size.width * 0.25, size.height * 0.85,
      size.width * 0.5, size.height * 0.65,
    );
    path1.quadraticBezierTo(
      size.width * 0.75, size.height * 0.45,
      size.width, size.height * 0.7,
    );
    path1.lineTo(size.width, 0);
    path1.close();
    canvas.drawPath(path1, paint1);

    // Slightly lighter wave 2
    final paint2 = Paint()
      ..color = const Color(0xFF162038)
      ..style = PaintingStyle.fill;

    final path2 = Path();
    path2.moveTo(0, 0);
    path2.lineTo(0, size.height * 0.45);
    path2.quadraticBezierTo(
      size.width * 0.3, size.height * 0.7,
      size.width * 0.6, size.height * 0.5,
    );
    path2.quadraticBezierTo(
      size.width * 0.85, size.height * 0.35,
      size.width, size.height * 0.55,
    );
    path2.lineTo(size.width, 0);
    path2.close();
    canvas.drawPath(path2, paint2);

    // Subtle accent wave
    final paint3 = Paint()
      ..color = const Color(0xFF1E2D4D)
      ..style = PaintingStyle.fill;

    final path3 = Path();
    path3.moveTo(0, 0);
    path3.lineTo(0, size.height * 0.3);
    path3.quadraticBezierTo(
      size.width * 0.4, size.height * 0.55,
      size.width * 0.7, size.height * 0.35,
    );
    path3.quadraticBezierTo(
      size.width * 0.9, size.height * 0.22,
      size.width, size.height * 0.4,
    );
    path3.lineTo(size.width, 0);
    path3.close();
    canvas.drawPath(path3, paint3);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
