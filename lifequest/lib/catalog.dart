const catalog = {
  'sun': (name: 'Sun medal', price: 15),
  'wing': (name: 'Sky breeze', price: 35),
  'gem': (name: 'Ember jewel', price: 60),
};
const questCoins = 5, victoryCoins = 50, hitDamage = 10, bossHealth = 100;

class Adventure {
  final int coins, hits, victories;
  final String week;
  final Set<String> owned;
  final String? equipped;
  final bool calm;
  const Adventure(
    this.coins,
    this.hits,
    this.victories,
    this.week,
    this.owned,
    this.equipped,
    this.calm,
  );
  int get health => (bossHealth - hits * hitDamage).clamp(0, bossHealth);
}
