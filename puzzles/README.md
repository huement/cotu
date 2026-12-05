# Door lock puzzles (`res://puzzles/`)

Every lock is a `DoorLockPuzzle` (extends `DungeonInteractable`). It has a `puzzle_id`, sits in
group `&"door_lock_puzzles"`, emits `puzzle_solved(puzzle_id)`, implements `get_clue_data()`, and
applies the "Failure Penalty" (HP damage) on a wrong answer. Drop a scene from `scenes/` into a level
and set `unlocks` to a node that has `unlock()`. `scenes/PuzzleDemo.tscn` opens every lock.

| Scene | Kind | Player answers |
|---|---|---|
| `PinLockPuzzle` | `pin` | the digit code (`CodeLockPanel`) |
| `PetalsRosePuzzle` | `petals_rose` | sum of (face - 1) over odd faces |
| `PolarBearsPuzzle` | `polar_bears` | bears (default) or holes + bears |
| `OppositeSumPuzzle` | `opposite_sum` | sum of hidden bottoms, 7 - top (or faces turned away) |
| `DiceMastermindPuzzle` | `dice_mastermind` | the dice code; runes glow green / amber / dim |
| `FarkleOfferingPuzzle` | `farkle_offering` | offer scoring sets to charge the tumblers before throws run out |

## Dice models

The dice puzzles show the game's 3D die (`Scripts/UI/Dice/DiceRoll3D.gd`), rolled to forced faces.
Each dice puzzle has a `dice_model` export (Dice Mastermind and Farkle use the same enum):

- **D666** (default): `resources/Objects/d666.glb`, a classic pip die. Opposite faces sum to 7.
  This was measured from renders (`preview/axes_d666.png`), so the 7-rule hints are literally true.
- **ACO**: `resources/Objects/dice_aco.glb`. Values are drawn as white tally-bar glyphs (1-6 bars,
  some running off the edge). The values and the 7-rule are the same, but the faces are much harder
  to read. **Hard mode:** use ACO on late or optional doors, or anywhere the reading itself should
  be part of the challenge.

The old rune die `d6.glb` (opposite pairs 1/2, 3/4, 5/6) is still the `DiceRoll3D` default for
level-up and `DiceRollPopup`. Puzzles never use it.

Face tables (`DiceRoll3D.MODEL_SPECS`) were measured from axis renders. `preview/dice_*_values.png`
shows `show_value(1..6)` for each model, as players see it.
