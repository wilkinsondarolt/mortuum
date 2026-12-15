# What changes from tomb to tomb, from the original's event lists, where each level has its own copy
# of the rules. A level only lists what differs from the one before; rules_for() adds it all up.
# Times are in ms, speeds and distances in the original's units. Foes: a blow must beat `tough`, what it does beyond `soak` adds to the wounds,
# and past `lethal` the foe dies once it stops sliding; the rest turns a wound into a knock-back.
#
# The 2D and the 3D game each have a copy of this file; keep them the same.
class_name Levels
extends RefCounted

const LEVELS := [
	{},
	{   # 1
		weapons = 1,                                         # the sword; the mace and axe come later
		troops_every = 5000, troops_div = 35000, troops_range = 21,
		wizards_every = 16660, wizards_from = 61000, wizards_rand = 12, wizards_div = 20000,
		angels_from = 301000, angels_over = 120,             # angels come for those who linger
		glass_step = 30000, glass_until = 301000,
		muscle_max = 5, muscle_start = 99, might_ms = 20000, shield_ms = 25000, hammer_ms = 30000,
		spearman = { tough = 60, soak = 60, lethal = 150, stun_per = 10, stun_tick = 80, push = 5, score = 100, carnage = 50 },
		crossbowman = { tough = 49, soak = 50, lethal = 120, stun_per = 9, stun_tick = 100, push = 5, score = 150, carnage = 75 },
		magician = { tough = 90, soak = 90, lethal = 120, stun_per = 30, stun_tick = 250, push = 6, score = 500, carnage = 200 },
		bow_every = 800, bow_rest = 3, bow_sight = 20, bolt_speed = 60, bow_cry = true,
		wizard_charge = 10, wizard_spells = 2,               # 2 bolts; on level 10 he also summons
		spell_speed = 40, spell_aimed = false, spell_hurt = 1, spell_drain = false, spell_doors = true,
		spell2_hurt = 2, spell2_weakens = false, spell2_flings = false,
		gate = true,                                         # the Gate spell works
	},
	{   # 2
		troops_every = 3000, wizards_every = 6660, angels_from = 181000, angels_over = 80,
		glass_step = 18000, glass_until = 180000, muscle_max = 6, muscle_start = 2,
	},
	{   # 3: the emerald mace
		weapons = 2, troops_every = 2750, troops_div = 30000, troops_range = 25, wizards_every = 5660,
		muscle_max = 7, muscle_start = 99, might_ms = 18000, shield_ms = 18000, hammer_ms = 25000,
		spearman = { tough = 79, soak = 79, stun_per = 9 },
		crossbowman = { tough = 79, soak = 80, lethal = 160, score = 300 },
		magician = { tough = 109, lethal = 160 },
		bow_every = 600, bow_rest = 2, bolt_speed = 70, bow_cry = false, wizard_charge = 13, spell_speed = 50,
	},
	{   # 4
		wizards_every = 5010, wizards_div = 15000, glass_step = 17000, glass_until = 170000, muscle_max = 8,
		spearman = { tough = 119, soak = 120, lethal = 200, stun_per = 7, push = 6, score = 250 }, bow_sight = 25,
	},
	{   # 5: the ruby axe
		weapons = 3, wizards_every = 12010, magician = { lethal = 350 },
		spell_speed = 60, spell_aimed = true, spell2_weakens = true,
	},
	{   # 6
		troops_every = 2500, troops_range = 20, wizards_every = 10010, wizards_from = 40000, wizards_rand = 15,
		wizards_div = 12000, muscle_max = 9, bow_sight = 28, bolt_speed = 75, spell_drain = true, spell_doors = false,
	},
	{   # 7
		troops_range = 23, wizards_every = 7010, wizards_from = 30000, wizards_div = 10000,
		muscle_max = 10, might_ms = 15000, shield_ms = 13000, hammer_ms = 18000,
		crossbowman = { tough = 119, soak = 120, lethal = 210, stun_per = 7, score = 600 },
		bow_every = 400, bow_rest = 1, bow_sight = 20, bolt_speed = 82,
	},
	{   # 8
		troops_every = 3500, wizards_every = 5010, wizards_div = 12000,
		spearman = { tough = 199, soak = 200, lethal = 240, stun_per = 15 },
	},
	{ troops_every = 3000, wizards_every = 4010, wizards_div = 10000 },   # 9
	{   # 10: no doors and no way out but through the three wizards
		magician = { tough = 299, soak = 300, lethal = 800 }, wizard_spells = 4, gate = false,
		spell_hurt = 2, spell_drain = false, spell2_hurt = 3, spell2_weakens = false, spell2_flings = true,
	},
]


static func rules_for(lvl: int) -> Dictionary:
	var r: Dictionary = LEVELS[1].duplicate(true)
	for i in range(2, clampi(lvl, 1, LEVELS.size() - 1) + 1): _change(r, LEVELS[i])
	return r


static func _change(r: Dictionary, by: Dictionary) -> void:
	for k in by:
		if by[k] is Dictionary: r[k].merge(by[k], true)
		else: r[k] = by[k]
