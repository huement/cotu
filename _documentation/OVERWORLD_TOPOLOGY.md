# Revised Overworld Topology (MVP Alignment)

Source diagram: `assets/MAP_DIAGRAM-*.png` (chat / Cursor assets). This markdown is the agent-facing reference — prefer it over the image.

## Legend

| Tag | Meaning |
|---|---|
| **Starter** | Tutorial / beginning map |
| **Built** | Existing Godot zone |
| **Town (MVP)** | Greco-Roman forest hub town goal |
| **Ruins (MVP)** | Above-ground dungeon goal |
| **Interstitial** | New forest buffer between built zones |
| **Water barrier** | Hard natural block (not a travel route) |
| **Future** | Planned / not required for current MVP |

## Hub model

**Feroshaw** is the main crossroads. Almost every other outdoor zone hangs off one of its gates. The starter grove connects to Feroshaw from the north.

```
                         GREEN GROVE
                       (Starter / Tutorial)
                              |
                         Tutorial Exit
                              v
  Forgotten Ruins <-- Castle Hollow <-- Witch Hut <-- Evershaw <-- VEROWOOD <-- West Gate(2) --+
  (Ruins MVP)           (Built)             (Built)                  |
                                                                     |
  RED CRAG <-- Trail Exit(8) -- STONE TRAIL <-- SW Pass(4) -- FEROSHAW
  (Future)                      (Built)                      (Built hub)
                                                                     |
                              +-- Well(1) --> LESSER WILDS --(LH)--> SUNKEN MERE
                              |                 (Built)              (Water barrier)
                              |
                              +-- East Gate(3) --> EAST MARSH ----> SYLVANIA
                                                   (Buffer)          (Town MVP)
```

## Zones

### Green Grove — Starter / Beginning Map
- **Scene:** `Scenes/GreenGrove.tscn`
- **Role:** Starter patrols and searches. Craft a Power Cell and install it at the south gate.
- **Exits:** South gate → **Feroshaw**. Hidden northeast CryptHole → **Root Hollow** → CaveExitArrival.
- Search within two steps of the western trail at (-32, -26) to open the tree wall. The clearing has two stronger patrols, six throwing knives and a second chest with potions. The passage stays open across visits.
- **Does not connect to:** Stone Trail or VeroWood.

### Feroshaw — Main Crossroads Hub (Built)
- **Scene:** `Scenes/FeroShaw.tscn`
- **Role:** Central outdoor hub after the tutorial.
- **Gates (diagram IDs):**
  | ID | Gate | Destination |
  |---|---|---|
  | — | North / Tutorial entry | From **Green Grove** |
  | 2 | West Gate | **VeroWood** |
  | 3 | East Gate | **East Marsh** |
  | 4 | SW Pass | **Stone Trail** |
  | 1 | Well | **Lesser Wilds** |

### VeroWood — Dense Forest (Built)
- **Scene:** `Scenes/VeroWood.tscn`
- **Smugglers' cache** — Read the sign at (-10, -15) and follow the trail west past the crab pond. Search between the lanterns at (-27, -14), then navigate the hedge maze to reach `VeroWoodTreasure` at (-36, -20). The chest holds 50 gold, six potions, six throwing knives and two each of the regular and advanced party gear tokens.
- **Boundary** — WallMap forms a continuous barrier outside FloorMap. WallMap2 and WallMap3 form a second, dashed row. HedgeMaze uses the forest replacer with VeroWoodHedge for the inner passages.
- **Connections:** East Gate(6) ↔ Feroshaw · West Path(7) → Evershaw (four shards)

### Evershaw and Witch Hut
- **Scenes** — `Scenes/Evershaw.tscn` and `Scenes/WitchHut.tscn` inherit `Scenes/Environment/ForestBase.tscn`.
- **Route** — Search four lantern-lit totems, then Search a bone shrine under a dead tree. The shrine fades directly to the hut trail. Defeat the witch and Search the cauldron to reach Castle Hollow. The Castle Hollow return gate goes straight to VeroWood.
- **Streaming** — `Scripts/Dungeon/ForestGenerator.gd` builds 13×13 sections with matching crossings, each with its own trees, grass and encounters. Sections are generated five cells before the edge and retired nine cells beyond it. Only live seeds and relic states persist alongside the bone count and witch result in `GameState.environment_states["Evershaw"]["skeleton"]`. Revisited sections generate anew. Every third generated section guarantees a totem until the set is complete, then new sections always have shrines.
- **Combat** — Forest and hut enemies use the rounded mean level of occupied party slots when battle starts. The witch gains two more levels. Alligator bites push one cell away from the pool if the landing cell is free.
- Both maps are available in the debug map list. Edit the hut, witch, pot and pool markers in WitchHut. The approach trail is laid at runtime.

### Castle Hollow — Deep Woods (Built)
- **Scene:** `Scenes/CastleHollow.tscn`
- **Fireballs** — Until the Cinder Wizard falls in the keep, each visit starts with a five-second delay and a three-second marked drop. Dodge it to trigger a low shot and a second drop. Regular rolls have a 50% chance every 90–120 seconds south of the maze or 45–60 seconds north of it. The maze and hall are safe. At night, lighting a torch enables precise shots and dousing it cancels incoming fire. A direct hit costs up to 20% max HP per living cat, with a 1 HP floor. A two-tile move clears a centered drop.
- **Meadows** — Follow the broken paving from (27, 72) toward the maze. Across the river the road forks west to the four-faced monument at (5, -27) and east to the lake. Edit the ruins and paths in `Scenes/Environment/HollowMeadows.tscn`.
- **Role:** Search the carved stone beside the Petals Around the Rose gate (31, 48). The hedge maze takes 64 steps to (31, 32). A second stone at (36, 46) hints at Opposite Sum, which awards the Glass Crest.
- **Bridge and keep** — Approach the Bridge Warden at (31, 29) to fight for the Iron Crest. Search the amber altar at (35, -27) with both halves to raise `Scenes/Environment/SunkenKeep.tscn`, then Search the gate to enter the hall. `Scripts/Environment/CastleHollow.gd` tracks the crests and opened passages in the map save so a full pack cannot block progression.
- **Connections:** Witch Hut cauldron → entrance `SpawnPoint` · return gate → VeroWood `SpawnPointWest` · north gate locked (Forgotten Ruins) · cave mouth locked

### Forgotten Ruins — Above-Ground Dungeon (MVP goal)
- **Connections:** East ← Castle Hollow · South Exit (future)

### Stone Trail — Mountain Maze (Built)
- **Scene:** `Scenes/StoneTrail.tscn`, built by `GenerateStoneTrail.gd` (layout in `StoneTrailLayout.gd`, one seed)
- **Connections:** south gate ↔ Feroshaw (`SpawnPoint` / `SpawnPoint_StoneTrail`) · north gate ↔ Gloom Reach (`SpawnPoint_GloomReach`)
- **Shape:** forest at the bottom → rock maze → main cave → plaza → snowy upper maze → boss → north gate. The two halves touch only through
  the three-floor cave (`CAVE_LEVELS.md`). Three one-room caves: two below, one above.
- **Planned shortcut (puzzle not built):** a hidden passage already runs from the plaza (`ShortcutPuzzleSpot`) down to the old camp near the
  start. It is solid rock until something calls `StoneTrailLevel.unlock_shortcut()`; that is saved.
- **Fights** use their own room, `Scenes/Environment/StoneTrailBattle.tscn`.
- **Not connected to Green Grove.**

### Red Crag — Desert Mesa (Future)
- **Connections:** ← Stone Trail (Trail Exit)

### East Marsh — Buffer Zone (planned / partial)
- **Connections:** ← Feroshaw (East Gate) · → Sylvania

### Sylvania — Town, Greco-Roman Forest Hub (MVP goal)
- **Connections:** ← East Marsh

### Lesser Wilds — Coastal Untamed Woods (Built / partial)
- **Connections:** ← Feroshaw (Well) · Gate Barrier/Edge (LH) → Sunken Mere (blocked)

### The Sunken Mere — Great Lake (Water barrier)
- **Role:** Impossible natural barrier. Not a traversable MVP route.

## Implementation notes (current wiring)

- New game default map: **Green Grove** (`GameState.NEW_GAME_MAP` → `SpawnPointNewGame`).
- Green Grove stone gate → **FeroShaw** (`Scenes/FeroShaw.tscn`), arrival `SpawnPoint`.
- Feroshaw has a north-side return gate → **Green Grove**. The south gate stays powered after installation.
- Stone Trail never links to Green Grove (only Feroshaw ↔ Stone Trail ↔ Red Crag).

## Sylvian Ruins — Winter Market

The western town gate in Broken Bone Marsh requires three collected Arcanum Shards and leads to `Scenes/SylvianRuins.tscn` at `SpawnPoint`. The southern arch returns to `SpawnPoint_W` in the marsh. There are no combat encounters in town. Three rock tentacles guard side areas.

Follow the lanterns north past two clue stones to the Polar Bears lock (`sylvian_market`). Beyond it, the western apothecary sells potions and remedies, the eastern armoury sells weapons and gear, and the northern bookshop sells spell books and skill crystals. The shells, fallen machines and pillar groups live in `Scenes/Objects/Sylvian/`.

### Gloom Reach summit fort

Enter from Stone Trail at the south tree line, facing north. The western trail to
`CaveLevel1` starts at the bone totems. Use SEARCH on `Fort/Ossuary` to reveal
the passage. The eastern gate to `GloomReachDungeon_Upper` is independent.
`Environment/BossStatue` summons Slime Lord and removes `Fort/Portcullis`
when the boss falls or when its saved victory flag is restored.

`Scripts/Environment/GloomReach.gd` registers the cliff footprints and missing
floor edges with MapManager. Keep the gate openings clear of cliff cells.
The scene uses local copies of the ground and cliff meshes for frost, plus
Sylvian masonry on WallMap2 and the curtain walls.
