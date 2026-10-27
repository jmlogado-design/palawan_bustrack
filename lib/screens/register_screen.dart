import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../services/auth_service.dart';
import '../utils/constants.dart';
import '../widgets/loading_button.dart';
import '../widgets/toast_helper.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _email = TextEditingController();
  final _pwd = TextEditingController();
  final _confirmPwd = TextEditingController();
  final _name = TextEditingController();
  final _auth = AuthService();
  bool _loading = false;
  bool _showPwd = false;

  @override
  void dispose() {
    _email.dispose();
    _pwd.dispose();
    _confirmPwd.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    final email = _email.text.trim();
    final pwd = _pwd.text;
    final name = _name.text.trim();

    if (email.isEmpty || pwd.isEmpty || name.isEmpty) {
      ToastHelper.show(context, 'Please fill in all fields',
          type: ToastType.error);
      return;
    }
    if (!email.contains('@') || !email.contains('.')) {
      ToastHelper.show(context, 'Please enter a valid email address',
          type: ToastType.error);
      return;
    }
    if (pwd.length < 6) {
      ToastHelper.show(context, 'Password must be at least 6 characters',
          type: ToastType.error);
      return;
    }
    if (pwd != _confirmPwd.text) {
      ToastHelper.show(context, 'Passwords do not match',
          type: ToastType.error);
      return;
    }

    setState(() => _loading = true);
    try {
      await _auth.register(
        email: email,
        password: pwd,
        username: email.split('@').first,
        displayName: name,
      );
      if (!mounted) return;
      setState(() => _loading = false);

      // Show confirmation dialog to check email
      await _showVerifyEmailDialog(email);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      final msg = switch (e.code) {
        'email-already-in-use' =>
        'That email is already registered. Try logging in.',
        'invalid-email' => 'That email address is not valid',
        'weak-password' => 'Password is too weak',
        'network-request-failed' => 'No internet connection',
        _ => e.message ?? 'Registration failed',
      };
      ToastHelper.show(context, msg, type: ToastType.error);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ToastHelper.show(context, 'Something went wrong. Please try again.',
          type: ToastType.error);
    }
  }

  Future<void> _showVerifyEmailDialog(String email) async {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        contentPadding: const EdgeInsets.all(24),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.mark_email_unread_outlined,
                size: 56,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Check Your Email',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'We sent a verification link to:',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              email,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Next Steps:',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                  SizedBox(height: 6),
                  Text(
                    '1. Open the email we sent\n'
                        '2. Click the verification link\n'
                        '3. Return here and log in',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Got It — Back to Login'),
              ),
            ),
          ],
        ),
      ),
    ).then((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Account'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline, color: AppColors.primary),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'New accounts are created as passengers. Admin and drivers are added by the admin.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                enabled: !_loading,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _name,
                enabled: !_loading,
                decoration: const InputDecoration(
                  labelText: 'Full Name',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _pwd,
                obscureText: !_showPwd,
                enabled: !_loading,
                decoration: InputDecoration(
                  labelText: 'Password',
                  helperText: 'Minimum 6 characters',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _showPwd ? Icons.visibility_off : Icons.visibility,
                    ),
                    onPressed: () => setState(() => _showPwd = !_showPwd),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _confirmPwd,
                obscureText: !_showPwd,
                enabled: !_loading,
                onSubmitted: (_) => _register(),
                decoration: const InputDecoration(
                  labelText: 'Confirm Password',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
              const SizedBox(height: 24),
              LoadingButton(
                label: 'Create Account',
                icon: Icons.person_add,
                loading: _loading,
                onPressed: _register,
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _loading ? null : () => Navigator.pop(context),
                child: const Text('Back to Login'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}