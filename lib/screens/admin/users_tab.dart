import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../utils/constants.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/toast_helper.dart';

class UsersTab extends StatefulWidget {
  const UsersTab({super.key});

  @override
  State<UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<UsersTab> {
  final _svc = FirestoreService();

  Future<void> _addDriver() async {
    final emailCtrl = TextEditingController();
    final pwdCtrl = TextEditingController();
    final userCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    bool saving = false;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.person_add_alt, color: AppColors.primary),
              SizedBox(width: 10),
              Text('Add Driver',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  enabled: !saving,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: userCtrl,
                  enabled: !saving,
                  decoration: const InputDecoration(
                    labelText: 'Username',
                    prefixIcon: Icon(Icons.person_outline),
                    helperText: 'e.g. driver2',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  enabled: !saving,
                  decoration: const InputDecoration(
                    labelText: 'Display Name',
                    prefixIcon: Icon(Icons.badge_outlined),
                    helperText: 'e.g. Juan Dela Cruz',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pwdCtrl,
                  obscureText: true,
                  enabled: !saving,
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    prefixIcon: Icon(Icons.lock_outline),
                    helperText: 'Min 6 characters',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                final email = emailCtrl.text.trim();
                final pwd = pwdCtrl.text;
                final username = userCtrl.text.trim();
                final name = nameCtrl.text.trim();

                if (email.isEmpty ||
                    pwd.isEmpty ||
                    username.isEmpty ||
                    name.isEmpty) {
                  ToastHelper.show(ctx, 'Fill in all fields',
                      type: ToastType.error);
                  return;
                }
                if (!email.contains('@') || !email.contains('.')) {
                  ToastHelper.show(ctx, 'Invalid email address',
                      type: ToastType.error);
                  return;
                }
                if (pwd.length < 6) {
                  ToastHelper.show(ctx,
                      'Password must be at least 6 characters',
                      type: ToastType.error);
                  return;
                }

                setDialogState(() => saving = true);

                try {
                  final tempApp = await Firebase.initializeApp(
                    name:
                    'temp_${DateTime.now().millisecondsSinceEpoch}',
                    options: Firebase.app().options,
                  );
                  final tempAuth =
                  FirebaseAuth.instanceFor(app: tempApp);

                  final cred =
                  await tempAuth.createUserWithEmailAndPassword(
                    email: email,
                    password: pwd,
                  );

                  await FirebaseFirestore.instance
                      .collection('users')
                      .doc(cred.user!.uid)
                      .set({
                    'uid': cred.user!.uid,
                    'username': username,
                    'displayName': name,
                    'role': 'driver',
                    'strikes': 0,
                  });

                  await tempAuth.signOut();
                  await tempApp.delete();

                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on FirebaseAuthException catch (e) {
                  if (!ctx.mounted) return;
                  setDialogState(() => saving = false);
                  final msg = switch (e.code) {
                    'email-already-in-use' =>
                    'That email is already registered',
                    'invalid-email' => 'Invalid email',
                    'weak-password' => 'Password too weak',
                    _ => e.message ?? 'Failed to create driver',
                  };
                  if (ctx.mounted) {
                    ToastHelper.show(ctx, msg,
                        type: ToastType.error);
                  }
                } catch (e) {
                  if (!ctx.mounted) return;
                  setDialogState(() => saving = false);
                  if (ctx.mounted) {
                    ToastHelper.show(ctx, 'Error: $e',
                        type: ToastType.error);
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: saving
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    color: AppColors.surface, strokeWidth: 2),
              )
                  : const Text('Create Driver'),
            ),
          ],
        ),
      ),
    );

    if (result == true && mounted) {
      ToastHelper.show(context, 'Driver account created',
          type: ToastType.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder<List<AppUser>>(
        stream: _svc.streamUsers(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final users = snap.data ?? [];

          if (users.isEmpty) {
            return const EmptyState(
              icon: Icons.people_outline,
              title: 'No users yet',
              message: 'Users who register will appear here.',
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: users.length,
            itemBuilder: (_, i) {
              final u = users[i];
              final roleColor = switch (u.role) {
                UserRole.admin => AppColors.danger,
                UserRole.driver => AppColors.primary,
                UserRole.passenger => AppColors.success,
              };

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.divider),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: roleColor,
                      child: Text(
                        u.displayName.isNotEmpty
                            ? u.displayName[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                          color: AppColors.surface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  u.displayName,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color:
                                  roleColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  u.role.name.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    color: roleColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '@${u.username}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          if (u.strikes > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                'Strikes: ${u.strikes}/3',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.warning,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh,
                          color: AppColors.warning, size: 20),
                      tooltip: 'Reset strikes',
                      onPressed: () async {
                        final confirmed = await showConfirmDialog(
                          context,
                          title: 'Reset strikes?',
                          message:
                          'Clear ${u.displayName}\'s strikes back to 0?',
                          confirmLabel: 'Reset',
                          confirmColor: AppColors.warning,
                          icon: Icons.refresh,
                        );
                        if (!confirmed) return;
                        await _svc.updateUserStrikes(u.uid, 0);
                        if (context.mounted) {
                          ToastHelper.show(context, 'Strikes reset',
                              type: ToastType.success);
                        }
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete,
                          color: AppColors.danger, size: 20),
                      tooltip: 'Delete user',
                      onPressed: () async {
                        final confirmed = await showConfirmDialog(
                          context,
                          title: 'Delete user?',
                          message:
                          'Remove ${u.displayName} (@${u.username})? This cannot be undone.',
                          confirmLabel: 'Delete',
                          confirmColor: AppColors.danger,
                          icon: Icons.delete_outline,
                        );
                        if (!confirmed) return;
                        await _svc.deleteUser(u.uid);
                        if (context.mounted) {
                          ToastHelper.show(context, 'User deleted',
                              type: ToastType.success);
                        }
                      },
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Add Driver'),
        onPressed: _addDriver,
      ),
    );
  }
}