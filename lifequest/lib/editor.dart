part of 'main.dart';

class Profile extends ConsumerStatefulWidget {
  final RowData? initial;
  final Future<void> Function() saved;
  const Profile({super.key, this.initial, required this.saved});
  @override
  ConsumerState<Profile> createState() => _Profile();
}

class _Profile extends ConsumerState<Profile> {
  late String name = widget.initial?['name'] ?? '';
  late String skill = widget.initial?['skill'] ?? skills.first;
  late int avatar = widget.initial?['avatar'] ?? 0;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.cloud_outlined),
              label: const Text('Cloud saves'),
              onPressed: () {
                final store = ref.read(db);
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => CloudPanel(store, widget.saved),
                  ),
                );
              },
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: CircleAvatar(
              radius: 42,
              backgroundColor: pine,
              child: Icon(avatars[avatar], color: mint, size: 44),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            widget.initial == null ? 'Create your hero' : 'Your hero',
            style: heading,
          ),
          const Text('Choose an emblem and a skill to focus on.'),
          const SizedBox(height: 20),
          TextFormField(
            initialValue: name,
            maxLength: 32,
            decoration: const InputDecoration(labelText: 'Hero name'),
            onChanged: (s) => setState(() => name = s),
          ),
          Wrap(
            spacing: 10,
            children: [
              for (int i = 0; i < avatars.length; i++)
                IconButton.filledTonal(
                  tooltip: ['Guardian', 'Star', 'Forest', 'Explorer'][i],
                  isSelected: i == avatar,
                  style: IconButton.styleFrom(
                    backgroundColor: i == avatar ? mint : Colors.white,
                  ),
                  icon: Icon(avatars[i]),
                  onPressed: () => setState(() => avatar = i),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [
              for (final s in skills)
                ChoiceChip(
                  label: Text(s),
                  selected: skill == s,
                  onSelected: (_) => setState(() => skill = s),
                ),
            ],
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: name.trim().isEmpty
                ? null
                : () async {
                    await ref.read(db).hero(name.trim(), skill, avatar);
                    await widget.saved();
                  },
            child: Text(
              widget.initial == null ? 'Start adventure' : 'Save hero',
            ),
          ),
        ],
      ),
    ),
  );
}

class Editor extends ConsumerStatefulWidget {
  final Quest? quest;
  const Editor(this.quest, {super.key});
  @override
  ConsumerState<Editor> createState() => _Editor();
}

class _Editor extends ConsumerState<Editor> {
  Quest? get q => widget.quest;
  late String title = q?.title ?? '';
  late DateTime start = q == null ? DateTime.now() : DateTime.parse(q!.start);
  late int mask = q?.mask ?? 0;
  late int? minute = q?.minute;
  bool busy = false;
  Future<void> reminder() async {
    final t = await showTimePicker(
      context: context,
      initialTime: minute == null
          ? const TimeOfDay(hour: 9, minute: 0)
          : TimeOfDay(hour: minute! ~/ 60, minute: minute! % 60),
    );
    if (t == null || !mounted) return;
    try {
      final ok = await bells.allowed(ask: true);
      if (!mounted) return;
      if (ok) {
        setState(() => minute = t.hour * 60 + t.minute);
      } else {
        toast(context, 'Allow notifications in Settings to enable reminders.');
      }
    } catch (_) {
      if (mounted) toast(context, 'Reminders unavailable on this device.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(q == null ? 'New quest' : 'Quest details')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextFormField(
            initialValue: title,
            autofocus: q == null,
            maxLength: 90,
            onChanged: (s) => setState(() => title = s),
            decoration: const InputDecoration(
              labelText: 'Quest title',
              hintText: 'Read for 15 minutes',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.calendar_today),
            title: Text(mask == 0 ? 'Due date' : 'Start date'),
            subtitle: Text(day(start)),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: start,
                firstDate: start.isBefore(DateTime.now())
                    ? start
                    : DateTime.now(),
                lastDate: DateTime(2100),
              );
              if (d != null) setState(() => start = d);
            },
          ),
          const SizedBox(height: 16),
          const Text(
            'Repeat on',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          Wrap(
            spacing: 6,
            children: [
              for (int i = 0; i < 7; i++)
                FilterChip(
                  label: Text(days[i]),
                  selected: mask & (1 << i) != 0,
                  onSelected: (_) => setState(() => mask ^= 1 << i),
                ),
            ],
          ),
          Row(
            children: [
              TextButton(
                onPressed: () => setState(() => mask = 0),
                child: const Text('One time'),
              ),
              TextButton(
                onPressed: () => setState(() => mask = 127),
                child: const Text('Every day'),
              ),
            ],
          ),
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Reminder'),
            subtitle: Text(minute == null ? 'Off' : clock(minute!)),
            onTap: reminder,
            trailing: minute == null
                ? null
                : IconButton(
                    tooltip: 'Remove reminder',
                    onPressed: () => setState(() => minute = null),
                    icon: const Icon(Icons.close),
                  ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: title.trim().isEmpty || busy
                ? null
                : () async {
                    setState(() => busy = true);
                    await ref
                        .read(db)
                        .save(title.trim(), day(start), mask, minute, q?.id);
                    if (context.mounted) context.pop();
                  },
            child: const Text('Save quest'),
          ),
          if (q != null)
            TextButton(
              onPressed: () async {
                final yes = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Archive quest?'),
                    content: const Text(
                      'This removes the quest from your lists and stops future reminders.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text('Archive'),
                      ),
                    ],
                  ),
                );
                if (yes == true && context.mounted) {
                  await ref.read(db).archive(q!.id);
                  if (context.mounted) context.pop();
                }
              },
              child: const Text('Archive quest'),
            ),
        ],
      ),
    ),
  );
}
