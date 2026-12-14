import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../screens/login_screen.dart';

class AppAuthGate extends StatelessWidget {
  const AppAuthGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.isLoading && !auth.canUseLocalApp) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!auth.canUseLocalApp) return const LoginScreen();
    return child;
  }
}
