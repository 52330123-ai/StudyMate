import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Name, e-mail, role and the logout button.
class AccountCard extends StatelessWidget {
  const AccountCard({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    if (user == null) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(
        child: ListTile(
          leading: CircleAvatar(backgroundColor: AppColors.indigo, child: Text(user.fullName[0], style: const TextStyle(color: Colors.white))),
          title: Text(user.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${user.email}\n${user.role == 'tutor' ? 'Peer tutor' : user.role == 'admin' ? 'Administrator' : 'Student'}'),
          isThreeLine: true,
        ),
      ),
      OutlinedButton.icon(
        onPressed: () => logoutWithConfirmation(context),
        icon: const Icon(Icons.logout),
        label: const Text('Log out'),
      ),
    ]);
  }
}

Future<void> logoutWithConfirmation(BuildContext context) async {
  final auth = context.read<AuthProvider>();
  if (await confirm(context, 'Log out', 'Do you want to sign out of StudyMate?', yes: 'Log out')) {
    await auth.logout();
  }
}
