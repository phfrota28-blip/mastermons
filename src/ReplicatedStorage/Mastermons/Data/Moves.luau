-- Every attack and special ability.
-- power: 0 for status moves. energy: cost from the 0-100 energy bar (specials cost more).
-- vfx: strike | slash | projectile | beam | burst | barrage | buff | heal, or a signature style:
--      orb_strike | stretch_punch | blade_wave | disc_throw | titan_charge  (see Shared.VFX)
-- anim: optional Roblox Animation asset id (rbxassetid) to play on the attacker, e.g. "rbxassetid://123".
-- effect: { self = {atk=1}, target = {def=-1}, heal = 0.4, crit = 0.25, drain = 0.3, priority = 1 }
-- form:   a temporary mode learned as an ability (once per battle): { name, turns, hpCost (fraction of CURRENT hp lost), alwaysFirst, mult = {atk=,def=,spd=}, color, look = { hair=, acc={...} } }
local Moves = {
	tackle = { name = "Tackle", type = "Normal", power = 35, accuracy = 100, energy = 0, vfx = "strike" },
	focus = { name = "Focus", type = "Normal", power = 0, accuracy = 100, energy = 10, vfx = "buff", effect = { self = { atk = 1 } } },
	guard = { name = "Guard Stance", type = "Normal", power = 0, accuracy = 100, energy = 10, vfx = "buff", effect = { self = { def = 1 } } },

	-- Martial
	rapid_strikes = { name = "Rapid Strikes", type = "Martial", power = 45, accuracy = 100, energy = 0, vfx = "barrage" },
	ki_blast = { name = "Ki Blast", type = "Martial", power = 55, accuracy = 95, energy = 10, vfx = "projectile" },
	iron_fist = { name = "Iron Fist Rush", type = "Martial", power = 80, accuracy = 90, energy = 25, vfx = "strike" },
	radiant_wave = { name = "Radiant Wave Cannon", type = "Martial", power = 115, accuracy = 90, energy = 55, vfx = "beam" },
	tidal_surge_cannon = { name = "Tidal Surge Cannon", type = "Water", power = 115, accuracy = 90, energy = 55, vfx = "beam" },

	stretch_pistol = { name = "Stretch Pistol", type = "Martial", power = 45, accuracy = 100, energy = 0, vfx = "stretch_punch" },
	stretch_gatling = { name = "Stretch Gatling", type = "Martial", power = 72, accuracy = 95, energy = 20, vfx = "barrage" },
	razor_disc = { name = "Razor Disc", type = "Martial", power = 80, accuracy = 90, energy = 25, vfx = "disc_throw", effect = { crit = 0.25 } },
	-- Jin (three-blade style)
	triple_blade = { name = "Triple Blade Slash", type = "Martial", power = 75, accuracy = 95, energy = 20, vfx = "slash", effect = { crit = 0.2 } },
	blade_tornado = { name = "Blade Tornado", type = "Spirit", power = 100, accuracy = 90, energy = 45, vfx = "blade_wave" },
	-- Tobi (slingshot shots)
	seed_shot = { name = "Seed Shot", type = "Nature", power = 55, accuracy = 100, energy = 10, vfx = "projectile", effect = { priority = 1 } },
	blazing_star = { name = "Blazing Star", type = "Fire", power = 80, accuracy = 90, energy = 30, vfx = "projectile" },
	-- Ren (taijutsu)
	whirlwind_kick = { name = "Whirlwind Kick", type = "Martial", power = 65, accuracy = 100, energy = 15, vfx = "strike" },
	lotus_drop = { name = "Lotus Drop", type = "Martial", power = 120, accuracy = 85, energy = 50, vfx = "titan_charge" },
	-- Roka (wolf style)
	wolf_fang = { name = "Wolf Fang Flurry", type = "Martial", power = 75, accuracy = 95, energy = 20, vfx = "barrage", effect = { crit = 0.15 } },
	spirit_orb = { name = "Guided Spirit Orb", type = "Martial", power = 90, accuracy = 100, energy = 35, vfx = "projectile" },
	titan_fist = { name = "Titan Fist", type = "Martial", power = 115, accuracy = 90, energy = 50, vfx = "titan_charge", effect = { crit = 0.1 } },

	-- Wind
	clone_rush = { name = "Clone Rush", type = "Wind", power = 70, accuracy = 100, energy = 20, vfx = "barrage" },
	spiral_storm = { name = "Spiral Storm Sphere", type = "Wind", power = 115, accuracy = 90, energy = 50, vfx = "orb_strike" },
	gale_shuriken = { name = "Gale Shuriken", type = "Wind", power = 45, accuracy = 100, energy = 0, vfx = "projectile", effect = { priority = 1 } },
	cyclone_sphere = { name = "Cyclone Sphere", type = "Wind", power = 90, accuracy = 95, energy = 35, vfx = "orb_strike" },
	wind_step = { name = "Wind Step", type = "Wind", power = 0, accuracy = 100, energy = 10, vfx = "buff", effect = { self = { spd = 2 } } },

	-- Spirit (starter set)
	spirit_cut = { name = "Spirit Cut", type = "Spirit", power = 45, accuracy = 100, energy = 0, vfx = "slash" },
	crescent_fang = { name = "Crescent Fang Wave", type = "Spirit", power = 85, accuracy = 95, energy = 30, vfx = "blade_wave" },

	-- Nature
	vine_lash = { name = "Vine Lash", type = "Nature", power = 45, accuracy = 100, energy = 0, vfx = "slash" },
	leaf_storm = { name = "Leaf Storm", type = "Nature", power = 90, accuracy = 90, energy = 35, vfx = "burst" },
	forest_clone = { name = "Forest Clone Strike", type = "Nature", power = 70, accuracy = 100, energy = 20, vfx = "barrage" },
	rejuvenate = { name = "Rejuvenate", type = "Nature", power = 0, accuracy = 100, energy = 25, vfx = "heal", effect = { heal = 0.4 } },

	-- Water
	tide_slash = { name = "Tide Slash", type = "Water", power = 50, accuracy = 100, energy = 0, vfx = "slash" },
	whirlpool_cannon = { name = "Whirlpool Cannon", type = "Water", power = 85, accuracy = 95, energy = 30, vfx = "beam" },
	-- Time Stop (Hoshiro, The World, Lv 42): once per battle, always first. Everyone on the other side is frozen
	-- for 2 turns while the user keeps acting. When time moves again the user is left with -50% Speed and -25% Defense.
	time_stop = { name = "Time Stop", type = "Spirit", power = 0, accuracy = 100, energy = 0, vfx = "buff", effect = { priority = 5 },
		timeStop = { turns = 2, after = { spd = 0.5, def = 0.75 }, color = Color3.fromRGB(255, 220, 90) } },
	ora_rush = { name = "Ora Rush", type = "Martial", power = 110, accuracy = 90, energy = 45, vfx = "barrage" },
	star_barrage = { name = "Star Barrage", type = "Martial", power = 85, accuracy = 95, energy = 30, vfx = "barrage" },
	star_finger = { name = "Star Finger", type = "Spirit", power = 60, accuracy = 100, energy = 10, vfx = "strike", effect = { priority = 1 } },
	shark_bite = { name = "Shark Bite", type = "Water", power = 70, accuracy = 100, energy = 15, vfx = "strike" },
	saw_slash = { name = "Saw Blade Slash", type = "Water", power = 90, accuracy = 95, energy = 30, vfx = "slash", effect = { crit = 0.2 } },
	shark_dart = { name = "Shark Dart", type = "Water", power = 110, accuracy = 85, energy = 45, vfx = "beam" },
	water_fang = { name = "Water Fang", type = "Water", power = 0, accuracy = 100, energy = 20, vfx = "buff", effect = { self = { atk = 2 } } },
	water_whip = { name = "Water Whip", type = "Water", power = 55, accuracy = 100, energy = 10, vfx = "projectile" },
	healing_water = { name = "Healing Water", type = "Water", power = 0, accuracy = 100, energy = 25, vfx = "heal", effect = { heal = 0.35 } },
	ice_spikes = { name = "Ice Spikes", type = "Water", power = 80, accuracy = 95, energy = 30, vfx = "barrage" },
	still_water_cut = { name = "Still Water Cut", type = "Water", power = 65, accuracy = 100, energy = 15, vfx = "slash" },
	water_wheel = { name = "Water Wheel", type = "Water", power = 90, accuracy = 95, energy = 35, vfx = "slash", effect = { crit = 0.15 } },
	-- Calm Water (Shizuma's ability, Lv 25): once per battle, turns the arena into calm water for the rest of the battle.
	-- While it lasts, every Water move (from either side) deals double damage.
	calm_water = { name = "Calm Water", type = "Water", power = 0, accuracy = 100, energy = 0, vfx = "buff",
		field = { name = "Calm Water", type = "Water", mult = 2, color = Color3.fromRGB(90, 185, 255) } },
	anchor_smash = { name = "Anchor Smash", type = "Water", power = 70, accuracy = 95, energy = 20, vfx = "strike" },

	-- Fire
	ember_slash = { name = "Ember Slash", type = "Fire", power = 50, accuracy = 100, energy = 0, vfx = "slash" },
	flame_wheel = { name = "Flame Wheel", type = "Fire", power = 70, accuracy = 95, energy = 20, vfx = "burst" },
	sunflare_dance = { name = "Sunflare Dance", type = "Fire", power = 100, accuracy = 90, energy = 40, vfx = "slash", effect = { crit = 0.2 } },
	fireball = { name = "Fireball", type = "Fire", power = 55, accuracy = 95, energy = 10, vfx = "projectile" },

	-- Lightning
	godspeed_mode = { name = "Godspeed", type = "Lightning", power = 0, accuracy = 100, energy = 0, vfx = "buff",
		form = { name = "Godspeed", turns = 3, hpCost = 0.5, alwaysFirst = true, color = Color3.fromRGB(140, 210, 255), anim = "lightning_mode",
			look = { hair = 78942445069284, acc = { { id = 74903763899265, type = "Back" } } } } },
	spark_jab = { name = "Spark Jab", type = "Lightning", power = 40, accuracy = 100, energy = 0, vfx = "strike", effect = { priority = 1 } },
	thunder_lance = { name = "Thunder Lance", type = "Lightning", power = 90, accuracy = 90, energy = 35, vfx = "beam" },
	godspeed = { name = "Flash Step", type = "Lightning", power = 0, accuracy = 100, energy = 15, vfx = "buff", effect = { self = { spd = 2, atk = 1 } } },

	-- Earth
	rock_smash = { name = "Rock Smash", type = "Earth", power = 55, accuracy = 95, energy = 0, vfx = "strike", effect = { target = { def = -1 } } },
	quake = { name = "Quake", type = "Earth", power = 85, accuracy = 100, energy = 30, vfx = "burst" },
	stone_skin = { name = "Stone Skin", type = "Earth", power = 0, accuracy = 100, energy = 15, vfx = "buff", effect = { self = { def = 2 } } },

	-- Route 4 / Echo Cave
	boulder_toss = { name = "Boulder Toss", type = "Earth", power = 75, accuracy = 95, energy = 20, vfx = "projectile" },
	crystal_shard = { name = "Crystal Shard", type = "Earth", power = 50, accuracy = 100, energy = 0, vfx = "projectile", effect = { crit = 0.25 } },
	prism_beam = { name = "Prism Beam", type = "Spirit", power = 100, accuracy = 90, energy = 40, vfx = "beam" },
	shadow_fang = { name = "Shadow Fang", type = "Curse", power = 80, accuracy = 95, energy = 25, vfx = "slash" },
	storm_dive = { name = "Storm Dive", type = "Lightning", power = 95, accuracy = 90, energy = 35, vfx = "strike" },
	hundred_bloom = { name = "Cherry Blossom Impact", type = "Martial", power = 100, accuracy = 90, energy = 40, vfx = "barrage" },
	-- Secret: Tetsujin (Redbrook City)
	repulsor_blast = { name = "Repulsor Blast", type = "Lightning", power = 70, accuracy = 100, energy = 15, vfx = "beam" },
	unibeam = { name = "Unibeam", type = "Fire", power = 120, accuracy = 90, energy = 55, vfx = "beam" },
	-- Volt Gym (Redbrook City)
	lightning_blade = { name = "Lightning Blade", type = "Lightning", power = 100, accuracy = 95, energy = 40, vfx = "strike", effect = { crit = 0.2 } },
	heavenly_judgment = { name = "Heavenly Judgment", type = "Lightning", power = 120, accuracy = 85, energy = 55, vfx = "beam" },

	-- Amazon Trail: Kyoryu and his raptors
	raptor_pounce = { name = "Raptor Pounce", type = "Martial", power = 50, accuracy = 100, energy = 0, vfx = "strike", effect = { priority = 1 } },
	raptor_bite = { name = "Raptor Bite", type = "Curse", power = 70, accuracy = 95, energy = 20, vfx = "strike", effect = { drain = 0.3 } },
	dino_claw = { name = "Dino Claw", type = "Martial", power = 85, accuracy = 95, energy = 25, vfx = "slash", effect = { crit = 0.25 } },
	jurassic_stampede = { name = "Jurassic Stampede", type = "Curse", power = 115, accuracy = 90, energy = 50, vfx = "titan_charge" },

	-- Spirit
	soul_edge = { name = "Soul Edge", type = "Spirit", power = 60, accuracy = 100, energy = 0, vfx = "slash" },
	phantom_barrage = { name = "Phantom Barrage", type = "Spirit", power = 85, accuracy = 95, energy = 30, vfx = "barrage" },
	moon_fang = { name = "Moon Fang Release", type = "Spirit", power = 105, accuracy = 90, energy = 45, vfx = "blade_wave" },
	spirit_shield = { name = "Spirit Shield", type = "Spirit", power = 0, accuracy = 100, energy = 15, vfx = "buff", effect = { self = { def = 1 }, heal = 0.15 } },

	-- Curse
	cursed_pulse = { name = "Cursed Pulse", type = "Curse", power = 55, accuracy = 100, energy = 0, vfx = "projectile" },
	black_spark = { name = "Black Spark Strike", type = "Curse", power = 95, accuracy = 90, energy = 40, vfx = "strike", effect = { crit = 0.35 } },
	soul_drain = { name = "Soul Drain", type = "Curse", power = 60, accuracy = 100, energy = 15, vfx = "projectile", effect = { drain = 0.5 } },
	domain_collapse = { name = "Domain Collapse", type = "Curse", power = 125, accuracy = 90, energy = 60, vfx = "burst" },
	dread_gaze = { name = "Dread Gaze", type = "Curse", power = 0, accuracy = 100, energy = 10, vfx = "buff", effect = { target = { atk = -1, def = -1 } } },
}

for id, m in Moves do
	m.id = id
end

return Moves
