part of 'main.dart';

const emblems = {
  'sun': Icons.workspace_premium,
  'wing': Icons.air,
  'gem': Icons.diamond_outlined,
};

class BossIcon extends StatelessWidget {
  final Adventure game;
  final bool small;
  const BossIcon(this.game, {super.key, this.small = false});
  @override
  Widget build(BuildContext context) {
    final still = game.calm || MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: game.health.toDouble()),
      duration: still ? Duration.zero : const Duration(milliseconds: 420),
      builder: (_, value, child) {
        final kick = (value - game.health).abs().clamp(0, 10) / 10;
        return Transform.rotate(
          angle: 0.35 * 4 * kick * (1 - kick),
          child: Icon(
            game.health == 0 ? Icons.emoji_events : Icons.pest_control_rodent,
            size: small ? 30 : 86,
            color: Color.lerp(const Color(0xffffd884), Colors.redAccent, kick),
          ),
        );
      },
    );
  }
}

class Arena extends StatelessWidget {
  final Adventure game;
  final Store store;
  final Future<void> Function() reload;
  const Arena(this.game, this.store, this.reload, {super.key});
  Future<void> act(BuildContext context, String key) async {
    final item = catalog[key]!;
    if (game.owned.contains(key)) {
      await store.equip(game.equipped == key ? null : key);
    } else {
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Buy ${item.name}?'),
          content: Text(
            'Spend ${item.price} coins and keep ${game.coins - item.price}.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Buy'),
            ),
          ],
        ),
      );
      if (yes != true || !context.mounted) return;
      final success = await store.buy(key);
      if (context.mounted) {
        toast(
          context,
          success
              ? 'Added to inventory. Tap Equip to wear it.'
              : 'Purchase unavailable. No coins spent.',
        );
      }
    }
    if (context.mounted) await reload();
  }

  @override
  Widget build(BuildContext context) {
    final won = game.health == 0;
    return ListView(
      key: const PageStorageKey('arena'),
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Weekly arena', style: heading),
        Text('Week of ${game.week}   •   ${game.victories} wins'),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: pine,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              Text(
                won ? 'Victory!' : 'The Thorn Rat',
                style: heading.copyWith(color: Colors.white),
              ),
              BossIcon(game),
              Text(
                won ? '50 bonus coins collected' : '${game.health} / 100 HP',
                style: const TextStyle(
                  color: mint,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: game.health / bossHealth,
                color: mint,
                backgroundColor: Colors.white24,
                minHeight: 9,
                borderRadius: BorderRadius.circular(6),
              ),
              const SizedBox(height: 12),
              Text(
                won
                    ? 'A new boss arrives Monday.'
                    : 'Each first completion deals 10 damage. Defeat the boss for 50 bonus coins.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text('${game.coins} coins', style: heading),
        const Text('Earn 5 coins per quest per day. Undo changes XP only.'),
        const SizedBox(height: 18),
        Text(
          'Inventory  ·  ${game.owned.length}/${catalog.length}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (game.owned.isEmpty)
          const Text('Buy an emblem below to wear it on your dashboard.'),
        for (final owned in [true, false]) ...[
          if (!owned && game.owned.length < catalog.length)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'SHOP',
                style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2),
              ),
            ),
          for (final e in catalog.entries)
            if (game.owned.contains(e.key) == owned)
              Card(
                color: game.equipped == e.key ? mint : Colors.white,
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(emblems[e.key], color: pine),
                          const SizedBox(width: 8),
                          Flexible(child: Text(e.value.name)),
                        ],
                      ),
                      TextButton(
                        onPressed: owned || game.coins >= e.value.price
                            ? () => act(context, e.key)
                            : null,
                        child: Text(
                          owned
                              ? (game.equipped == e.key ? 'Remove' : 'Equip')
                              : '${e.value.price} coins',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Reduce motion'),
          subtitle: const Text('Disable hero and boss animations.'),
          value: game.calm,
          onChanged: (v) async {
            await store.motion(v);
            if (context.mounted) await reload();
          },
        ),
      ],
    );
  }
}
