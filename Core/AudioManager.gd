# res://Core/AudioManager.gd
extends Node

@export var sfx_pool_size: int = 16
@export var sfx_3d_pool_size: int = 8
@export var base_audio_dir: String = "res://Audio/"

var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_3d_pool: Array[AudioStreamPlayer3D] = []
var _sfx_index: int = 0
var _sfx_3d_index: int = 0

var _ambient_player: AudioStreamPlayer
var _rain_player: AudioStreamPlayer
var _bgm_player: AudioStreamPlayer
var _ui_player: AudioStreamPlayer
var _voice_player: AudioStreamPlayer

# Enemy Ambient Loop Registry (EnemyType String -> AudioStreamPlayer)
var _active_enemy_loops: Dictionary = {}
var _is_in_combat: bool = false
var _current_bgm_request: Variant = null
## resource_path of the track currently assigned to _bgm_player (for same-track checks after duplicate).
var _current_bgm_path: String = ""
## When false, the track plays once (the intro). Looping tracks restart when they finish.
var _bgm_loop: bool = true

var _is_left_foot: bool = true

## True while something (e.g. the Game Over screen) owns the audio: level music won't auto-resume.
var hold_music: bool = false


func _ready() -> void:
	_ui_player = AudioStreamPlayer.new()
	_ui_player.name = "UIPlayer"
	_ui_player.bus = &"UI" if AudioServer.get_bus_index("UI") != -1 else &"Master"
	_ui_player.process_mode = Node.PROCESS_MODE_ALWAYS # menus that pause the game still click
	add_child(_ui_player)
		
	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "VoicePlayer"
	_voice_player.bus = &"Voice" if AudioServer.get_bus_index("Voice") != -1 else &"Master"
	add_child(_voice_player)

	_initialize_audio_channels()
	
	var bus: Node = SignalBus if is_instance_valid(SignalBus) else get_tree().root.get_node_or_null("SignalBus")
	if is_instance_valid(bus):
		if bus.has_signal(&"combat_started") and not bus.combat_started.is_connected(_on_combat_started):
			bus.combat_started.connect(_on_combat_started)
		if bus.has_signal(&"combat_ended") and not bus.combat_ended.is_connected(_on_combat_ended):
			bus.combat_ended.connect(_on_combat_ended)
		if bus.has_signal(&"spell_vfx_requested") and not bus.spell_vfx_requested.is_connected(_on_spell_vfx_requested):
			bus.spell_vfx_requested.connect(_on_spell_vfx_requested)


func _initialize_audio_channels() -> void:
	for i in range(sfx_pool_size):
		var asp := AudioStreamPlayer.new()
		asp.name = "SFXPlayer_%d" % i
		asp.bus = &"SFX" if AudioServer.get_bus_index("SFX") != -1 else &"Master"
		add_child(asp)
		_sfx_pool.append(asp)

	for i in range(sfx_3d_pool_size):
		var asp3d := AudioStreamPlayer3D.new()
		asp3d.name = "SFX3DPlayer_%d" % i
		asp3d.bus = &"SFX" if AudioServer.get_bus_index("SFX") != -1 else &"Master"
		asp3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		asp3d.unit_size = 2.0
		asp3d.max_distance = 12.0
		add_child(asp3d)
		_sfx_3d_pool.append(asp3d)

	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.name = "AmbientPlayer"
	_ambient_player.bus = &"Ambient" if AudioServer.get_bus_index("Ambient") != -1 else &"Master"
	add_child(_ambient_player)

	# Dedicated rain bed so storms layer over BGM + level ambient without stopping either.
	_rain_player = AudioStreamPlayer.new()
	_rain_player.name = "RainPlayer"
	_rain_player.bus = &"Ambient" if AudioServer.get_bus_index("Ambient") != -1 else &"Master"
	add_child(_rain_player)

	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BGMPlayer"
	_bgm_player.bus = &"Music" if AudioServer.get_bus_index("Music") != -1 else &"Master"
	add_child(_bgm_player)

	# Looping tracks restart here. One-shot tracks (see play_bgm's loop flag) do not.
	_bgm_player.finished.connect(_on_bgm_finished)


# ==============================================================================
# 0. BGM & AMBIENT MUSIC MANAGEMENT
# ==============================================================================
## Plays a dedicated background music track from a file path or AudioStream.
## [param loop] restarts the track when it ends. One-shot cues (the intro) pass false.
func play_bgm(stream_or_file_name: Variant, update_saved_request: bool = true, loop: bool = true) -> void:
	if update_saved_request:
		_current_bgm_request = stream_or_file_name

	var stream: AudioStream = null

	if stream_or_file_name is AudioStream:
		stream = stream_or_file_name
	elif stream_or_file_name is String:
		var raw_path: String = (stream_or_file_name as String).strip_edges()
		if raw_path.is_empty():
			return

		var clean_rel_path: String = raw_path.get_basename() + ".mp3"
		
		# Build potential paths to resolve relative subfolders (e.g. "Environment/" or "Music/")
		var candidate_paths: Array[String] = []
		if raw_path.begins_with("res://"):
			candidate_paths.append(raw_path)
		else:
			candidate_paths.append(base_audio_dir.path_join(clean_rel_path))
			candidate_paths.append(base_audio_dir.path_join("Music").path_join(clean_rel_path.get_file()))
			candidate_paths.append(base_audio_dir.path_join("Environment").path_join(clean_rel_path.get_file()))

		var found_path: String = ""
		for path in candidate_paths:
			if ResourceLoader.exists(path):
				found_path = path
				break

		if not found_path.is_empty():
			stream = load(found_path) as AudioStream
		else:
			push_error("AudioManager: Could not locate BGM audio file for '%s'. Checked candidate paths: %s" % [stream_or_file_name, candidate_paths])
			return

	if is_instance_valid(stream):
		var track_path: String = stream.resource_path
		if track_path == _current_bgm_path and _bgm_player.is_playing():
			return
		# Own a copy so looping doesn't mutate the cached import used elsewhere.
		var play_stream: AudioStream = stream.duplicate() as AudioStream
		if play_stream != null and "loop" in play_stream:
			play_stream.set("loop", loop)
		else:
			play_stream = stream
		_bgm_loop = loop
		_current_bgm_path = track_path
		_bgm_player.stream = play_stream
		_bgm_player.play()
		GameLogger.combat("BGM playing successfully: %s" % track_path)


func _on_bgm_finished() -> void:
	if _bgm_loop and is_instance_valid(_bgm_player):
		_bgm_player.play()


## Stops the currently playing background music.
func stop_bgm() -> void:
	if is_instance_valid(_bgm_player) and _bgm_player.is_playing():
		_bgm_player.stop()
	_current_bgm_path = ""


## Plays looping ambient environmental audio (e.g., "ghost", "dungeon_wind") without touching BGM.
func play_level_sound(sound_name: String) -> void:
	var clean_name: String = sound_name.get_basename()
	var file_path: String = base_audio_dir.path_join("Environment").path_join(clean_name + ".mp3")

	if ResourceLoader.exists(file_path):
		var stream: AudioStream = load(file_path) as AudioStream
		if is_instance_valid(stream) and _ambient_player.stream != stream:
			_ambient_player.stream = stream
			_ambient_player.play()


## Stops active environmental ambient audio.
func stop_level_sound() -> void:
	if is_instance_valid(_ambient_player) and _ambient_player.is_playing():
		_ambient_player.stop()


## Starts looping rain (Audio/Environment/rain-loop.mp3) on the Ambient bus without touching BGM or level ambient.
func start_rain_loop(volume_linear: float = 1.0) -> void:
	if not is_instance_valid(_rain_player):
		return
	var file_path: String = base_audio_dir.path_join("Environment").path_join("rain-loop.mp3")
	if not ResourceLoader.exists(file_path):
		push_warning("AudioManager: Rain loop not found at %s" % file_path)
		return
	if not _rain_player.is_playing() or _rain_player.stream == null:
		var stream: AudioStream = load(file_path) as AudioStream
		if not is_instance_valid(stream):
			return
		var play_stream: AudioStream = stream.duplicate() as AudioStream
		if play_stream != null and "loop" in play_stream:
			play_stream.set("loop", true)
		else:
			play_stream = stream
		_rain_player.stream = play_stream
		_rain_player.play()
	set_rain_loop_volume(volume_linear)


## Updates rain loop loudness (0..1 linear). Does not start playback.
func set_rain_loop_volume(volume_linear: float) -> void:
	if not is_instance_valid(_rain_player):
		return
	var clamped: float = clampf(volume_linear, 0.0, 1.0)
	_rain_player.volume_db = linear_to_db(maxf(clamped, 0.0001))


## Stops the looping rain bed.
func stop_rain_loop() -> void:
	if is_instance_valid(_rain_player) and _rain_player.is_playing():
		_rain_player.stop()
	if is_instance_valid(_rain_player):
		_rain_player.stream = null


## Plays one random thunder clip (thunder-1..thunder-4) on the SFX pool so it stacks over rain/BGM.
func play_thunder(volume_db: float = 0.0, pitch_scale: float = 1.0, preferred_streams: Array[AudioStream] = []) -> void:
	var stream: AudioStream = null
	if not preferred_streams.is_empty():
		var candidates: Array[AudioStream] = []
		for s: AudioStream in preferred_streams:
			if is_instance_valid(s):
				candidates.append(s)
		if not candidates.is_empty():
			stream = candidates[randi() % candidates.size()]
	if stream == null:
		var paths: Array[String] = [
			base_audio_dir.path_join("Environment").path_join("thunder-1.mp3"),
			base_audio_dir.path_join("Environment").path_join("thunder-2.mp3"),
			base_audio_dir.path_join("Environment").path_join("thunder-3.mp3"),
			base_audio_dir.path_join("Environment").path_join("thunder-4.mp3"),
		]
		var existing: Array[String] = []
		for p: String in paths:
			if ResourceLoader.exists(p):
				existing.append(p)
		if existing.is_empty():
			push_warning("AudioManager: No thunder-*.mp3 clips found under Audio/Environment/")
			return
		stream = load(existing[randi() % existing.size()]) as AudioStream
	if not is_instance_valid(stream):
		return
	var player: AudioStreamPlayer = _get_next_sfx_player()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch_scale
	player.play()


# ==============================================================================
# 1. WEAPONS & COMBAT SFX
# ==============================================================================
func play_attack_sound(weapon_type: String) -> void:
	var type_upper: String = weapon_type.to_upper()
	var filename: String = "physical.mp3"

	if "BLADE" in type_upper or "SLASH" in type_upper or "SWORD" in type_upper:
		var blade_files: Array[String] = ["blade.mp3", "blade-2.mp3"]
		filename = blade_files.pick_random()
	elif "BASH" in type_upper or "STAFF" in type_upper or "BLUDGEON" in type_upper:
		filename = "bash.mp3"
	elif "RANGED" in type_upper or "BOW" in type_upper or "SHOOT" in type_upper:
		filename = "ranged.mp3"
	elif "UNARMED" in type_upper or "PUNCH" in type_upper or "KICK" in type_upper:
		filename = "unarmed.mp3"
	elif "PLASMA" in type_upper:
		filename = "plasma.mp3"

	var full_path: String = base_audio_dir.path_join("Attacks").path_join(filename)
	_play_stream_from_path(full_path)


## Plays miss.mp3 for regular physical misses or big_miss.mp3 for missed skills/special attacks.
func play_miss_sound(is_special: bool = false) -> void:
	var filename: String = "big_miss.mp3" if is_special else "miss.mp3"
	var full_path: String = base_audio_dir.path_join("Attacks").path_join(filename)
	_play_stream_from_path(full_path)


func play_player_damage() -> void:
	_play_from_folder("Player/", "damage")


func play_victory_sound() -> void:
	_play_from_folder("Environment/", "win-battle")


func play_turn_around_sound() -> void:
	_play_from_folder("Player/", "whoosh")


# ==============================================================================
# 2. ENEMY & DEATH SFX
# ==============================================================================
## Plays enemy death SFX matching "<enemy_type>_death.mp3" (e.g., "zombie_death.mp3"), falling back to "death.mp3"
func play_enemy_death_sound(enemy_type: String = "") -> void:
	var key: String = enemy_type.to_lower().strip_edges()
	var file_name: String = "death"

	if not key.is_empty() and _has_file("Enemies/", key + "_death"):
		file_name = key + "_death"

	_play_from_folder("Enemies/", file_name)


## Plays "Audio/Enemies/<enemy_type>_<action>.mp3" if it exists (e.g. beast_attack, minotaur_attack).
## Returns false when that enemy type has no sound for the action.
func play_enemy_action_sound(enemy_type: String, action: String) -> bool:
	var key: String = enemy_type.to_lower().strip_edges()
	if key.is_empty():
		return false
	var file_path: String = base_audio_dir.path_join("Enemies").path_join("%s_%s.mp3" % [key, action])
	if not ResourceLoader.exists(file_path):
		return false
	_play_stream_from_path(file_path)
	return true


func play_3d_enemy_sound(sound_name: String, world_pos: Vector3) -> void:
	var file_path: String = base_audio_dir.path_join("Enemies").path_join(sound_name.to_lower() + ".mp3")
	if ResourceLoader.exists(file_path):
		var stream: AudioStream = load(file_path) as AudioStream
		if is_instance_valid(stream):
			var player3d := _get_next_3d_player()
			player3d.global_position = world_pos
			player3d.stream = stream
			player3d.play()


func play_enemy_sound(enemy_sound_file_name: String) -> void:
	var clean_name: String = enemy_sound_file_name.get_basename()
	if clean_name.is_empty():
		clean_name = "skeleton_footstep"

	var full_path: String = base_audio_dir.path_join("Enemies").path_join(clean_name + ".mp3")
	if not ResourceLoader.exists(full_path):
		full_path = base_audio_dir.path_join("Enemies").path_join("skeleton_footstep.mp3")

	_play_stream_from_path(full_path)


# ==============================================================================
# BATTLE MUSIC OVERRIDES
# ==============================================================================
const BATTLE_MUSIC_PATH: String = "Environment/dungeon-battle"
const BOSS_MUSIC_PATH: String = "Enemies_Boss/boss_music"


func play_battle_music(is_boss_fight: bool = false) -> void:
	# Pass false so _current_bgm_request is not overwritten
	play_bgm(BOSS_MUSIC_PATH if is_boss_fight else BATTLE_MUSIC_PATH, false)


func stop_battle_music() -> void:
	stop_bgm()


# ==============================================================================
# COMBAT SIGNAL CALLBACKS
# ==============================================================================
func _on_combat_started(_enemy_data_or_group: Variant, _player_party: Array, _enemy_facing: String) -> void:
	_is_in_combat = true
	stop_all_enemy_loops()
	play_battle_music(_is_boss_combat(_enemy_data_or_group))
	if _combat_has_enemy_type(_enemy_data_or_group, "zombie") and randi() % 5 == 0:
		play_enemy_sound("zombie_surprise")


func _is_boss_combat(data: Variant) -> bool:
	# BossEnemy / BlobBoss / TentacleBoss register rewards just before combat_started.
	if is_instance_valid(GameState) and not GameState.pending_boss_rewards.is_empty():
		return true
	return _combat_has_boss_mark(data)


func _combat_has_boss_mark(data: Variant) -> bool:
	if data is Array:
		for entry: Variant in data:
			if _combat_has_boss_mark(entry):
				return true
		return false
	# Matches CombatFormation.BOSS_META ("combat_is_boss") without coupling this autoload to it.
	if data is Resource and (data as Resource).has_meta(&"combat_is_boss") and bool((data as Resource).get_meta(&"combat_is_boss")):
		return true
	if data is Object and is_instance_valid(data):
		for field: String in ["enemies", "enemy_list", "members", "enemy_group"]:
			var sub: Variant = data.get(field)
			if sub is Array and _combat_has_boss_mark(sub):
				return true
	return false


func _combat_has_enemy_type(data: Variant, type_key: String) -> bool:
	if data is Array:
		for d in data:
			if _combat_has_enemy_type(d, type_key):
				return true
		return false
	if data is Object and is_instance_valid(data):
		var t: Variant = data.get("enemy_type")
		if t != null and str(t).to_lower() == type_key:
			return true
		for field in ["enemies", "enemy_list", "members"]:
			var sub: Variant = data.get(field)
			if sub is Array and _combat_has_enemy_type(sub, type_key):
				return true
	return false


func _on_combat_ended(victory: bool) -> void:
	_is_in_combat = false
	stop_battle_music()
	if victory:
		play_victory_sound()
		
	# Delay restarting standard level BGM slightly to allow victory fanfare to play out
	await get_tree().create_timer(3.0).timeout
	if _is_in_combat or hold_music:
		return # a new battle started during the fanfare / game over owns the audio

	# Resume standard level background music
	if _current_bgm_request != null:
		play_bgm(_current_bgm_request)


# ==============================================================================
# 3. MOVEMENT & PROXIMITY ALERTS
# ==============================================================================
func play_walking_sound(map_type: String = "forest", surface_type: String = "") -> void:
	# Toggle step foot for alternating audio files
	_is_left_foot = !_is_left_foot
	var step_suffix: String = "-2" if not _is_left_foot else ""
	
	map_type = map_type.to_lower()
	surface_type = surface_type.to_lower()
	
	# Build the primary key (e.g., "footsteps_forest-ground_grass")
	var base_key: String = "footsteps_" + map_type
	if surface_type != "":
		base_key += "-" + surface_type
		
	var target_key: String = base_key + step_suffix
	
	# Fallback sequence if exact file doesn't exist
	if not _has_sound("Player/", target_key):
		if _has_sound("Player/", base_key):
			target_key = base_key
		elif step_suffix != "" and _has_sound("Player/", "footsteps_" + map_type + step_suffix):
			target_key = "footsteps_" + map_type + step_suffix
		elif _has_sound("Player/", "footsteps_" + map_type):
			target_key = "footsteps_" + map_type
		else:
			target_key = "footsteps_dungeon"

	_play_from_folder("Player/", target_key)


func _has_sound(folder: String, sound_key: String) -> bool:
	var base_path: String = "res://Audio/" + folder + sound_key
	return ResourceLoader.exists(base_path + ".mp3")


func play_proximity_clicker(tier: int) -> void:
	var file_name: String = "monster_clicker" if tier == 1 else "monster_clicker-closer"
	_play_from_folder("Player/", file_name)


# ==============================================================================
# 4. ENVIRONMENT & ITEMS SFX
# ==============================================================================
## Plays Items/mask-<type>.mp3. Missing types (e.g. "good") fall back to mask-default, then mask-bad.
func play_mask_sound(mask_type: String = "default") -> void:
	var key: String = mask_type.strip_edges().to_lower()
	if key.is_empty() or key == "none":
		key = "default"
	var candidates: Array[String] = ["mask-" + key, "mask-default", "mask-bad"]
	for file_name: String in candidates:
		if _has_file("Items/", file_name):
			_play_from_folder("Items/", file_name)
			return
	push_warning("AudioManager: No mask sound found (tried %s)." % str(candidates))


func play_magic_sound(element_name: String) -> void:
	_play_from_folder("Magic/", element_name.to_lower())


func play_ui_sound(ui_sound_file_name: String) -> void:
	var clean_name: String = ui_sound_file_name.get_basename()
	if clean_name.is_empty():
		clean_name = "button-press"

	var full_path: String = base_audio_dir.path_join("UI").path_join(clean_name + ".mp3")
	if not ResourceLoader.exists(full_path):
		full_path = base_audio_dir.path_join("UI").path_join("button-press.mp3")

	if ResourceLoader.exists(full_path):
		var stream: AudioStream = load(full_path) as AudioStream
		if is_instance_valid(stream):
			_ui_player.stream = stream
			_ui_player.play()


func play_button_press() -> void:
	_play_from_folder("UI/", "button-press")


func play_search_sound() -> void:
	_play_from_folder("Player/", "search")


func play_potion_sound() -> void:
	_play_from_folder("Player/", "use-potion")


func play_environment(sound_name: String) -> void:
	var clean_name: String = sound_name.get_basename()
	if clean_name.is_empty():
		return

	var full_path: String = base_audio_dir.path_join("Environment").path_join(clean_name + ".mp3")
	if not ResourceLoader.exists(full_path):
		push_warning("AudioManager: Environmental sound not found at path: " + full_path)
		return

	_play_stream_from_path(full_path)


## Plays any AudioStream from an absolute res:// path (oneshot SFX, no BGM loop).
func play_audio_path(full_path: String) -> void:
	var clean_path: String = full_path.strip_edges()
	if clean_path.is_empty():
		return
	if not clean_path.begins_with("res://"):
		clean_path = base_audio_dir.path_join(clean_path)
	if not clean_path.ends_with(".mp3") and not clean_path.ends_with(".ogg") and not clean_path.ends_with(".wav"):
		clean_path = clean_path.get_basename() + ".mp3"
	if not ResourceLoader.exists(clean_path):
		push_warning("AudioManager: Audio path not found: " + clean_path)
		return
	_play_stream_from_path(clean_path)


# ==============================================================================
# INTERNAL ROUTING HELPERS
# ==============================================================================
func _has_file(subfolder: String, base_name: String) -> bool:
	return ResourceLoader.exists(base_audio_dir + subfolder + base_name + ".mp3")


func _play_stream_from_path(full_path: String) -> void:
	if not ResourceLoader.exists(full_path):
		return
	var stream: AudioStream = load(full_path) as AudioStream
	if is_instance_valid(stream):
		var player := _get_next_sfx_player()
		player.stream = stream
		player.play()


func _play_from_folder(subfolder: String, base_name: String) -> void:
	var matching_streams: Array[AudioStream] = []
	var folder_path: String = base_audio_dir + subfolder + base_name

	if ResourceLoader.exists(folder_path + ".mp3"):
		var single_stream: AudioStream = load(folder_path + ".mp3") as AudioStream
		matching_streams.append(single_stream)

	var idx: int = 2
	while ResourceLoader.exists("%s-%d.mp3" % [folder_path, idx]):
		var var_stream: AudioStream = load("%s-%d.mp3" % [folder_path, idx]) as AudioStream
		matching_streams.append(var_stream)
		idx += 1

	if not matching_streams.is_empty():
		var chosen: AudioStream = matching_streams[randi() % matching_streams.size()]
		var player := _get_next_sfx_player()
		player.stream = chosen
		player.play()


func _get_next_sfx_player() -> AudioStreamPlayer:
	var player: AudioStreamPlayer = _sfx_pool[_sfx_index]
	_sfx_index = (_sfx_index + 1) % _sfx_pool.size()
	return player


func _get_next_3d_player() -> AudioStreamPlayer3D:
	var player: AudioStreamPlayer3D = _sfx_3d_pool[_sfx_3d_index]
	_sfx_3d_index = (_sfx_3d_index + 1) % _sfx_3d_pool.size()
	return player


# ==============================================================================
# ENEMY AMBIENT LOOP MANAGEMENT
# ==============================================================================
func sync_nearby_enemy_loops(nearby_types: Array[String]) -> void:
	if _is_in_combat:
		stop_all_enemy_loops()
		return

	var active_keys: Array = _active_enemy_loops.keys()
	for enemy_type in active_keys:
		if not nearby_types.has(enemy_type):
			_stop_enemy_loop(enemy_type)

	for enemy_type in nearby_types:
		if not _active_enemy_loops.has(enemy_type):
			_start_enemy_loop(enemy_type)


func _start_enemy_loop(enemy_type: String) -> void:
	var key: String = enemy_type.to_lower()
	var candidates: Array[AudioStream] = _get_enemy_walk_streams(key)
	if candidates.is_empty():
		return

	var asp := AudioStreamPlayer.new()
	asp.name = "EnemyLoop_" + key
	asp.bus = &"SFX" if AudioServer.get_bus_index("SFX") != -1 else &"Master"
	add_child(asp)
	if candidates.size() == 1:
		asp.stream = candidates[0]
	else:
		# Rotate through variants: play one clip, then pick another when it ends.
		asp.stream = candidates.pick_random()
		asp.finished.connect(func() -> void:
			if is_instance_valid(asp) and asp.is_inside_tree():
				asp.stream = candidates.pick_random()
				asp.play())
	asp.play()

	_active_enemy_loops[key] = asp


## Collects <type>_walking.mp3, <type>_walking_2.mp3, ... (falls back to <type>_shuffle.mp3).
## When several variants exist they are made non-looping so the rotation can advance.
func _get_enemy_walk_streams(key: String) -> Array[AudioStream]:
	var out: Array[AudioStream] = []
	var paths: Array[String] = [base_audio_dir + "Enemies/" + key + "_walking.mp3"]
	for i in range(2, 10):
		paths.append(base_audio_dir + "Enemies/%s_walking_%d.mp3" % [key, i])
	for p in paths:
		if ResourceLoader.exists(p):
			var s: AudioStream = load(p) as AudioStream
			if is_instance_valid(s):
				out.append(s)
	if out.is_empty():
		var shuffle: String = base_audio_dir + "Enemies/" + key + "_shuffle.mp3"
		if ResourceLoader.exists(shuffle):
			out.append(load(shuffle) as AudioStream)
	if out.size() > 1:
		for i in out.size():
			if "loop" in out[i]:
				out[i] = out[i].duplicate()
				out[i].set("loop", false)
	return out


func _stop_enemy_loop(enemy_type: String) -> void:
	var key: String = enemy_type.to_lower()
	if _active_enemy_loops.has(key):
		var asp: AudioStreamPlayer = _active_enemy_loops[key] as AudioStreamPlayer
		if is_instance_valid(asp):
			asp.stop()
			asp.queue_free()
		_active_enemy_loops.erase(key)


func stop_all_enemy_loops() -> void:
	var active_keys: Array = _active_enemy_loops.keys()
	for key in active_keys:
		_stop_enemy_loop(str(key))


# ==============================================================================
# MAGIC SPELL & SKILL AUDIO ROUTING
# ==============================================================================
func _on_spell_vfx_requested(anim_name: String, _element: Variant = null, _enemy_caster: String = "", _enemy_target: String = "", _windup: float = 0.0) -> void:
	play_spell_sound(anim_name)


func play_spell_sound(anim_name: String) -> void:
	var key: String = anim_name.to_lower().strip_edges()
	if key.is_empty() or key == "none":
		return

	var candidate_files: Array[String] = _find_magic_audio_candidates(key)

	if candidate_files.is_empty():
		var magic_keywords: Array[String] = ["air", "bolt", "dark", "earth", "fire", "life", "light", "smoke", "water"]
		for kw in magic_keywords:
			if kw in key:
				candidate_files = _find_magic_audio_candidates(kw)
				if not candidate_files.is_empty():
					break

	if candidate_files.is_empty():
		return

	var chosen_path: String = candidate_files.pick_random()
	_play_stream_from_path(chosen_path)


func _find_magic_audio_candidates(base_key: String) -> Array[String]:
	var candidates: Array[String] = []
	var path_stem: String = base_audio_dir + "Magic/" + base_key

	if ResourceLoader.exists(path_stem + ".mp3"):
		candidates.append(path_stem + ".mp3")

	var i: int = 2
	while ResourceLoader.exists("%s-%d.mp3" % [path_stem, i]):
		candidates.append("%s-%d.mp3" % [path_stem, i])
		i += 1

	return candidates


func play_skill_sound(skill_name: String) -> void:
	var key: String = skill_name.to_lower().strip_edges().replace(" ", "-").replace("_", "-")
	if key.is_empty():
		return

	var file_path: String = base_audio_dir + "Skills/" + key + ".mp3"
	if not ResourceLoader.exists(file_path):
		file_path = base_audio_dir + "Skills/default.mp3"

	_play_stream_from_path(file_path)


# ==============================================================================
# 5. VOICE & ASSISTANT DIALOGUE
# ==============================================================================
## Plays dialogue audio files on the dedicated Voice bus (e.g. "nine_intro" -> res://Audio/Voice/nine_intro.mp3)
func play_voice(sound_name: String) -> void:
	var clean_name: String = sound_name.get_basename()
	var full_path: String = base_audio_dir.path_join("Voice").path_join(clean_name + ".mp3")
	
	if not ResourceLoader.exists(full_path):
		full_path = base_audio_dir.path_join(clean_name + ".mp3")

	if ResourceLoader.exists(full_path):
		var stream: AudioStream = load(full_path) as AudioStream
		if is_instance_valid(stream):
			_voice_player.stream = stream
			_voice_player.play()
	else:
		push_warning("AudioManager: Voice sound file not found at path: " + full_path)


func is_voice_playing() -> bool:
	return is_instance_valid(_voice_player) and _voice_player.is_playing()


func get_voice_player() -> AudioStreamPlayer:
	return _voice_player
