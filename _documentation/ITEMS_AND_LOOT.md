# ITEMS AND LOOT

## LOOT

### Party Economy Architecture

#### Storage & Scope

- **Location**: `res://Core/GameState.gd`
- **Variable**: `@export var party_gold: int = 0`
- **Scope**: Global party resource (shared across all 6 slots).

#### API Methods (`GameState.gd`)

- `add_gold(amount: int) -> void`: Increments party wallet and emits `SignalBus.party_gold_changed`.
- `spend_gold(amount: int) -> bool`: Deducts gold if `party_gold >= amount`. Returns `true` on success, `false` if insufficient funds.

#### Signals (`SignalBus.gd`)

- `signal party_gold_changed(new_total: int, amount_changed: int)`
  - `new_total`: The total gold in the wallet after modification.
  - `amount_changed`: Positive for rewards/loot, negative for purchases/costs.

### Loot System & Item Compiler Documentation

#### 1. Item Schema Mapping (`Loot.csv` -> `ItemData.gd`)

The `Loot.csv` file defines items using 27 property columns:

- Core Identity: `item_id`, `item_name`, `description`, `item_type`, `target_type`, `quantity`, `can_use_in_battle`, `can_use_in_field`
- Equipment: `equipment_slot`, `weapon_type`, `attack_bonus`, `defense_bonus`, `speed_bonus`, `credit_value`, `max_durability`, `current_durability`
- Consumable Restoration: `is_consumable`, `heal_amount`, `energy_restore`, `mana_restore`, `health_restore`
- Magic & Effects: `effects`, `effect_amount`, `effect_element`, `effect_stat`, `icon_path`
- Throwing: `is_throwable` (TRUE/FALSE, optional last column — see "Throwing items" below)

#### 2. Editor Compilation

- Executing `LootCompiler.gd` in the Godot Script Editor processes `Loot.csv` and outputs compiled `ItemData` resource files (`.tres`) to `res://Data/Items/Loot/`.
- Allowed `item_id` prefixes: `gem_*`, `lrn_*`, `token_*`.

#### 3. Loot Rolling Engine (`LootTable.gd` & `LootItem.gd`)

- `LootTable.roll_table()` evaluates nested drop probabilities using Godot 4's `randf_range(0.0, total_probability)`.
- Rolled items return as typed `Array[ItemData]`, which are automatically added to `GameState.inventory` and reported in `victory_data` on battle completion.

#### 4. Party gear tokens (chests)

Drag these into any `DungeonChest.guaranteed_items` (or put them in a chest `LootTable`). On first open they expand into real class-tagged gear via `PartyGearLoot` — the token itself never enters inventory.

| Resource | `effects` | Result |
|---|---|---|
| `Data/Items/Loot/TokenPartyGear.tres` | `PartyGear` | 1 regular armor or weapon for the live party |
| `Data/Items/Loot/TokenPartyGearBone.tres` | `PartyGear:bone` (`effect_stat=armor`) | 1 Bone-tier armor piece (mid stats + Defense Up I) |
| `Data/Items/Loot/TokenPartyGearBoneSet.tres` | `PartyGear:bone:set` (`effect_stat=armor`) | A full Bone armor set (5 pieces) for every party member whose class has Bone gear (Broken Bone Marsh dungeon reward) |
| `Data/Items/Loot/TokenPartyGearAdv.tres` | `PartyGear:advanced` | 1 advanced armor or weapon |

Bone armor sets exist for Spartan, Shade, Warden, Amazon, Crusader, and Ghostblade (`armor_{class}_bone_{slot}`). Each piece grants `eff_defense_up_1` (2% DEF); a full five-piece set stacks to +10% DEF in combat. Armor is not class-locked on equip — class tags are loot targeting only.

Optional knobs on the token: `quantity` = how many pieces that slot rolls; `effect_stat` = `armor` / `weapons` / empty (both). Add the same token multiple times for independent rolls.

HypeChest still uses a child `PartyGearDrop` node for bulk rolls; tokens are the designer-friendly path for regular chests.

Positive *Up* status multipliers (Attack/Defense/Accuracy/Dexterity/Magic/Speed): level I/II/III = **2% / 5% / 8%**.


## Throwing items

Any item with **`is_throwable = TRUE`** can be thrown at enemies from the battle **ITEMS** menu (the button
reads **THROW**). Throwing stars, throwing knives, exploding potions... Set it in the last column of
`Loot.csv` (`is_throwable`) or `basic_items.csv` (column 21, `is_throwable`) and re-run the compiler, or tick
**Throwing > Is Throwable** on the item resource.

- **Target**: one enemy (pick from the target cards), or every enemy when `target_type = ALL_ENEMIES`
  (exploding potions). Battle only; one is used up per throw.
- **Power**: `attack_bonus` (or `effect_amount` when attack_bonus is 0).
- **DEX hits / crits; STR damages** (formulas + tuning in `CombatMath.gd` → "Throwing"):
  - hit chance = 80% + (DEX − target speed) × 2.5%, clamped 40–98%
  - damage = (power × 2 + STR) × (1 + STR × 0.05) − half the target's defence (min 1); weakness / resist
    from `effect_element` (RANGED when none)
  - crit chance = DEX × 1% (max 35%), crits do ×1.5
  - plus the item's `effects` Burn / Freeze / Stun chance and any `granted_status_effects` on a hit
- Example: Steel Shuriken (power 4) from a STR 14 thrower at a defence-6 enemy ≈ 34 damage
  (a STR-28 melee swing does ~23); hit chance still uses DEX.

Throwable now: **Steel Shuriken** / **Holo-Shuriken** (Ghostblade kit — a new Ghostblade starts with 5 in the
pack), **Throwing Knife** (seeded for Deadly Throw classes), **Kunai**, and **Ember Flasks** (also a weapon, see `THROWING.md`).

## Crafting and guaranteed drops

- Author new gem and quest items in `Data/Loot.csv`. The Power Cell uses `token_power_cell` with type QUEST. Run BuildLoot before dependent compilers.
- The optional `guaranteed_loot` column in `Data/Enemies.csv` accepts a Loot item ID. Set `drops_loot` to TRUE. BuildEnemies emits an EnemyData loot table with one guaranteed entry. Enemies with no table still use the existing fallback when drops are enabled.
- `Data/recipes.csv` has one output ID followed by four ingredient ID and count pairs. Leave unused pairs empty. Use compiled items with quantity one and positive whole counts. Each row yields one item. Run `godot --headless --path . -s Scripts/Utilities/BuildRecipes.gd` after editing. The recipe book uses resource references so exports need no runtime CSV parsing.
- Ask Nine → Craft checks inventory space after accounting for stacks consumed. The south gate needs a Power Cell (6 Data-Quartz and 2 Neon Rubies). Update Nine's gate caption and regenerate the matching voice if those costs change. The two potion recipes spend the same gems. Patrols replenish so the gate remains reachable.

## Gem torches

- One torch per gem: `torch_<gem>` rows in `Data/Loot.csv`. The last column, `torch_color` (hex, no `#`), colours the light, the flame and the fog glow, and is what makes an item a torch (`ItemData.is_torch()`). Recipes cost 2 of the gem (`Data/recipes.csv`). After an edit run BuildLoot, then `--import`, then BuildRecipes.
- A lit torch burns down in `GameState.TORCH_BURN_SECONDS` (240 s) of exploring. Battles, menus and dousing stop the clock. `current_durability` is the percent left of the top torch in the stack, so it saves with the pack. From 25% the light and flame shrink and stutter (`TORCH_LOW_FUEL`), with toasts at 25% and 8%. At 0 that torch is used up and it goes dark; the next one has to be lit by hand.
- Spares can be crafted and stack. An owned torch adds a LIGHT / DOUSE button next to CRAFT, plus how many are left and how much of the current one. USE in the item menu lights one too.
- Ask `GameState.is_torch_lit()` whether there is light, `get_torch_fuel()` and `get_torch_strength()` for how much.
- `GameState.active_torch_id` is the torch in hand (saved, along with whether it is lit). F or the HUD Torch button toggles it through `PlayerTorchController`; without a torch it only shows a hint.
- The model on screen is `Scenes/3D/HeldTorch.tscn` (`torch_held.glb` = the dungeon torch without its wall plate). Side, position and light strength are exports on `PlayerTorchController` in `Scenes/Player.tscn`. It is put away during battles, the light stays on.
- Enemies without a loot table drop a gem half the time, weighted by `CombatManager.GEM_DROP_WEIGHTS`.

## Crescent Staff
The Sea Monster in VeroWood registers WeapCrescentStaff as a victory prize. Fleeing or losing clears the pending prize. Boss equipment can exceed the pack limit to preserve the prize. Normal pickups still need space.
Two-handed BASH, medium reach, +36 attack, +4 speed, 1.5× spell damage. The crescent_staff_bash swing selects CrescentStaffModel and resolves to staff_bash. Ordinary staffs use StaffModel.

## Inventory stacks and slots

- A stack holds at most 99 (`Inventory.MAX_STACK`). `add_item()` tops up open stacks, then starts new ones. If a stackable item
  doesn't fit completely, nothing is added and it returns false. Older saves are split on load (`normalize_stacks()`); a pack
  that ends up over `max_slots` keeps everything.
- Equipping ammo or throwables fills the hand to 99 and leaves the rest in the pack.
- Every inventory grid is `Scenes/UI/CharacterInventoryGrid.tscn`: 12 x 4 squares, or 5 columns on phones. One square is
  `Scripts/UI/inventory_slot.gd`: border, 2 px gap, icon, and the amount badge in the bottom-right corner. The badge covers that corner of the icon,
  so potion strength numbers are drawn in the top-left corner. Keep that for new icon art.
