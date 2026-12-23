--[[
	COLLECTIBLE CHARACTER ROSTER
	============================
	Every recruitable character is one entry. Add a new one by copying an entry.

	universe  - which world/saga the character comes from (shown in the Codex)
	types     - 1 or 2 types from TypeChart
	base      - base stats (hp, atk, def, spd). ~45 = weak, ~80 = strong, ~110 = legendary
	learnset  - { level, moveId } learned at that level (a character keeps its last 4)
	ability   - passive: Guts | Regenerator | ThickSkin | Swift | Focused | Intimidate | Rage (uses `rage` below: angry mode at half HP)
	evolvesTo - { id = otherCharacterId, level = n }
	forms     - there is NO generic transform. Looks only change by evolving (evolvesTo) or through a
	           level-learned ability move with a `form` (see Data.Moves). Only Leo's Godspeed has one.
	catchRate - 0..1 base recruit chance (0 = cannot be recruited)
	model     - built from Roblox Catalog asset IDs (HumanoidDescription). Swap any ID for your own.
	           skin, hair, face, shirt, pants, acc = { {id=, type="Hat"|"Face"|"Neck"|"Back"|"Waist"|"Shoulder"|"Jacket"..., layered=bool} }
	           scale (height multiplier), bodyColor (optional override for non-human looks)
	image     - OPTIONAL portrait image ("rbxassetid://123") you uploaded yourself. Without it, the game
	           shows a live 3D portrait rendered from the character's model.

	The names below are ORIGINAL placeholder characters inspired by anime archetypes.
]]

local C = {}

C.List = {
	-- STARTERS (Big 3) -----------------------------------------------------
	-- Triangle: Wind (Rensuke) > Martial (Riku) > Spirit (Kuro) > Wind
	riku = { -- based on Luffy (One Piece)
		name = "Riku", universe = "Seven Tides Saga", types = { "Martial" }, rarity = "Starter", catchRate = 0.45,
		base = { hp = 54, atk = 58, def = 48, spd = 52 }, ability = "Guts",
		learnset = { { 1, "tackle" }, { 1, "stretch_pistol" }, { 4, "focus" }, { 8, "stretch_gatling" }, { 12, "iron_fist" }, { 17, "titan_fist" } },
		evolvesTo = { id = "riku_captain", level = 16 },
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 0, face = 7317793, shirt = 0, pants = 382537950,
			acc = { { id = 97484188696243, type = "Shirt", layered = true } }, scale = 0.95 }, -- 97484188696243 = full Luffy-style outfit (hat, hair, top)
	},
	riku_captain = {
		name = "Riku, Gear Second", universe = "Seven Tides Saga", types = { "Martial", "Water" }, rarity = "Starter", catchRate = 0.2,
		base = { hp = 84, atk = 90, def = 70, spd = 76 }, ability = "Guts",
		learnset = { { 1, "stretch_pistol" }, { 1, "stretch_gatling" }, { 14, "iron_fist" }, { 17, "titan_fist" }, { 22, "whirlpool_cannon" } },
		-- evolution (Lv 16, asked by ph): Gear Second face 124762582286848 + flushed, steaming skin
		model = { skin = Color3.fromRGB(250, 160, 160), hair = 0, face = 0, shirt = 0, pants = 382537950,
			acc = { { id = 97484188696243, type = "Shirt", layered = true }, { id = 124762582286848, type = "Face" } }, scale = 1.05, steam = true },
	},
	kuro = { -- based on Ichigo (Bleach)
		name = "Kuro", universe = "Blade of Souls", types = { "Spirit" }, rarity = "Starter", catchRate = 0.45,
		base = { hp = 48, atk = 62, def = 46, spd = 56 }, ability = "Focused",
		learnset = { { 1, "tackle" }, { 1, "spirit_cut" }, { 4, "spirit_shield" }, { 8, "soul_edge" }, { 12, "crescent_fang" }, { 17, "moon_fang" } },
		evolvesTo = { id = "kuro_released", level = 14 },
		model = { skin = Color3.fromRGB(255, 224, 196), hair = 120637444130905, face = 31117267, shirt = 0, pants = 382537569,
			acc = { { id = 117430207662906, type = "Jacket", layered = true }, { id = 130798018517095, type = "Face" } }, scale = 1.0, weapons = { "cleaver" } },
	},
	kuro_released = {
		name = "Kuro, Released Blade", universe = "Blade of Souls", types = { "Spirit", "Martial" }, rarity = "Starter", catchRate = 0.2,
		base = { hp = 70, atk = 98, def = 64, spd = 88 }, ability = "Focused",
		learnset = { { 1, "spirit_cut" }, { 1, "soul_edge" }, { 14, "crescent_fang" }, { 17, "moon_fang" }, { 22, "iron_fist" } },
		-- evolution look: Bankai-style outfit 112908885216334 (from ph) + same hair/face as Kuro
		model = { skin = Color3.fromRGB(255, 224, 196), hair = 120637444130905, face = 31117267, shirt = 0, pants = 382537569,
			acc = { { id = 112908885216334, type = "Jacket", layered = true }, { id = 130798018517095, type = "Face" } }, scale = 1.05, weapons = { "katana_black" } },
	},

	-- FORMER STARTERS (now rare finds) -------------------------------------
	rensuke = { -- based on Naruto (Naruto)  [STARTER]
		name = "Rensuke", universe = "Hidden Leaf Scrolls", types = { "Wind" }, rarity = "Starter", catchRate = 0.45,
		base = { hp = 52, atk = 56, def = 46, spd = 60 }, ability = "Swift",
		learnset = { { 1, "tackle" }, { 1, "gale_shuriken" }, { 4, "wind_step" }, { 8, "clone_rush" }, { 12, "cyclone_sphere" }, { 17, "spiral_storm" } },
		evolvesTo = { id = "rensuke_jonin", level = 16 },
		model = { skin = Color3.fromRGB(255, 224, 196), hair = 74066327035642, face = 7699174, shirt = 0, pants = 144076760,
			acc = { { id = 138722413579866, type = "Jacket", layered = true } }, scale = 0.93 },
	},
	rensuke_jonin = {
		name = "Rensuke, Wind Sage", universe = "Hidden Leaf Scrolls", types = { "Wind", "Nature" }, rarity = "Starter", catchRate = 0.2,
		base = { hp = 76, atk = 86, def = 64, spd = 94 }, ability = "Swift",
		learnset = { { 1, "gale_shuriken" }, { 1, "clone_rush" }, { 14, "cyclone_sphere" }, { 17, "spiral_storm" }, { 22, "leaf_storm" } },
		-- evolution look (Lv 16), IDs from ph: hair 75392605806281, face 133657491483814, outfit 138722413579866
		model = { skin = Color3.fromRGB(255, 224, 196), hair = 75392605806281, face = 31117267, shirt = 0, pants = 144076760,
			acc = { { id = 138722413579866, type = "Jacket", layered = true }, { id = 133657491483814, type = "Back" } }, scale = 1.03 },
	},

	-- QUEST REWARD --------------------------------------------------------

	-- VERDANT FOREST ------------------------------------------------------
	gen = { -- based on kid Gohan (Dragon Ball); first route, evolves at Lv 28
		name = "Gen, Hidden Potential", universe = "Saga of the Rising Fist", types = { "Martial" }, rarity = "Uncommon", catchRate = 0.35,
		base = { hp = 48, atk = 60, def = 44, spd = 58 }, ability = "Guts",
		learnset = { { 1, "tackle" }, { 4, "focus" }, { 7, "ki_blast" }, { 9, "rapid_strikes" }, { 14, "iron_fist" }, { 19, "radiant_wave" } },
		evolvesTo = { id = "gen_awakened", level = 28 },
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 91966465951243, face = 7317793, shirt = 0, pants = 0,
			acc = { { id = 16152234430, type = "Jacket", layered = true }, { id = 123669683718927, type = "Face" } }, scale = 0.78 },
	},
	gen_awakened = { -- evolution of gen (Lv 28): same outfit, new hair 126202177247733 from ph
		name = "Gen, Awakened Power", universe = "Saga of the Rising Fist", types = { "Martial", "Spirit" }, rarity = "Uncommon", catchRate = 0.15,
		base = { hp = 74, atk = 94, def = 66, spd = 86 }, ability = "Guts",
		learnset = { { 1, "ki_blast" }, { 1, "rapid_strikes" }, { 14, "iron_fist" }, { 19, "radiant_wave" }, { 28, "wolf_fang" }, { 32, "spirit_orb" } },
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 126202177247733, face = 0, shirt = 0, pants = 0,
			acc = { { id = 16152234430, type = "Jacket", layered = true } }, scale = 0.8, noFace = true },
	},
	kenji = { -- based on Krillin (Dragon Ball); first route, no evolution
		name = "Kenji, Temple Monk", universe = "Saga of the Rising Fist", types = { "Martial" }, rarity = "Uncommon", catchRate = 0.35,
		base = { hp = 50, atk = 58, def = 50, spd = 60 }, ability = "Focused",
		learnset = { { 1, "tackle" }, { 5, "focus" }, { 7, "rapid_strikes" }, { 10, "ki_blast" }, { 13, "razor_disc" }, { 18, "iron_fist" } }, -- Martial moves come later, so Route 1 is fair for every starter
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 0, face = 7317793, shirt = 138195972286245, pants = 15472884607,
			acc = { { id = 87974753173847, type = "Face" } }, scale = 0.82 },
	},
	leaf_genin = {
		name = "Leaf Genin", universe = "Hidden Leaf Scrolls", types = { "Nature" }, rarity = "Common", catchRate = 0.6,
		base = { hp = 42, atk = 44, def = 40, spd = 52 }, ability = "Swift",
		learnset = { { 1, "tackle" }, { 1, "vine_lash" }, { 9, "gale_shuriken" }, { 11, "forest_clone" } },
		-- based on Konohamaru (Naruto)
		model = { skin = Color3.fromRGB(255, 224, 196), hair = 109030786279885, face = 144075659, shirt = 12391608687, pants = 6468350964,
			acc = { { id = 134163494097475, type = "Face" } }, scale = 0.85 },
	},
	forest_bandit = {
		-- based on Buggy (One Piece)
		name = "Jester Pirate", universe = "Seven Tides Saga", types = { "Martial" }, rarity = "Common", catchRate = 0.6,
		base = { hp = 48, atk = 54, def = 42, spd = 40 }, ability = "Intimidate",
		learnset = { { 1, "tackle" }, { 5, "focus" }, { 7, "rapid_strikes" }, { 11, "iron_fist" } }, -- Martial moves come later, so Route 1 is fair for every starter
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 108776563779392, face = 7699193, shirt = 8064735165, pants = 12398393922,
			acc = { { id = 125358362465620, type = "Back" } }, scale = 0.95, weapons = { { kind = "knife", hand = "R" }, { kind = "knife", hand = "L" } } },
	},
	spark_rogue = { -- based on Gon (Hunter x Hunter)
		name = "Jun, Wild Hunter", universe = "Hunter's License Arc", types = { "Nature", "Martial" }, rarity = "Common", catchRate = 0.5,
		base = { hp = 46, atk = 56, def = 42, spd = 60 }, ability = "Guts",
		learnset = { { 1, "tackle" }, { 1, "vine_lash" }, { 6, "rapid_strikes" }, { 10, "focus" }, { 13, "iron_fist" }, { 18, "forest_clone" }, { 22, "leaf_storm" } },
		evolvesTo = { id = "spark_hunter", level = 26 },
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 0, face = 10907551, shirt = 0, pants = 398633812,
			acc = { { id = 115623167476736, type = "Hat" }, { id = 114288646664526, type = "Jacket", layered = true }, { id = 113611389203248, type = "Back" } }, scale = 0.85, weapons = { "rod" } },
	},
	spark_hunter = { -- evolution (Lv 26): adult / limit-release Gon
		name = "Jun, Awakened Hunter", universe = "Hunter's License Arc", types = { "Nature", "Martial" }, rarity = "Rare", catchRate = 0.15,
		base = { hp = 74, atk = 96, def = 62, spd = 78 }, ability = "Guts",
		learnset = { { 1, "vine_lash" }, { 1, "iron_fist" }, { 1, "forest_clone" }, { 1, "leaf_storm" }, { 28, "titan_fist" } },
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 89419992550785, face = 31117267, shirt = 0, pants = 398633812,
			acc = { { id = 88054952833189, type = "Shirt", layered = true }, { id = 75250727744994, type = "Face" } }, scale = 1.15, weapons = { "rod" } },
	},
	leo = { -- based on Killua (Hunter x Hunter)
		name = "Leo, Volt Hunter", universe = "Hunter's License Arc", types = { "Lightning", "Martial" }, rarity = "Rare", catchRate = 0.18,
		base = { hp = 58, atk = 72, def = 50, spd = 92 }, ability = "Swift",
		learnset = { { 1, "spark_jab" }, { 1, "rapid_strikes" }, { 6, "godspeed" }, { 10, "thunder_lance" }, { 15, "iron_fist" }, { 16, "godspeed_mode" } },
		-- his transformation is the Godspeed ability (Lv 16): 3 turns, always moves first, costs 50% of current HP, once per battle
		model = { skin = Color3.fromRGB(255, 224, 196), hair = 136721084109107, face = 7699174, shirt = 0, pants = 382537569,
			acc = { { id = 80552612315323, type = "Jacket", layered = true } }, scale = 0.9 },
	},

	-- ROUTE 2 -------------------------------------------------------------
	roka = { -- based on Yamcha (Dragon Ball); wolf-style fighter. IDs from ph: hair 125451330004976, face 101042640046434, shirt 136575359574518, pants 14858405227
		name = "Roka, Desert Wolf", universe = "Saga of the Rising Fist", types = { "Martial" }, rarity = "Uncommon", catchRate = 0.3,
		base = { hp = 56, atk = 68, def = 48, spd = 70 }, ability = "Swift",
		learnset = { { 1, "tackle" }, { 1, "rapid_strikes" }, { 8, "ki_blast" }, { 12, "wolf_fang" }, { 16, "focus" }, { 20, "spirit_orb" } },
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 125451330004976, face = 0, shirt = 136575359574518, pants = 14858405227,
			acc = { { id = 101042640046434, type = "Face" } }, scale = 1.0 },
	},

	jin = { -- based on Zoro (One Piece); rare on Route 2. IDs from ph: outfit 93867718711908, face 133136035533182, hair 17628682374 (arms are skin)
		name = "Jin, Three-Blade Swordsman", universe = "Seven Tides Saga", types = { "Martial", "Spirit" }, rarity = "Rare", catchRate = 0.15,
		base = { hp = 62, atk = 80, def = 58, spd = 60 }, ability = "Guts",
		learnset = { { 1, "tackle" }, { 1, "spirit_cut" }, { 8, "focus" }, { 12, "triple_blade" }, { 16, "soul_edge" }, { 20, "blade_tornado" } },
		model = { skin = Color3.fromRGB(214, 160, 120), hair = 17628682374, face = 0, shirt = 0, pants = 382537569,
			acc = { { id = 93867718711908, type = "Jacket", layered = true }, { id = 133136035533182, type = "Face" } }, scale = 1.05, noFace = true, swords = 3 },
	},

	tobi = { -- based on Usopp (One Piece); common on Route 2. IDs from ph: mask hat 113477501439439, face 128680486231211, shirt 16312196234, pants 13563600576
		name = "Tobi, Masked Sharpshooter", universe = "Seven Tides Saga", types = { "Nature" }, rarity = "Common", catchRate = 0.45,
		base = { hp = 50, atk = 58, def = 44, spd = 62 }, ability = "Focused",
		learnset = { { 1, "tackle" }, { 1, "vine_lash" }, { 7, "seed_shot" }, { 12, "focus" }, { 15, "blazing_star" }, { 20, "leaf_storm" } },
		model = { skin = Color3.fromRGB(176, 120, 86), hair = 0, face = 0, shirt = 16312196234, pants = 13563600576,
			acc = { { id = 113477501439439, type = "Hat" }, { id = 128680486231211, type = "Face" } }, scale = 0.95, weapons = { "slingshot" }, noFace = true },
	},

	ren = { -- based on Rock Lee (Naruto); Route 2. IDs from ph: outfit 73084812975056, head 127978986091636, angry head 17288261435
		-- ability Rage (asked by ph): at half HP he flies into his angry mode for the rest of the battle
		name = "Ren, Iron Will", universe = "Hidden Leaf Scrolls", types = { "Martial" }, rarity = "Uncommon", catchRate = 0.25,
		base = { hp = 58, atk = 74, def = 52, spd = 72 }, ability = "Rage",
		learnset = { { 1, "tackle" }, { 1, "rapid_strikes" }, { 8, "whirlwind_kick" }, { 12, "focus" }, { 16, "iron_fist" }, { 20, "lotus_drop" } },
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 0, face = 0, shirt = 0, pants = 0,
			acc = { { id = 73084812975056, type = "Shirt", layered = true }, { id = 127978986091636, type = "Hat" } }, scale = 0.95, noFace = true },
		rage = { name = "Rage Mode", mult = { atk = 1.5, spd = 1.25, def = 0.85 }, color = Color3.fromRGB(255, 60, 40),
			look = { accReplace = { [127978986091636] = 17288261435 } } },
	},

	-- CORAL ISLE ----------------------------------------------------------
	kaisa = { -- shark swordsman (based on Kisame); Aqua Gym + fishing
		name = "Kaisa, Shark Blade", universe = "Hidden Leaf Scrolls", types = { "Water", "Martial" }, rarity = "Rare", catchRate = 0.18,
		base = { hp = 64, atk = 62, def = 52, spd = 46 }, ability = "ThickSkin",
		learnset = { { 1, "tackle" }, { 1, "tide_slash" }, { 8, "anchor_smash" }, { 13, "whirlpool_cannon" } },
		-- Kisame IDs from ph: hair 119200069519825, shirt 6770114492, pants 6770128927 (blue-gray skin) + Samehada
		model = { skin = Color3.fromRGB(110, 140, 175), bodyColor = Color3.fromRGB(110, 140, 175), hair = 119200069519825, face = 7699193, shirt = 6770114492, pants = 6770128927,
			scale = 1.2, weapons = { "samehada" } },
	},
	hoshiro = { -- stoic star brawler (based on Jotaro; IDs from ph: jacket 93190241692820, hair 128712952791748, Star Platinum 116696263142167 on the back). Hands are skin
		name = "Hoshiro, Star Fist", universe = "Bizarre Star Saga", types = { "Martial", "Spirit" }, rarity = "Rare", catchRate = 0.1,
		base = { hp = 70, atk = 82, def = 66, spd = 62 }, ability = "Focused",
		learnset = { { 1, "tackle" }, { 1, "rapid_strikes" }, { 8, "star_finger" }, { 14, "iron_fist" }, { 20, "star_barrage" } },
		evolvesTo = { id = "hoshiro_world", level = 42 },
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 128712952791748, face = 31117267, shirt = 0, pants = 382537569,
			acc = { { id = 93190241692820, type = "Jacket", layered = true }, { id = 116696263142167, type = "Back" } }, scale = 1.15 },
	},
	hoshiro_world = { -- evolution of Hoshiro at Lv 42 (based on Jotaro "The World"; IDs from ph: outfit (layered shirt) 134471104182709,
		-- mini Star Platinum (layered shirt) 120790335048060, hat 99980527225258, face 106258498034282). Ability Time Stop learned at 42
		name = "Hoshiro, The World", universe = "Bizarre Star Saga", types = { "Martial", "Spirit" }, rarity = "Rare", catchRate = 0.05,
		base = { hp = 92, atk = 112, def = 84, spd = 90 }, ability = "Focused",
		learnset = { { 1, "star_finger" }, { 1, "star_barrage" }, { 36, "iron_fist" }, { 40, "ora_rush" }, { 42, "time_stop" } },
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 0, face = 31117267, shirt = 0, pants = 382537569,
			acc = { { id = 134471104182709, type = "Shirt", layered = true }, { id = 116696263142167, type = "Back" }, -- Star Platinum behind him (the Mini Me item doesn't render on rigs)
				{ id = 99980527225258, type = "Hat" }, { id = 106258498034282, type = "Face" } }, scale = 1.2 },
	},
	nokogiri = { -- saw-nosed shark fishman (based on Arlong; IDs from ph: hair 18960149540, shirt 15751148627, pants 14203677855) + Kiribachi saw sword
		name = "Nokogiri, Saw Shark", universe = "Seven Tides Saga", types = { "Water", "Martial" }, rarity = "Rare", catchRate = 0.08,
		base = { hp = 82, atk = 86, def = 66, spd = 54 }, ability = "Intimidate",
		learnset = { { 1, "tackle" }, { 1, "tide_slash" }, { 8, "shark_bite" }, { 13, "water_fang" }, { 18, "saw_slash" }, { 24, "shark_dart" } },
		model = { skin = Color3.fromRGB(120, 160, 200), bodyColor = Color3.fromRGB(120, 160, 200), hair = 18960149540, face = 7699193, shirt = 15751148627, pants = 14203677855,
			scale = 1.25, weapons = { "kiribachi" } },
	},
	kaya = { -- water bender (based on Katara; IDs from ph: face 75687694492719, shirt 105813237102069, pants 106831612088793, hair 107267233870280)
		name = "Kaya, Wave Bender", universe = "Four Elements Chronicle", types = { "Water" }, rarity = "Uncommon", catchRate = 0.3,
		base = { hp = 60, atk = 54, def = 52, spd = 60 }, ability = "Regenerator",
		learnset = { { 1, "tackle" }, { 1, "water_whip" }, { 10, "healing_water" }, { 15, "whirlpool_cannon" }, { 19, "ice_spikes" } },
		model = { skin = Color3.fromRGB(176, 120, 82), hair = 107267233870280, face = 0, shirt = 105813237102069, pants = 106831612088793,
			acc = { { id = 75687694492719, type = "Face" } }, scale = 0.95, noFace = true },
	},
	shizuma = { -- calm water swordsman (based on Giyu Tomioka; IDs from ph: jacket 125368325716299, hair 89519795689738). Ability Calm Water at Lv 25
		name = "Shizuma, Calm Water Pillar", universe = "Demon Blade Chronicle", types = { "Water", "Martial" }, rarity = "Rare", catchRate = 0.12,
		base = { hp = 66, atk = 76, def = 60, spd = 72 }, ability = "Focused",
		learnset = { { 1, "tackle" }, { 1, "tide_slash" }, { 9, "still_water_cut" }, { 16, "whirlpool_cannon" }, { 20, "water_wheel" }, { 25, "calm_water" } },
		model = { skin = Color3.fromRGB(255, 224, 196), hair = 89519795689738, face = 31117267, shirt = 0, pants = 382537569,
			acc = { { id = 125368325716299, type = "Jacket", layered = true } }, scale = 1.05, weapons = { "katana" } },
	},

	-- ROUTE 4 (the climb east of Kaze Village) --------------------------
	-- Route 4 / Echo Cave Animons. Looks reuse catalog IDs already in the game (placeholders) until ph sends the real IDs.
	gantetsu = { -- based on Tien (Dragon Ball). Catalog IDs from ph
		name = "Gantetsu, Third-Eye Monk", universe = "Saga of the Rising Fist", types = { "Martial", "Earth" }, rarity = "Common", catchRate = 0.42,
		base = { hp = 72, atk = 66, def = 78, spd = 38 }, ability = "ThickSkin",
		learnset = { { 1, "tackle" }, { 1, "rock_smash" }, { 8, "guard" }, { 14, "boulder_toss" }, { 20, "iron_fist" }, { 26, "quake" } },
		model = { skin = Color3.fromRGB(240, 205, 175), hair = 0, face = 31117267, shirt = 16590184179, pants = 16590190398,
			acc = { { id = 18235028558, type = "Face" }, { id = 104245420056725, type = "Back" } }, scale = 1.1 },
	},
	kodama = { -- based on Inosuke (Demon Slayer), boar mask + twin blades. Catalog IDs from ph
		name = "Kodama, Boar Blade", universe = "Demon Blade Chronicle", types = { "Nature", "Wind" }, rarity = "Common", catchRate = 0.42,
		base = { hp = 64, atk = 56, def = 62, spd = 60 }, ability = "Regenerator",
		learnset = { { 1, "vine_lash" }, { 1, "gale_shuriken" }, { 10, "seed_shot" }, { 16, "rejuvenate" }, { 22, "forest_clone" }, { 28, "leaf_storm" } },
		model = { skin = Color3.fromRGB(234, 195, 165), hair = 132914418471356, face = 144075659, shirt = 0, pants = 0,
			acc = { { id = 121475540397286, type = "Shirt", layered = true }, { id = 76027205663275, type = "Waist" } }, scale = 1 },
	},
	hibana = { -- based on Rengoku (Demon Slayer), Flame Hashira. Catalog IDs from ph
		name = "Hibana, Flame Pillar", universe = "Demon Blade Chronicle", types = { "Fire" }, rarity = "Uncommon", catchRate = 0.3,
		base = { hp = 56, atk = 76, def = 50, spd = 74 }, ability = "Focused",
		learnset = { { 1, "ember_slash" }, { 1, "fireball" }, { 10, "focus" }, { 16, "flame_wheel" }, { 22, "blazing_star" }, { 30, "sunflare_dance" } },
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 98715922286558, face = 7317793, shirt = 0, pants = 0,
			acc = { { id = 97790460124350, type = "Jacket", layered = true } }, scale = 1.0 },
	},
	raiga = { -- based on Zenitsu (Demon Slayer), Thunder Breathing. Catalog IDs from ph
		name = "Raiga, Thunder Breath", universe = "Demon Blade Chronicle", types = { "Lightning" }, rarity = "Uncommon", catchRate = 0.28,
		base = { hp = 54, atk = 72, def = 48, spd = 90 }, ability = "Swift",
		learnset = { { 1, "spark_jab" }, { 1, "rapid_strikes" }, { 10, "wind_step" }, { 16, "thunder_lance" }, { 22, "storm_dive" }, { 28, "godspeed" } },
		model = { skin = Color3.fromRGB(241, 210, 180), hair = 91642843534984, face = 7317793, shirt = 0, pants = 0,
			acc = { { id = 134323482211543, type = "Shirt", layered = true }, { id = 13246654363, type = "Waist" } }, scale = 1.0 },
	},

	-- ECHO CAVE (inside the mountain) -------------------------------------
	iwagane = { -- based on Gaara (Naruto), sand gourd. Catalog IDs from ph
		name = "Iwagane, Sand Gourd", universe = "Hidden Leaf Scrolls", types = { "Earth" }, rarity = "Common", catchRate = 0.4,
		base = { hp = 84, atk = 70, def = 88, spd = 28 }, ability = "Guts",
		learnset = { { 1, "tackle" }, { 1, "rock_smash" }, { 10, "stone_skin" }, { 16, "boulder_toss" }, { 24, "quake" }, { 30, "crystal_shard" } },
		model = { skin = Color3.fromRGB(240, 220, 200), hair = 113032261632539, face = 7699193, shirt = 0, pants = 80902136293899,
			acc = { { id = 133819451257015, type = "Back" }, { id = 71805869248486, type = "Back" }, { id = 77731885730639, type = "Shoulder" }, { id = 106932165381539, type = "Shoulder" } }, scale = 1 },
	},
	kurumi = { -- based on Sakura Haruno (Naruto), medical ninja with monster strength. Catalog IDs from ph
		name = "Kurumi, Blossom Medic", universe = "Hidden Leaf Scrolls", types = { "Martial", "Nature" }, rarity = "Uncommon", catchRate = 0.28,
		base = { hp = 66, atk = 78, def = 58, spd = 62 }, ability = "Focused",
		learnset = { { 1, "rapid_strikes" }, { 1, "rock_smash" }, { 10, "rejuvenate" }, { 16, "iron_fist" }, { 22, "quake" }, { 28, "hundred_bloom" } },
		model = { skin = Color3.fromRGB(245, 215, 190), hair = 107042814240019, face = 0, shirt = 4591280321, pants = 117924903008061,
			acc = { { id = 85535476028177, type = "Face" } }, scale = 0.95 },
	},
	yamikage = { -- based on Megumi (Jujutsu Kaisen), shadow summoner. Catalog IDs from ph
		name = "Yamikage, Shadow Summoner", universe = "Cursed Arts Academy", types = { "Curse" }, rarity = "Rare", catchRate = 0.16,
		base = { hp = 60, atk = 82, def = 52, spd = 80 }, ability = "Intimidate",
		learnset = { { 1, "cursed_pulse" }, { 1, "dread_gaze" }, { 10, "soul_drain" }, { 18, "shadow_fang" }, { 26, "black_spark" }, { 34, "domain_collapse" } },
		model = { skin = Color3.fromRGB(241, 210, 180), hair = 0, face = 7317793, shirt = 0, pants = 0,
			acc = { { id = 118552233428175, type = "Hat" }, { id = 121924921438425, type = "Shirt", layered = true } }, scale = 1.0 },
	},
	kairo = { -- based on Goku, base form (Dragon Ball). Catalog IDs from ph
		name = "Kairo, Rising Fist", universe = "Saga of the Rising Fist", types = { "Water", "Martial" }, rarity = "Rare", catchRate = 0.14,
		base = { hp = 66, atk = 80, def = 58, spd = 76 }, ability = "Guts",
		learnset = { { 1, "rapid_strikes" }, { 1, "ki_blast" }, { 8, "water_whip" }, { 10, "whirlwind_kick" }, { 16, "focus" }, { 22, "iron_fist" }, { 30, "tidal_surge_cannon" } },
		moveSwap = { radiant_wave = "tidal_surge_cannon" },
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 137190353488551, face = 7317793, shirt = 0, pants = 0,
			acc = { { id = 97138707442332, type = "Jacket", layered = true } }, scale = 1.0 },
	},

	-- VOLT GYM (Redbrook City) -------------------------------------------
	kagero = { -- based on Kakashi (Naruto), Lightning Blade. Catalog look picked by Claude: hair 133842004639297, outfit 122478327413456, mask 139884514788545
		name = "Kagero, Copy Ninja", universe = "Hidden Leaf Scrolls", types = { "Lightning" }, rarity = "Rare", catchRate = 0.12,
		base = { hp = 64, atk = 84, def = 58, spd = 84 }, ability = "Focused",
		learnset = { { 1, "spark_jab" }, { 1, "rapid_strikes" }, { 10, "godspeed" }, { 16, "thunder_lance" }, { 22, "clone_rush" }, { 30, "lightning_blade" } },
		model = { skin = Color3.fromRGB(241, 210, 180), hair = 133842004639297, face = 0, shirt = 0, pants = 0,
			acc = { { id = 122478327413456, type = "Shirt", layered = true }, { id = 139884514788545, type = "Face" } }, scale = 1.05 },
	},
	raijin = { -- based on Enel (One Piece), god of thunder. Catalog look picked by Claude: hair 18538038391, outfit 119133368524761, drums 13033655257, face 13033667132
		name = "Raijin, Thunder God", universe = "Seven Tides Saga", types = { "Lightning" }, rarity = "Rare", catchRate = 0.08,
		base = { hp = 72, atk = 94, def = 64, spd = 80 }, ability = "Intimidate",
		learnset = { { 1, "spark_jab" }, { 1, "thunder_lance" }, { 10, "godspeed" }, { 18, "storm_dive" }, { 26, "focus" }, { 32, "heavenly_judgment" } },
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 18538038391, face = 0, shirt = 0, pants = 0,
			acc = { { id = 119133368524761, type = "Shirt", layered = true }, { id = 13033655257, type = "Back" }, { id = 13033667132, type = "Face" } }, scale = 1.1 },
	},

	-- SHADOW CAVERN -------------------------------------------------------

	-- SECRET --------------------------------------------------------------
	tetsujin = { -- based on Iron Man (Marvel). IDs from ph: helmet 119000672977067, suit 114584857195629. Only from the secret battle in Redbrook City
		name = "Tetsujin, Iron Genius", universe = "Armored Hero Files", types = { "Lightning", "Fire" }, rarity = "Legendary", catchRate = 0,
		base = { hp = 80, atk = 96, def = 84, spd = 82 }, ability = "Focused",
		learnset = { { 1, "spark_jab" }, { 1, "fireball" }, { 10, "repulsor_blast" }, { 18, "godspeed" }, { 26, "thunder_lance" }, { 34, "unibeam" } },
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 0, face = 7317793, shirt = 0, pants = 0,
			acc = { { id = 119000672977067, type = "Hat" }, { id = 114584857195629, type = "Shirt", layered = true } }, scale = 1.05 },
	},

	-- AMAZON TRAIL (Route 5, past Redbrook City) --------------------------
	kibaryu = { -- a raptor made by Kyoryu's Scary Monsters power. Catalog bundle 188772407256186 (body) + tail 80686840514776
		name = "Kibaryu, Scary Raptor", universe = "Bizarre Star Saga", types = { "Curse" }, rarity = "Uncommon", catchRate = 0.25,
		base = { hp = 58, atk = 78, def = 50, spd = 86 }, ability = "Swift",
		learnset = { { 1, "tackle" }, { 1, "raptor_pounce" }, { 12, "dread_gaze" }, { 20, "raptor_bite" }, { 30, "dino_claw" } },
		model = { skin = Color3.fromRGB(241, 194, 158), hair = 0, face = 0, shirt = 0, pants = 0, noFace = true, scale = 1.25,
			body = { Head = 110253357070161, Torso = 134551756954009, LeftArm = 71962073159384, RightArm = 116187539249108, LeftLeg = 114107509322825, RightLeg = 82980804566668 },
			acc = { { id = 80686840514776, type = "Waist" } } },
	},
	kyoryu = { -- based on Diego Brando (JoJo: Steel Ball Run). Mini boss of the Amazon Trail; joins the team after losing to you.
		-- Catalog look picked by Claude: hat + hair 102887919137677, face 131577113798293, outfit 123736651866990.
		-- Rage = Scary Monsters: at half HP he turns into a dinosaur (bundle 124528995297984, crest 115573542163291, tail 107493223100236)
		name = "Kyoryu, Dino Jockey", universe = "Bizarre Star Saga", types = { "Curse", "Martial" }, rarity = "Rare", catchRate = 0,
		base = { hp = 82, atk = 92, def = 66, spd = 92 }, ability = "Rage",
		learnset = { { 1, "rapid_strikes" }, { 1, "raptor_pounce" }, { 14, "dread_gaze" }, { 22, "raptor_bite" }, { 30, "dino_claw" }, { 40, "jurassic_stampede" } },
		model = { skin = Color3.fromRGB(241, 205, 175), hair = 102887919137677, face = 0, shirt = 0, pants = 0, noFace = true, scale = 1.05,
			acc = { { id = 123736651866990, type = "Jacket", layered = true }, { id = 131577113798293, type = "Face" } } },
		rage = { name = "Scary Monsters", text = "Kyoryu's body is changing... SCARY MONSTERS! He became a dinosaur!",
			mult = { atk = 1.35, spd = 1.35, def = 1 }, color = Color3.fromRGB(70, 220, 200),
			look = { hair = 115573542163291, scale = 1.45, accSet = { { id = 107493223100236, type = "Back" } },
				body = { Head = 91943162763289, Torso = 84056867222092, LeftArm = 118601980459647, RightArm = 85323678240680, LeftLeg = 101893848856275, RightLeg = 131183881120951 } } },
	},

	-- BOSS (not recruitable) ----------------------------------------------
}

for id, c in C.List do
	c.id = id
end

function C.get(id: string)
	return C.List[id]
end

-- Moves known at a given level (last 4 learned)
function C.movesAtLevel(id: string, level: number): { string }
	local c = C.List[id]
	local known = {}
	for _, entry in c.learnset do
		if entry[1] <= level and not table.find(known, entry[2]) then
			table.insert(known, entry[2])
		end
	end
	while #known > 4 do
		table.remove(known, 1)
	end
	return known
end

-- Moves a party/box member knows: its own chosen set (m.moves) or, for old saves, the default for its level
function C.knownMoves(m: any): { string }
	if typeof(m.moves) == "table" then
		local Moves = require(script.Parent.Moves)
		local out = {}
		local swap = C.List[m.id] and C.List[m.id].moveSwap
		for _, id in m.moves do
			-- old saves: a move that was replaced for this character (e.g. Kairo's wave cannon became Water)
			if swap and typeof(id) == "string" and swap[id] then
				id = swap[id]
			end
			if typeof(id) == "string" and Moves[id] and not table.find(out, id) and #out < 4 then
				table.insert(out, id)
			end
		end
		if #out > 0 then
			return out
		end
	end
	return C.movesAtLevel(m.id, m.level)
end

return C
