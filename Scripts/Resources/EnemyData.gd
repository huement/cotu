class_name EnemyData
extends Resource

@export_group("Identity & Visuals")
@export var enemy_id: String = ""
## Base taxonomy key used for SFX matching (e.g. "zombie", "skeleton", "cat")
@export var enemy_type: String = "zombie"
@export var enemy_name: String = "Corrupted Bio-Unit"
@export var model_path: String = ""
@export var texture_path: String = ""
## Optional folder containing Mixamo battle GLB clips (Fight_Idle, Attack, Special_Attack, Damage, Death, Battlecry).
@export var battle_anim_dir: String = ""
@export var model_scene: PackedScene
@export var custom_material: StandardMaterial3D
@export var model_scale: Vector3 = Vector3(0.5, 0.5, 0.5)
## If greater than 0, overrides EnemyVisualManager camera distance for this enemy.
@export var combat_forward_distance: float = 0.0
## Camera-relative Y offset for combat placement (EnemyVisualManager default is -0.85).
@export var vertical_offset: float = -0.85
## The overworld node is the combat mesh. Do not spawn or reorient a second copy.
@export var combat_uses_world_node: bool = false
## Yaw applied after look_at. 180 faces most GLBs at the camera; 0 if the mesh already faces +Z.
@export var combat_yaw_offset_degrees: float = 180.0
## Push the battle model back when its bounds come closer than the camera clearance. Turn OFF for
## huge skinned models (Sea Monster) whose import bounds are far bigger than the visible body -
## otherwise they get shoved way back and look tiny. Then place it with combat_forward_distance.
@export var combat_camera_pushback: bool = true
## How the battle model shows it got hit (it always flashes white once):
## AUTO = play its hurt/hit clip if the model has one, else shake it in code.
## SHAKE = always shake. Any other value is an animation name to play (e.g. holding-both-shoot).
@export var hit_reaction: String = "AUTO"
## Battle-opening jump scare (EnemyJumpScare: night, caves, dungeons). 0 = never. 1 = leaps right up
## to the camera. Higher keeps the face further back, for heads much bigger than their bones.
@export var jump_scare_distance: float = 0.0
## Aims the jump scare lower on the head, in head heights. For rigs whose jaw hangs far below the head bone.
@export var jump_scare_face_drop: float = 0.0

@export_group("Base Stats & Scaling")
@export var base_level: int = 1
@export var scale_with_player: bool = true
## Set on runtime copies once base_level has been applied (CombatMath.apply_enemy_level), so the
## level growth is never applied twice. Never set it on the sheet .tres files.
@export_storage var level_scaling_applied: bool = false
@export var max_health: int = 30
@export var current_health: int = 30
@export var attack_damage: int = 8
@export var defense: int = 2
@export var speed: float = 10.0
@export var initiative_speed: int = 12
## Most one hit can take from a party member, as a fraction of their max HP (0 = no cap). Set by BossEnemy.
@export_storage var hit_cap: float = 0.0
## The same for attacks that strike the whole party at once.
@export_storage var party_hit_cap: float = 0.0

@export_group("Combat Elements & Equipment")
## Takes weakness_multiplier (x1.5) damage from attacks of this type. MAGIC = all spells.
@export var weakness_element: ItemData.EffectElement = ItemData.EffectElement.NONE
## Magic defense: fraction of spell damage ignored (0.25 = takes 75% from spells). Max 0.9.
@export_range(0.0, 0.9, 0.05) var magic_resist: float = 0.0
## Multi-element resistances: ItemData.EffectElement -> fraction ignored (0.0..0.9).
@export var resist_elements: Dictionary = {}
## Status immunity tags (e.g. ["STUN", "FREEZE", "POISON"]). Compiled from Enemies.csv `immune_statuses`.
@export var immune_statuses: Array[String] = []
## Physical attack type used for the target's weakness/resist checks.
@export var attack_element: ItemData.EffectElement = ItemData.EffectElement.BASH
@export var equipped_weapon_id: String = "NONE"
@export var equipped_item_id: String = "NONE"
## Optional status effect applied on physical hit (e.g. "eff_poison_1" for Slimes and Marsh Crabs).
@export var on_hit_status_id: String = ""
@export_range(0.0, 1.0, 0.05) var on_hit_status_chance: float = 0.0

@export_group("Magic Capabilities")
@export var can_cast_spells: bool = false
@export var spell_ids: Array[String] = []
## Encounter-specific spell copies. CombatManager resolves these alongside the sheet IDs.
@export_storage var spells: Array[SpellData] = []
@export var max_mana: int = 0
## Caster stat fed into SpellData.calculate_potency (like a player's INT). 0 = spell base damage only.
@export var magic_power: int = 0

@export_group("Grouping & World AI")
@export var occurs_in_groups: bool = true
@export var min_group_size: int = 1
@export var max_group_size: int = 3
@export var movement_speed: float = 1.0
@export var aggro_range_tiles: int = 3
@export var can_surprise_player: bool = false
@export var can_be_surprised: bool = true

@export_group("Rewards & Economy")
@export var xp_value: int = 50
@export var gold_value: int = 25
@export var drops_loot: bool = true
@export var loot_table: LootTable
