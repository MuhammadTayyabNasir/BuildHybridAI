import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../ui/pma_ui.dart';

class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({super.key});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  List<UserModel> _users = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final users = await context.read<AuthProvider>().listUsers();
    setState(() {
      _users = users;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Pma.canvas,
      appBar: PmaAppBar(
        title: const Text(
          'Manage Users',
          style: TextStyle(color: Colors.black),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _users.isEmpty
          ? const Center(
              child: PmaEmpty(image: 'empty_entries', title: 'No users found'),
            )
          : ListView.separated(
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: _users.length,
              itemBuilder: (ctx, i) {
                final u = _users[i];
                return PmaCard(
                  color: Pma.card,
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: u.isAdmin ? Pma.ink : Pma.canvas,
                      child: Text(
                        u.username[0].toUpperCase(),
                        style: TextStyle(
                          color: u.isAdmin ? Colors.white : Pma.ink,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Text(
                      u.username,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      u.role.toUpperCase(),
                      style: TextStyle(
                        color: u.isAdmin ? Pma.ink : Pma.inkSoft,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    trailing: u.id == context.read<AuthProvider>().user?.id
                        ? const Tooltip(
                            message: 'Cannot delete your own account',
                            child: Icon(Icons.person, color: Pma.inkSoft),
                          )
                        : IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              color: AppColors.red,
                            ),
                            onPressed: () => _confirmDelete(u),
                          ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Pma.ink,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        icon: const Icon(Icons.person_add),
        label: const Text('Add User'),
        onPressed: _showAddUser,
      ),
    );
  }

  void _showAddUser() {
    final usernameCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    String role = 'operator';
    bool saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add New User'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: usernameCtrl,
                decoration: const InputDecoration(labelText: 'Username'),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passwordCtrl,
                decoration: const InputDecoration(labelText: 'Password'),
                obscureText: true,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: role,
                decoration: const InputDecoration(labelText: 'Role'),
                items: const [
                  DropdownMenuItem(value: 'operator', child: Text('QC')),
                  DropdownMenuItem(value: 'admin', child: Text('Admin')),
                  DropdownMenuItem(value: 'viewer', child: Text('Viewer')),
                ],
                onChanged: (v) => setLocal(() => role = v ?? 'operator'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (usernameCtrl.text.isEmpty ||
                          passwordCtrl.text.isEmpty) {
                        return;
                      }
                      setLocal(() => saving = true);
                      final err = await context.read<AuthProvider>().createUser(
                        username: usernameCtrl.text,
                        password: passwordCtrl.text,
                        role: role,
                      );
                      if (context.mounted) Navigator.pop(ctx);
                      if (err != null && mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(err),
                            backgroundColor: AppColors.redDark,
                          ),
                        );
                      } else {
                        _load();
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(UserModel user) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete User?'),
        content: Text(
          'Remove ${user.username}? They will lose access immediately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.redDark),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      final err = await context.read<AuthProvider>().deleteUser(user.id);
      if (err != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: AppColors.redDark),
        );
      } else {
        _load();
      }
    }
  }
}
