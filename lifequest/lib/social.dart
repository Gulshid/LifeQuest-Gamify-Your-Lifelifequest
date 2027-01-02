part of 'main.dart';

class SocialPage extends StatefulWidget {
  final Store store;
  final Future<void> Function() reload;
  const SocialPage(this.store, this.reload, {super.key});
  @override
  State<SocialPage> createState() => _SocialPageState();
}

class _SocialPageState extends State<SocialPage> {
  RowData? data;
  int section = 0;
  bool busy = false;
  String? error;
  late final Timer timer;
  final uid = client?.auth.currentUser?.id;
  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        load();
      }
    });
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  Future<void> load([String action = 'view', String val = '']) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final api = client;
      if (api == null ||
          uid == null ||
          api.auth.currentUser?.id != uid ||
          (await widget.store.linkInfo())['owner'] != uid) {
        if (mounted) {
          setState(() {
            data = null;
            error =
                'Open Hero → Cloud saves. Sign in and link your save, then reopen Social.';
          });
        }
        return;
      }
      if (action == 'sync') {
        final ok = await cloud.run(widget.store, widget.reload);
        if (!ok && mounted) toast(context, cloud.message);
        action = 'view';
      }
      final response = await api
          .rpc('lifequest_social', params: {'action': action, 'val': val})
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      if (api.auth.currentUser?.id != uid) {
        setState(() => data = null);
        return;
      }
      setState(() => data = Map<String, dynamic>.from(response));
      if (action == 'invite') {
        toast(context, 'Invite sent to your friend’s inbox.');
      }
    } on sb.PostgrestException catch (e) {
      if (mounted) {
        setState(
          () => error = e.code == 'P0001'
              ? e.message
              : 'Check the Phase 6 SQL installation and sign in again. (${e.code})',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Unable to update Social. Check your connection and refresh.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> prompt(String action, String title, String hint) async {
    String value = '';
    final result = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(
          autofocus: true,
          maxLength: ['join', 'request'].contains(action) ? 40 : 24,
          decoration: InputDecoration(labelText: hint),
          onChanged: (v) => value = v.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, value),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (mounted && result != null && result.isNotEmpty) {
      await load(action, result);
    }
  }

  Future<void> confirm(String action, String label, String tag) async {
    final detail = switch (action) {
      'block' =>
        'This ends the friendship and stops new requests. If you share a guild, you leave it or, as leader, remove the other player.',
      'kick' => 'The member will lose access. The invite code will change.',
      'disband' => 'All members lose access and this guild closes permanently.',
      'leave' =>
        'You lose access to this guild. Your previous damage stays with the group.',
      'rotate' => 'The previous invite code will stop working.',
      _ => 'This removes the connection or request.',
    };
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('$label?'),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (mounted && yes == true) await load(action, tag);
  }

  Widget code(String caption, String value) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(caption),
    subtitle: SelectableText(value),
    trailing: IconButton(
      tooltip: 'Copy $caption',
      icon: const Icon(Icons.copy),
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: value));
        if (mounted) toast(context, 'Copied');
      },
    ),
  );
  Widget button(String text, VoidCallback action) =>
      OutlinedButton(onPressed: busy ? null : action, child: Text(text));

  Widget person(dynamic p, {int? rank, bool blocked = false}) {
    final self = p['tag'] == data!['me']['tag'];
    final leader = data!['guild']?['leader'] == true;
    final tag = p['tag'] as String;
    final options = <String, String>{
      if (blocked)
        'unblock': 'Unblock'
      else if (!self) ...{
        if (p['status'] == 'Incoming') 'accept': 'Accept',
        if (p['status'] == 'Friends' && leader) 'invite': 'Invite to guild',
        if (rank != null && leader) 'kick': 'Remove member',
        if (rank == null)
          'remove': switch (p['status']) {
            'Incoming' => 'Decline',
            'Sent' => 'Cancel request',
            _ => 'Remove friend',
          },
        if (rank != null &&
            !(data!['friends'] as List).any((f) => f['tag'] == tag))
          'request': 'Add friend',
        'block': 'Block',
      },
    };
    return Card(
      color: self ? mint : Colors.white,
      elevation: 0,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: pine,
          foregroundColor: mint,
          child: rank != null ? Text('$rank') : const Icon(Icons.person),
        ),
        title: Text(
          "${p['name']}${self ? ' (you)' : ''}",
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          blocked
              ? 'Blocked'
              : "${rank == null ? p['status'] : '${p['damage']} damage'}  ·  ★ ${p['stars']}${p['leader'] == true ? '  ·  Leader' : ''}",
        ),
        trailing: options.isEmpty
            ? null
            : PopupMenuButton<String>(
                enabled: !busy,
                onSelected: (op) {
                  if (['kick', 'remove', 'block'].contains(op)) {
                    confirm(op, options[op]!, tag);
                  } else {
                    load(op, tag);
                  }
                },
                itemBuilder: (_) => [
                  for (final e in options.entries)
                    PopupMenuItem(value: e.key, child: Text(e.value)),
                ],
              ),
      ),
    );
  }

  List<Widget> guild(RowData d) {
    final g = d['guild'];
    if (g == null) {
      return [
        const Text('Find your team', style: heading),
        const Text(
          'Join up to 11 teammates. Your guild sees your chosen name, friend code, stars and damage. Your quests stay private.',
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy
              ? null
              : () => prompt('create', 'Create a guild', 'Guild name'),
          child: const Text('Create guild'),
        ),
        button(
          'Join with code',
          () => prompt('join', 'Join guild', 'Invite code'),
        ),
      ];
    }
    final damage = g['damage'] as int;
    final members = g['members'] as List;
    return [
      Text(g['name'], style: heading),
      Text("Week of ${d['week']}  ·  Resets Monday UTC"),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: pine,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          children: [
            Icon(
              damage >= 100 ? Icons.emoji_events : Icons.thunderstorm,
              size: 60,
              color: mint,
            ),
            Text(
              damage >= 100 ? 'Victory!' : 'Storm Giant',
              style: heading.copyWith(color: Colors.white),
            ),
            Text(
              '${100 - damage} / 100 HP',
              style: const TextStyle(color: mint),
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: (100 - damage) / 100,
              minHeight: 10,
              borderRadius: BorderRadius.circular(10),
              color: mint,
              backgroundColor: Colors.white24,
            ),
            const SizedBox(height: 14),
            const Text(
              '10 damage per new synced hit • 3 per UTC day. Active contributors earn a Storm Star at victory.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white),
            ),
          ],
        ),
      ),
      button('Sync quests & refresh', () => load('sync')),
      const SizedBox(height: 12),
      const Text('Contributions', style: heading),
      for (int i = 0; i < members.length; i++) person(members[i], rank: i + 1),
      if (g['leader']) ...[
        code('Guild invite code', g['code']),
        button(
          'Change invite code',
          () => confirm('rotate', 'Change invite code', ''),
        ),
        button('Disband guild', () => confirm('disband', 'Disband guild', '')),
      ] else
        button('Leave guild', () => confirm('leave', 'Leave guild', '')),
    ];
  }

  List<Widget> body(RowData d) {
    if (d['setup'] == true) {
      return [
        const Icon(Icons.groups_rounded, size: 72, color: pine),
        const Text('Choose a social name', style: heading),
        const Text(
          'Friends and guild members see your social name, friend code and Storm Stars. Guild members also see your weekly damage. Use a nickname. Your email and private quest details stay hidden.',
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: busy
              ? null
              : () => prompt('profile', 'Social profile', 'Nickname'),
          child: const Text('Create social profile'),
        ),
      ];
    }
    final inbox = d['inbox'] as List;
    return [
      Text(
        "${d['me']['name']}  ·  ★ ${d['me']['stars']}",
        style: const TextStyle(fontWeight: FontWeight.bold, color: pine),
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 6,
        children: [
          for (final e in [
            'Guild',
            'Friends',
            'Inbox (${inbox.length})',
          ].asMap().entries)
            ChoiceChip(
              showCheckmark: false,
              label: Text(e.value),
              selected: section == e.key,
              onSelected: (_) => setState(() => section = e.key),
            ),
        ],
      ),
      const SizedBox(height: 18),
      if (section == 0)
        ...guild(d)
      else if (section == 1) ...[
        code('My friend code', d['me']['tag']),
        button(
          'Add friend',
          () => prompt('request', 'Send request', 'Friend code'),
        ),
        button(
          'Edit nickname',
          () => prompt('profile', 'Social profile', 'Nickname'),
        ),
        const Text('Friends & requests', style: heading),
        if (d['friends'].isEmpty)
          const Text('Share your code to connect with a friend.'),
        for (final p in d['friends']) person(p),
        for (final p in d['blocked']) person(p, blocked: true),
      ] else ...[
        if (inbox.isEmpty) const Text('Your inbox is empty.'),
        for (final text in inbox)
          Card(
            child: ListTile(
              leading: const Icon(Icons.notifications_outlined),
              title: SelectableText(text),
            ),
          ),
        if (inbox.isNotEmpty) button('Clear inbox', () => load('clear')),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Social'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: busy ? null : () => load(),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(error!),
              ),
            ),
          if (data != null) ...body(data!),
        ],
      ),
    ),
  );
}
