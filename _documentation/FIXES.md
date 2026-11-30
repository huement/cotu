# FIXES

### 1\. Game Design Solutions for Your 5 Tasks
Before unleashing the agents, feed them clear specs for your puzzles, pixel-art ground shader, and skill VFX so they don't hallucinate generic mechanics:
* **More Dice-Based Door Puzzles (alongside** ***Petals Around the Rose*****):**
  * **Polar Bears Around the Ice Hole:** Only odd dice faces (1, 3, 5) have a center pip ("ice hole"); the pips surrounding that center pip are "polar bears" ($1 \rightarrow 0$, $3 \rightarrow 2$, $5 \rightarrow 4$). The door displays 5 dice and asks for the bear count.
  * **Liar's / Pip Sum Deduction (Mastermind with Dice):** The player rolls or rotates 4 dice dials on a stone lock. After each attempt, runes glow **Green** (right face, right slot), **Amber** (right face, wrong slot), or **Dim** (not in code)—a tactile RPG spin on Mastermind/Wordle using die faces 1–6.
  * **Opposite-Face Sum Lock:** Standard Western dice always have opposite faces summing to **7** ($1\leftrightarrow6, 2\leftrightarrow5, 3\leftrightarrow4$). Show 3–4 visible top faces on a door mechanism and ask the player to input the hidden "bottom" faces touching the pedestal.
  * **Farkle / Threshold Offering:** Roll 5–6 dice with limited re-rolls; the player must lock specific scoring combinations (e.g., three-of-a-kind or a straight 1–6) to charge 3 runic tumblers before running out of throws.
* **Ways to "Find" the 4-Digit PIN in the World:**
  * **Environmental Counting:** The player has to observe the room around the level—e.g., *4 stone columns, 2 stone obelisks, 7 stone cubes, 1 stone ring* $\rightarrow$ 4271, hinted at by an inscription like *"Count what remains in stone."* I HAVE ADDED A SCENE CALLED “RUINED_OBJECTS” Scenes/Objects/RuinedObjects.tscn that has 4 stone models that will work for this. 
  * **Torn Journal / Signposts:** Split the digits across two nearby interactables (e.g., a note carved into a stone gives the first two digits as a year or ration count; a different stone gives the next to. ). We already have stones, so they just need to be intractable / searchable, and when searched they return a digit, or two digits. 
  * **Cat Mask**: there is a Bastet cat mask used in the Scenes/dungeon_map.tscn hide that mask somewhere in the level and touching it gives you a riddle with the answer. 
* **Pixel-Art Ground Filtering (Preserving Existing Paths):**
  * Instead of redrawing all your ground textures (which risks breaking path seams), have an agent write a **Godot Spatial/CanvasItem Shader** applied to your existing terrain material. It quantizes UVs to a texel grid (floor(uv * pixel_density) / pixel_density), applies subtle ordered Bayer dithering, and snaps RGB colors to a restricted retro palette (posterize / LUT lookup). Your paths stay aligned to the exact same UV coordinates while looking crisp and pixel-art styled.
* **Shader-Driven Spell & Skill Animations:**
  * Godot .gdshader files are text-based, making them ideal for Claude Code. Agents can build modular ShaderMaterial + GPUParticles2D/GPUParticles3D scenes for:
    * **Slash / Melee Skills:** UV-scrolling crescent arc shader with alpha dissolve and hit-stop flash.
    * **Elemental Spells:** Noise-distorted fireball/ice/lightning shaders using FastNoiseLite textures, radial shockwave rings, and screen-space chromatic aberration/distortion pulses.



#Shards