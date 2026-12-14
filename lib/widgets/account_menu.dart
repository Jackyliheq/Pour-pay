import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../providers/sync_provider.dart';
import '../screens/login_screen.dart';

class AccountMenu extends StatelessWidget {
  const AccountMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final sync = context.watch<SyncProvider>();
    if (!auth.backendEnabled) return const SizedBox.shrink();
    final title = auth.isAuthenticated ? auth.email : 'Akun backend';
    return PopupMenuButton<String>(
      tooltip: title,
      onSelected: (value) async {
        if (value == 'sign_in') {
          Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const LoginScreen()));
        } else if (value == 'sign_out') {
          try {
            await context.read<AuthProvider>().signOut();
          } catch (error) {
            if (context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('Keluar gagal: $error')));
            }
          }
        } else if (value == 'offline') {
          context.read<AuthProvider>().continueOffline();
        } else if (value == 'sync') {
          await context.read<SyncProvider>().syncPending();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          enabled: false,
          value: 'account',
          child: Text(
            auth.isAuthenticated
                ? '$title (${auth.role})'
                : 'Belum masuk ke server',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        PopupMenuItem(
          value: 'sync',
          enabled: auth.isAuthenticated && !sync.isSyncing,
          child: const Text('Sinkronkan data'),
        ),
        if (auth.isAuthenticated)
          const PopupMenuItem(value: 'sign_out', child: Text('Keluar'))
        else ...[
          const PopupMenuItem(value: 'sign_in', child: Text('Masuk')),
          const PopupMenuItem(
            value: 'offline',
            child: Text('Lanjutkan secara offline'),
          ),
        ],
      ],
      icon: Icon(
        auth.isAuthenticated ? Icons.cloud_done_outlined : Icons.cloud_off,
        semanticLabel: title,
      ),
    );
  }
}
