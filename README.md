# Hidden Bosses

A Mineclonia mod. Some passive animals are secretly bosses.

Hit the wrong cow and it stops, stares at you, and grows to three times
its size while it smashes the blocks around it. Then it fights: every boss
has its own attacks, an enraged second phase, one special way to beat it
and two rewards you can't get anywhere else.

## How it works

- The first time a player hurts a passive animal, the mod rolls whether
  that animal is a hidden boss (5% by default). The roll is saved with the
  animal, so each one is either a boss or not, forever.
- A hidden boss cancels the blow and awakens. It can't be hurt while it
  grows, and a boss bar and its name appear for everyone nearby.
- Bosses break blocks that are in their way. They also break whatever
  they grow into, and pillars you climb to get away from them. They leave
  chests and other containers, protected areas and blocks harder than
  deepslate alone. Blocks they break drop their items.
- Below half health a boss becomes enraged: it gets faster and uses its
  abilities more often, and most bosses gain a new one.
- If you hit a boss in the wrong way, its armour turns the blow aside: you
  see grey sparks, hear a clink and get a hint on the action bar.
- If a boss has nobody to fight for 45 seconds, it shrinks back into its
  animal, fully healed. It stays a hidden boss.
- Babies, pets (tamed or name-tagged animals) and peaceful mode never
  produce bosses. At most 4 bosses can be awake at once, and never two
  within 48 nodes of each other. All of this can be changed in the
  settings.

## The bosses

| Animal | Boss | Attacks | Rewards |
|---|---|---|---|
| Cow | **The Bovine Behemoth** | Stampede charges through dirt and wood, a jumping stomp whose shockwave hits players on the ground. Enraged: chained stampedes and a spray of curdled milk (nausea, slowness). | **Behemoth Horn**: blow it to give you and allies within 16 nodes Strength II and Resistance for 30 s (2 min recharge). **Everflowing Milk Bucket**: milk that clears all effects and never runs dry. |
| Mooshroom | **The Sporemother** | Spore bursts (poison, nausea), red mushroom mines flung around you that blow up when you step close. It spreads mycelium as it walks. Enraged: a brood of sporelings. | **Spore Bomb** ×8: thrown, it bursts into a poison cloud that hurts everything except you. **Sporemother's Stew** ×3: Regeneration II, Night Vision, cures poison. |
| Sheep | **The Woolly Wrath** | Ram charges with huge knockback, wool blocks hurled in arcs that pile up where they land, grazing to regrow its coat. Enraged: its coat flashes every colour. | **Ramhorn Maul**: a heavy weapon; use it to ram-dash through enemies (6 s recharge). **Golden Fleece**: carry it and you take no fall damage. |
| Pig | **The Hog Tyrant** | Telegraphed belly flops that land on you and leave a crater, mud spit (slowness, blindness), a squeal that calls feral piglets. | **Golden Truffle** ×4: Strength II, Absorption II and Regeneration. **Truffle Snout**: use it to see every ore within 12 nodes through the walls for a few seconds (20 s recharge). |
| Chicken | **The Cluckening** | Takes to the sky and circles you, dropping eggs that hatch feral chicks, then dive-bombs. On the ground it pecks and blows you away with a feather storm. | **Thunder Egg** ×12: thrown, it explodes without breaking blocks. **Cluckening Wing**: carry it to jump again in mid-air and glide by holding jump; halves fall damage. |
| Rabbit | **King Thumper** | Chases in huge bounds, thumps quakes that hit players on the ground, burrows and erupts under you. Enraged: calls killer bunnies. | **Burrow King's Claw**: a very fast shovel that digs 3×3 (sneak for one block). **Lucky Rabbit's Foot**: carry it to jump much higher and move a little faster. |
| Horse, donkey, mule | **Stormhoof**, **Old Thunder-Ears**, **The Stubborn Storm** | Galloping charges that trample everything, a rear kick for anyone behind it, lightning called down on marked spots around you. | **Stormcaller Horseshoe**: use it to call lightning where you look (25 s recharge). **Windswept Mane**: carry it to move 25% faster. |
| Llama | **The Spitting Despot** | Keeps its distance and spits volleys, charges a slow homing Great Gob, kicks anyone who closes in. Enraged: a caravan of biting crias. | **Spitfire Gourd**: hurl gobs of spit that slow what they hit. **Despot's Saddlebag**: 27 slots of personal storage you can open anywhere. |

Every boss also drops XP and plenty of its animal's usual loot.

### How to beat them (spoilers)

The in-game hints point you the right way. If you'd rather know:

<details>
<summary>Show the weaknesses</summary>

- **The Bovine Behemoth** takes 30% damage. Dodge its stampede so it
  charges into stone, ore, metal or anything else it can't smash: it is
  stunned for 5 seconds and takes 250% damage.
- **The Sporemother** takes 40% damage and heals fast on mycelium. Set it
  on fire (fire aspect, flame arrows, lava, flint and steel): while it
  burns it takes 220% damage, fire itself does 300%, and it can't heal.
- **The Woolly Wrath** has four layers of wool that soak up 85% of every
  blow. Use shears on it up close to strip a layer (fire burns layers away
  too). Shorn bare it takes 150% damage, until the wool grows back. It
  grazes on grass to regrow faster.
- **The Hog Tyrant** takes 35% damage and drops everything to eat food
  thrown near it, healing itself. Throw it something foul instead: a
  poisonous potato, spider eye, rotten flesh or pufferfish. It gags for 7
  seconds and takes 300% damage.
- **The Cluckening** takes only 20% from melee while flying, but arrows
  and tridents hit for 150%. Four hits clip its wings: it crashes down,
  dazed for 6 seconds and taking 250%. It is also dazed briefly after
  every dive-bomb.
- **King Thumper** takes 45% damage. When it burrows, a dirt mound races
  toward you: hit the mound with a shovel to dig it out early, dazed for 5
  seconds and taking 300%.
- **Stormhoof** takes 50% damage but can be tamed instead. After each
  gallop it is winded for a few seconds: use it (right-click) to leap onto
  its back. During the rodeo it shows a key on screen (left, right or
  jump). Press it in time, five times, and it is broken in. It becomes
  your tamed horse, faster and higher-jumping than any natural one, and
  drops its rewards and a saddle. Press the wrong key or wait too long
  and it throws you off.
- **The Spitting Despot** takes 25% damage. Punch its Great Gob, or block
  it with a raised shield, and the gob flies home: it hits the Despot for
  40 damage and leaves it choking for 4 seconds, taking 250%.

</details>

## Settings

All settings are in the main menu under *Settings → Mods → Hidden Bosses*
(or in `minetest.conf`).

| Setting | Default | |
|---|---|---|
| `mcla_hidden_bosses_chance` | 0.05 | Chance an animal is secretly a boss (1 = every animal) |
| `mcla_hidden_bosses_allow_babies` | false | Baby animals can be bosses |
| `mcla_hidden_bosses_allow_pets` | false | Tamed and name-tagged animals can be bosses |
| `mcla_hidden_bosses_max_active` | 4 | Most bosses awake at once |
| `mcla_hidden_bosses_spacing` | 48 | No boss wakes within this many nodes of another |
| `mcla_hidden_bosses_calm_time` | 45 | Seconds without a target before a boss turns back into its animal |
| `mcla_hidden_bosses_griefing` | true | Bosses break blocks (also off when `mobs_griefing` is off) |
| `mcla_hidden_bosses_break_hardness` | 3.5 | Hardest block a boss can break |
| `mcla_hidden_bosses_block_drops` | true | Broken blocks drop items |
| `mcla_hidden_bosses_health_multiplier` | 1.0 | Boss health |
| `mcla_hidden_bosses_damage_multiplier` | 1.0 | Damage bosses deal to players |
| `mcla_hidden_bosses_hints` | true | Action-bar hints when your attacks do little |
| `mcla_hidden_bosses_announce` | true | Announce boss defeats and tamings in chat |
| `mcla_hidden_bosses_enable_<boss>` | true | Turn single bosses off (cow, mooshroom, sheep, pig, chicken, rabbit, horse, llama) |

## Commands and creative

- `/hidden_boss <type>` (needs the `give` privilege) wakes a boss in front
  of you. Without a type it lists them.
- Every boss has a spawn egg in the creative inventory.

## Requirements

- A recent Mineclonia (tested with 0.122) on Luanti 5.10 or newer. It
  builds on Mineclonia's current mob API, so older Mineclonia releases
  and VoxeLibre are not supported.

## For developers

- `tests/run.sh [timeout] [filter]` runs the self-test in the real client
  on Mineclonia: awakening, growth, armour, stuns, death and loot, a fight
  with every boss, every boss's weakness, an obstacle course, and every
  reward. It prints `HB_TEST PASS/FAIL` lines. Filters: `lifecycle`,
  `revert`, `boss_<key>`, `mech_<name>` (for example `mech_horse`,
  `mech_items`, `mech_obstacles`).
- `tests/shots.sh [outdir] [boss]` takes screenshots of every boss
  awakening and at full size, plus a sheet of the reward icons.
- `tools/make_textures.py` draws every texture; `tools/update_template.py`
  rebuilds `locale/template.txt`.
- Bosses are registered with `mcla_hidden_bosses.register_boss(key, spec)`
  in `src/api.lua`; the fields are documented there, and
  `src/bosses/*.lua` are eight worked examples.

## License

LGPL-3.0-only for code and textures. See LICENSE.txt.
