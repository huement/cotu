# Nine dialogue and crafting

`Scenes/UI/NineHUD.tscn` is the HUD's `%NineHud` instance. The top card leaves the minimap, Ask Nine and party portraits accessible during ordinary speech. `Scripts/UI/NineFace.gd` draws the blinking pixel monitor, mouth and waveform using the Voice bus spectrum. `Scripts/UI/NineHUD.gd` owns the queue, scrolling, timing and choices.

## Dialogue

- Emit `SignalBus.nine_speak_requested.emit("grove-loot")` for an ordinary line. DungeonHUD forwards the basename to Nine. Hints wait for menus, combat and victory screens to close. Gate and cave feedback can interrupt ordinary speech.
- Every basename in `Audio/Voice/*.mp3` needs matching text in `Scripts/UI/NineLines.gd`. The caption stays through playback and has a reading timer even without audio. Long text scrolls automatically until touched. Scroll manually by dragging or using the wheel. Double-click or double-tap the card to dismiss it.
- Emit `SignalBus.nine_choice_requested.emit("grove-unlock", _install)` for a question. Yes runs the callback after restoring the previous pause state. No, Escape and combat cancel it. A double-click cannot accept it. Recheck the item and gate state in the callback.
- Within UI code, `show_message(message, clip, confirm, seconds)` accepts text alone, an optional clip basename, an optional Yes callback, and an optional display time. Zero uses text length. `read_delay` controls extra reading time.
- For a new line, put the caption in a UTF-8 text file named after the clip. From the game root, run `~/Developer/robot_tts/.venv/bin/robot-tts /path/to/clip.txt --godot -o Audio/Voice`. Import the MP3. The default blend matches the existing Nine voice. Run `tests/ui/test_nine_dialogue.gd` to check coverage and dismissal.

## Green Grove

`Scripts/Environment/GreenGrove.gd` schedules first-use hints and records wins in the save's environment states. Look for the paving at the start. Search within two tiles for supplies, then try the longer trail in the northeast. Search within four tiles of the rock pile to open Root Hollow. Walk up and search facing the opening to descend.

Use **Ask Nine → Craft** or the exploration toolbar’s pink crystal to see recipes and owned counts. Back returns to the menu or to exploration respectively. The menu lives inside `HudNineMenu`, which owns pausing and battle dismissal. `Scenes/UI/Crafting.tscn` shows the compiled book. `Scripts/Progression/Crafting.gd` checks quantities, capacity and the unique Power Cell. See `ITEMS_AND_LOOT.md` for editing recipes.

Slimes drop Data-Quartz. Savages emerge at dusk and drop Neon Rubies. Rest away from enemies to advance the clock. Search facing the south gate with a cell to install it and travel. The gate remembers power on subsequent visits.
