part of 'main.dart';

const endpoint = String.fromEnvironment('SUPABASE_URL');
const publicKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
String startupIssue = 'Cloud setup unavailable.';
sb.SupabaseClient? client;
final cloud = CloudController();

class CloudController extends ChangeNotifier {
  String message = 'Guest mode • saved on this device';
  bool working = false;
  Future<bool> run(
    Store store,
    Future<void> Function() refresh, {
    bool link = false,
  }) async {
    final api = client;
    final user = api?.auth.currentUser;
    if (working || api == null || user == null) return false;
    working = true;
    try {
      final info = await store.linkInfo();
      if (info['owner'] != user.id && !(link && info['owner'] == null)) {
        message = info['owner'] == null
            ? 'Review local data before linking.'
            : 'This save belongs to another account.';
        return false;
      }
      message = 'Syncing…';
      notifyListeners();
      final rejected = await store.synchronize(user.id, (id, patch) async {
        final data = await api
            .rpc(
              'lifequest_sync',
              params: {'account': user.id, 'token_id': id, 'patch': patch},
            )
            .timeout(const Duration(seconds: 18));
        if (api.auth.currentUser?.id != user.id) {
          throw StateError('Session changed');
        }
        return Map<String, dynamic>.from(data);
      }, link: link);
      message = rejected == 0
          ? 'Synced at ${clock(DateTime.now().hour * 60 + DateTime.now().minute)}'
          : '$rejected purchase(s) reversed due to a balance conflict.';
      await refresh();
      return rejected == 0 && api.auth.currentUser?.id == user.id;
    } catch (_) {
      message =
          'Sync paused. Your data is local. Check internet, sign-in and SQL setup, then retry.';
      return false;
    } finally {
      working = false;
      notifyListeners();
    }
  }
}

class CloudPanel extends StatefulWidget {
  final Store store;
  final Future<void> Function() reload;
  const CloudPanel(this.store, this.reload, {super.key});
  @override
  State<CloudPanel> createState() => _Panel();
}

class _Panel extends State<CloudPanel> {
  final email = TextEditingController(), password = TextEditingController();
  bool busy = false;
  String notice = '';
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> auth(String mode) async {
    setState(() {
      busy = true;
      notice = '';
    });
    try {
      final api = client!.auth;
      if (mode == 'out') {
        await api.signOut(scope: sb.SignOutScope.local);
        cloud.message = 'Signed out. Local progress stays on this device.';
      } else if (mode == 'new') {
        final r = await api.signUp(
          email: email.text.trim(),
          password: password.text,
        );
        if (r.session == null) {
          notice = 'Check your email to confirm, then sign in here.';
        }
      } else {
        await api.signInWithPassword(
          email: email.text.trim(),
          password: password.text,
        );
      }
      if (mounted) password.clear();
      if (mounted && mode != 'out' && api.currentUser != null) {
        cloud.message = 'Signed in. Review your save to sync.';
        await connect();
      }
    } on sb.AuthException catch (e) {
      notice = e.message;
    } catch (_) {
      notice = 'Unable to connect. Check your network and project settings.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> connect() async {
    final uid = client!.auth.currentUser!.id;
    final info = await widget.store.linkInfo();
    if (!mounted || client?.auth.currentUser?.id != uid) return;
    if (info['owner'] == null) {
      final data = await widget.store.transaction(widget.store.snapshot);
      if (!mounted) return;
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Link this save?'),
          content: SingleChildScrollView(
            child: Text(
              "Account: ${client!.auth.currentUser!.email}\nHero: ${data['hero']['profile']?['name'] ?? 'None'}\nQuests including archives: ${data['quests'].length}\nQuest records: ${data['events'].length}\nFirst completions: ${data['hits'].length}\nItems: ${data['inventory'].length}\n\nUpload quest titles, schedules, skills, progress and equipment. Quests merge. Your local hero and style replace existing cloud values if present. This installation will be linked to this account only. Signing out leaves the local save visible.",
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Link & sync'),
            ),
          ],
        ),
      );
      if (yes != true || client!.auth.currentUser?.id != uid || !mounted) {
        return;
      }
    }
    await finishCloudSync(
      context,
      cloud.run(widget.store, widget.reload, link: true),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: cloud,
    builder: (context, _) {
      final user = client?.auth.currentUser;
      final locked = busy || cloud.working;
      return Scaffold(
        appBar: AppBar(title: const Text('Cloud saves')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(22),
            children: [
              const Icon(Icons.cloud_outlined, size: 56, color: pine),
              const SizedBox(height: 16),
              Text(
                user == null ? 'Play anywhere' : 'Your account',
                style: heading,
              ),
              const SizedBox(height: 14),
              if (client == null)
                Text(startupIssue)
              else if (user == null) ...[
                const Text(
                  'Sign in to restore or link a save. Guest play works offline.',
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: password,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: locked ? null : () => auth('in'),
                  child: const Text('Sign in'),
                ),
                TextButton(
                  onPressed: locked ? null : () => auth('new'),
                  child: const Text('Create account'),
                ),
              ] else ...[
                Text(user.email ?? ''),
                const SizedBox(height: 14),
                Text(cloud.message),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: locked ? null : connect,
                  child: const Text('Sync now'),
                ),
                TextButton(
                  onPressed: locked ? null : () => auth('out'),
                  child: const Text('Sign out'),
                ),
                const Text(
                  'Linked saves sync on launch, resume and every minute while open. Signing out stops sync and keeps your local data visible.',
                ),
              ],
              if (locked) const LinearProgressIndicator(),
              Text(notice),
            ],
          ),
        ),
      );
    },
  );
}

/// Only user-initiated sync closes the account route.
Future<void> finishCloudSync(BuildContext context, Future<bool> result) async {
  final success = await result;
  if (!success ||
      !context.mounted ||
      ModalRoute.of(context)?.isCurrent != true) {
    return;
  }
  Navigator.of(context).pop();
}
