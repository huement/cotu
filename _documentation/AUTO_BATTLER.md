# Auto Battler

Plays party turns by rules the player sets per character. Replaced the old "repeat last turn" AUTO button on 2026-12-27.

| Piece | File |
|---|---|
| Rules: what a character does this turn (pure, no UI) | `Scripts/Combat/AutoBattle.gd` → `AutoBattle.decide()` |
| Menu (built in code, pauses the game) | `Scripts/UI/Menus/AutoBattler/auto_battle_menu.gd` + `auto_battle_action_page.gd`, `auto_battle_defense_page.gd`, `auto_battle_row.gd` |
| On/off switch and settings | `GameState.auto_battle_enabled / _stopped / _configs`, `set_auto_battle()`, `auto_battle_config(cat)` |
| Saved in | each save slot (`SaveGame.gd`), written with a normal save |
| Runs a turn | `BattleHUD._execute_auto_action()` when `combatant_turn_ready` arrives |
| Hard Battle check, stop after two deaths | `CombatManager` |
| Tests | `tests/combat/test_auto_battle.gd`, `tests/ui/test_auto_battle_menu.gd` |

## Opening it

The button next to the minimap, `B` (input action `auto_battle_menu`), `[ AUTO ]` on the character sheet, or the AUTO
button in battle. All of them emit or lead to `SignalBus.auto_battle_menu_requested(slot_index)`. The battle button only
opens the menu; it never toggles. Green text = on, warning sign (`ui/BATTLE/cmd_auto_disabled.png`) = the game switched
Auto off. It hides, greys out and returns with the other battle buttons, whether Auto is on or off. Auto turns never bring the
buttons back, so while Auto is on the turn panel (bottom left) reads "AUTO: TAP HERE" and opens the menu when tapped.

## Order of decisions for one turn

1. **No Primary set** → wait for the player, even with Auto on.
2. **Defense**: up to two "HP below X% → Defend / Use item / Run" rules. The lowest matching % wins. Use item picks the
   smallest potion that fills the character up, else the strongest. Group potions only when "Group heal?" is YES, and
   then only if two or more are below the rule's %, or no single potion is left. No potions → next rule, then a normal turn.
3. **Secondary**, when its "Use when" is *Initial action* (this character's first turn) or *Hard battle*.
4. **Primary**.
5. **Secondary**, when its "Use when" is *Primary can't be used* (not offered when Primary is Attack).
6. Plain **Attack**.

An ability can't be used when: it would dip into the MP Reserve % (rounded up), the character is silenced, ammo is out,
nobody is below the "Heal when HP is below" %, or the buff / debuff is still running on the target.

**Skills on offer** (`AutoBattle.abilities_for`): known combat skills, class signatures, and Brew Flasks. "Skill" and "Magic"
are always listed; a character with nothing usable gets a note and still counts as not set up. Left out: passives, and the
signatures that only prepare the next attack or spell (`SignatureBattle.ATTACH`, e.g. Arc Flash), since those need a second
choice in the same turn. A signature is skipped while its own rule isn't met (once per battle, front row, empty hands, needs
Catalyst...) or it would be wasted (`SignatureBattle.worth_using`). Brew Flasks runs only when no flasks are left in hand or
pack. `CombatManager.can_auto_use()` answers all of this. It must say no to anything the battle would refuse: a refused
action reopens the turn, and Auto would pick it again forever.

**Hard battle** = enemy average max HP at least 1.5× the party's, or average level 3+ higher. Decided once, at battle start.

**Stop**: when a second party member falls in one battle, Auto switches itself off and stays off (later battles too) until
the player turns it on in the menu. The limits are constants at the top of `AutoBattle.gd`.

## Settings shape

`auto_battle_configs[AutoBattle.key_for(cat)]`. The defaults are in `AutoBattle.default_config()`; everything loaded from a save goes through
`AutoBattle.sanitized()`, so new keys need a default there. An ability the character no longer knows counts as "can't be used".
