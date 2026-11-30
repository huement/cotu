# res://puzzles/LockPenaltyMath.gd
class_name LockPenaltyMath
extends RefCounted
## Pure maths for the wrong-answer penalty of DoorLockPuzzle (tested in tests/puzzles/).
## Target picking + damage only; DoorLockPuzzle applies it to GameState.current_party.

enum TargetMode { RANDOM_MEMBERS, ALL_MEMBERS }


## Damage for one target: [param percent]% of CURRENT hp, rounded, at least 1.
## Without [param can_knock_out] it is clamped to leave 1 HP (so a 1 HP cat takes 0).
## percent <= 0 or hp <= 0 -> 0.
static func damage_for(current_hp: int, percent: int, can_knock_out: bool = false) -> int:
	if percent <= 0 or current_hp <= 0:
		return 0
	var damage: int = maxi(1, roundi(current_hp * clampi(percent, 0, 100) / 100.0))
	if not can_knock_out:
		damage = mini(damage, current_hp - 1)
	return maxi(damage, 0)


## Slot indices whose hp (from [param hps], one entry per slot, <= 0 = down/empty) is alive.
static func living_slots(hps: Array[int]) -> Array[int]:
	var alive: Array[int] = []
	for i: int in hps.size():
		if hps[i] > 0:
			alive.append(i)
	return alive


## Picks the slots to hurt. ALL_MEMBERS -> every living slot; RANDOM_MEMBERS -> [param count]
## distinct random living slots (all of them when fewer are alive). Deterministic for a seeded rng.
static func pick_targets(alive: Array[int], mode: TargetMode, count: int, rng: RandomNumberGenerator) -> Array[int]:
	var pool: Array[int] = alive.duplicate()
	if mode == TargetMode.ALL_MEMBERS:
		return pool
	# Fisher-Yates with the given rng (Array.shuffle() would use the global RNG).
	for i: int in range(pool.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	return pool.slice(0, clampi(count, 0, pool.size()))


## Full plan: {slot_index: damage} for the given party hps. Slots that would take 0 are left out.
static func plan(hps: Array[int], mode: TargetMode, count: int, percent: int, can_knock_out: bool, rng: RandomNumberGenerator) -> Dictionary:
	var result: Dictionary = {}
	if percent <= 0:
		return result
	for slot: int in pick_targets(living_slots(hps), mode, count, rng):
		var damage: int = damage_for(hps[slot], percent, can_knock_out)
		if damage > 0:
			result[slot] = damage
	return result
