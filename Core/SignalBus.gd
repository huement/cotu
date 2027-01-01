@warning_ignore("unused_signal")
# res://Core/SignalBus.gd
extends Node

enum Direction {
	NORTH,
	EAST,
	SOUTH,
	WEST,
}
enum CombatPhase {
	SELECTION,
	EXECUTION,
	RESOLUTION,
}

# Exploration & Navigation
signal party_moved(new_grid_pos: Vector3i, facing: Direction)
signal party_roster_updated(roster_slots: Array)
signal map_landmark_revealed
signal day_night_changed(is_night: bool)

# Combat Triggers
signal combat_started(enemy_data_or_group: Variant, player_party: Array, enemy_facing: String)
signal combat_ended(victory: bool)
## Every party member is down (emitted right after combat_ended(false)). Not sent for fleeing.
signal party_defeated
## CombatManager's watchdog found a running battle with the battle HUD hidden; HUD shows it again.
signal battle_hud_recovery_requested(enemy_data_or_group: Variant, player_party: Array)
signal combat_phase_changed(new_phase: CombatPhase)

# Combat Actions & Escapes
# Active Time Battle (ATB) Engine
signal turn_meter_updated(combatant_id: String, percent: float)
signal combatant_turn_ready(combatant_id: String, slot_index: int)
signal player_action_selected(slot_index: int, action_type: StringName, target_index: int)
signal character_guarded(character_index: int)
signal party_flee_attempted(success: bool)

# 3D Visual Enemy Animations
signal enemy_attack_started(enemy_id: String)
signal enemy_special_attack_started(enemy_id: String)
signal enemy_damaged_visual(enemy_id: String, damage: int)
signal enemy_charging_changed(enemy_id: String, is_charging: bool, attack_label: String)

# Vitals & Visual FX
signal character_health_changed(target_slot: int, current_hp: int)
signal character_mana_changed(target_slot: int, current_mana: int, max_mana: int)
signal character_status_changed(character: Resource)
signal enemy_back_row_advanced
signal battle_submenu_changed(open: bool)
signal enemy_health_changed(enemy_id: String, current_hp: int, max_hp: int)
signal chevron_flash_requested(is_player_hit: bool)
signal character_damage_flash_requested(target_slot: int, intensity: float, duration: float)

# 🎯 Progression & XP Signals
signal character_xp_changed(slot_index: int, current_xp: int, max_xp: int)
signal character_leveled_up(slot_index: int, new_level: int)
signal party_gold_changed(new_total: int, amount_changed: int)
## Opens the Level Up allocation screen for a party member (CatCharacter).
signal level_up_screen_requested(character: Resource)
## Opens the quartermaster / shop UI (optional stock override in data).
signal shop_requested(data: Dictionary)

# Popups & UI
signal popup_requested(action_type: StringName, data: Dictionary)
signal popup_confirmed(action_type: StringName, extra_data: Dictionary)
signal portrait_clicked(slot_index: int)
signal battle_victory_popup_requested(data: Dictionary)
signal time_period_changed(new_period: String)
## Nine voice assistant: basename under Audio/Voice/ (e.g. "intro" → intro.mp3).
signal nine_speak_requested(clip_basename: String)
signal nine_dismiss_requested(clip_prefix: String)
signal nine_choice_requested(clip_basename: String, on_yes: Callable)

# JUICE IT
signal camera_shake_requested(trauma: float)
## Raises camera trauma to this level when it is lower. Footfalls and approaches; does not stack.
signal camera_rumble_requested(trauma: float)
## Enemy spell casts carry formation IDs. An empty target ID means the player party.
signal spell_vfx_requested(anim_name: String, element: ItemData.ElementalBase, enemy_caster: String, enemy_target: String, windup: float)
signal edge_flash_requested(color: Color, duration: float)
## Slow "breathing" edge glow that loops until stopped. period <= 0 stops it (fades out).
signal edge_pulse_requested(color: Color, period: float)
signal audio_effect_requested(effect_name: StringName)
signal target_vfx_requested(enemy_id: String, vfx_frames: SpriteFrames, trauma_amount: float)
signal screen_slice_requested()
## Shader VFX (VFXManager autoload, res://vfx/). effect_id: VFXRegistry.EFFECTS key such as
## &"fire_burst". target: Vector2 screen px, Vector3, Node2D/Node3D/Control, enemy id String, or null
## (enemy row). params: see VFXParams (duration, delay, color, intensity, scale, shader{}...).
signal vfx_requested(effect_id: StringName, target: Variant, params: Dictionary)
## CombatManager: a skill / spell is being used (before its animation signals). VFXManager plays the
## ability's VFXSequence template (SkillData / SpellData.vfx_sequence) if it has one.
signal ability_vfx_started(ability: Resource, caster_is_player: bool, target_count: int)
## One big slash on the exploration HUD (environmental hazards)
signal hazard_slash_requested()
# Weapon Animation & Impact Synchronization
signal weapon_impact_occurred
signal weapon_animation_finished
signal weapon_swing_requested(anim_name: String)
## WeaponAnimator: raise the equipped shield (Defend, or blocking a hit while guarding with one).
signal shield_raise_requested()
## ThrowAnimator clips: "big_potion_throw", "knife_throw", "star_throw".
signal throw_requested(anim_name: String)
signal throw_animation_finished

## Lore object scare: aura overlay + image flash (see LoreScareFX)
signal lore_scare_requested(data: Dictionary)

# --- Boss Cutscenes (Scripts/Cutscenes/BossVillainCutscene.gd) ---
## The first Power Cell installation waits for the warning before crossing the gate.
signal grove_warning_requested(on_finished: Callable)
signal mountain_warning_requested(on_finished: Callable)
## A boss asks for its villain cutscene. `ending` is a BossCutsceneEnding: the boss's dialog and
## what happens to the party afterwards (drain / forced fight / travel). null = cutscene only.
signal boss_cutscene_requested(cutscene_id: String, anchor_position: Vector3, ending: Resource)
## The cutscene tells the boss placed in the level to show itself (true) or vanish again (false).
signal boss_cutscene_villain_visible(cutscene_id: String, shown: bool)
signal boss_cutscene_finished(cutscene_id: String)

# Logging / Displaying Messages
signal log_message_emitted(formatted_text: String, color_hex_or_name: String)
signal show_toast(message: String, is_error: bool)


# AUDIO SIGNALS	
## Emitted when player steps or turns; passes distance to nearest enemy and visibility status
signal enemy_proximity_changed(min_grid_distance: int, current_tier: int)

## Emitted when an enemy alarm or proximity clicker is triggered
signal proximity_alert_triggered(alert_level: int) # 0 = Safe, 1 = Nearby (Clicker 1), 2 = Close (Clicker 2), 3 = Critical (Alarm)

## Open the Auto Battler menu on this party slot (-1 = the first character). DungeonHUD owns the menu.
signal auto_battle_menu_requested(slot_index: int)
## Auto was switched on or off, by the player or by the game (GameState.auto_battle_stopped).
signal auto_battle_changed(enabled: bool)

## An Arcanum Shard was collected (Scripts/Objects/ArcanumShard.gd -> ShardLedger.collect).
signal shard_collected(shard_id: String, level_name: String)


# --- Weather & Atmosphere ---
## Emitted by map events, bosses, or scripts to roll a storm in or shift intensity (0.0 to 1.0).
signal storm_requested(target_amount: float, duration_sec: float)
## Emitted to gradually clear active weather back to baseline (storm_amount -> 0.0).
signal weather_clear_requested(duration_sec: float)
## Emitted by cutscenes or scripted strikes to force an immediate lightning bolt (0.0 to 1.0).
signal lightning_flash_requested(intensity: float)
## Emitted by WeatherController whenever storm_amount updates so overlays and UI stay in sync.
signal weather_changed(storm_amount: float)
## Emitted when the player toggles their handheld torch / lantern on or off.
signal torch_toggled(is_lit: bool)
## Emitted when resting advances the world clock (used by dungeon respawn checks).
signal world_hours_advanced(new_total_hours: float, delta_hours: float)
