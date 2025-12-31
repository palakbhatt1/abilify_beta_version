import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/bootstrap.dart';

class RoleGatePage extends StatefulWidget {
  const RoleGatePage({super.key});

  @override
  State<RoleGatePage> createState() => _RoleGatePageState();
}

class _RoleGatePageState extends State<RoleGatePage> {
  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (!AppBootstrap.supabaseEnabled) {
      if (mounted) context.go('/p/dashboard');
      return;
    }
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      if (mounted) context.go('/login');
      return;
    }

    // 1) Try to read role from profiles
    String? role;
    try {
      final res = await Supabase.instance.client
          .from('profiles')
          .select('role')
          .eq('id', user.id)
          .maybeSingle();
      role = res?['role'] as String?;
    } catch (_) {}

    // 2) Fallback: if role not found, infer from therapists table
    if (role == null) {
      try {
        final exists = await Supabase.instance.client
            .from('therapists')
            .select('id')
            .eq('id', user.id)
            .maybeSingle();
        if (exists != null) role = 'therapist';
      } catch (_) {}
    }

    // Default to parent if still unknown
    role ??= 'parent';

    if (!mounted) return;
    if (role == 'therapist') {
      context.go('/t/dashboard');
    } else {
      context.go('/p/dashboard');
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
