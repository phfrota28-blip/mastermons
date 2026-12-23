--[[
	MUSIC & SOUND EFFECTS
	=====================
	Swap any id for another Roblox audio asset id (Creator Store > Audio). Volume is 0..1.
	Areas are checked top to bottom; the first box that contains the player picks the overworld music.
	Add a new route/area by adding a box here and a music entry with the same key.
]]
local Audio = {}

Audio.Music = {
	village = { id = 119474756800883, volume = 0.35 }, -- "Leaf Village"
	route1 = { id = 1838926651, volume = 0.35 }, -- "Natural Planet" (APM)
	forest = { id = 1838926651, volume = 0.35 },
	island = { id = 132913849361340, volume = 0.35 }, -- "Soft Island Path"
	cavern = { id = 77719566372748, volume = 0.35 }, -- "Magmatic Pressure" (APM)
	dojo = { id = 1846800656, volume = 0.3 }, -- "Flight Of The Corsairs" (APM)
	route2 = { id = 1838926651, volume = 0.35 },
	ember = { id = 1839223134, volume = 0.3 }, -- "Future Victory" (APM)
	route3 = { id = 1836269417, volume = 0.35 }, -- "Glory Skies" (APM)
	kaze = { id = 9044851079, volume = 0.35 }, -- "Vaggvisa" flute lullaby (APM)
	amazon = { id = 1835780881, volume = 0.35 }, -- "Jungle Adventure" (APM)

	battle_wild = { id = 1837301451, volume = 0.4 }, -- "Epic Battle Simulator" (APM)
	battle_trainer = { id = 1842925663, volume = 0.4 }, -- "Pirate Battle" (APM)
	battle_boss = { id = 139997523791273, volume = 0.45 }, -- "Boss Battle Burnout"
}

-- { key, min corner (x, z), max corner (x, z) }
Audio.Areas = {
	{ "route1", Vector2.new(-46, -142), Vector2.new(46, -74) },
	{ "village", Vector2.new(-100, -74), Vector2.new(100, 115) },
	{ "dojo", Vector2.new(-200, -80), Vector2.new(-100, 0) },
	{ "island", Vector2.new(170, -100), Vector2.new(340, 200) },
	{ "cavern", Vector2.new(-320, -330), Vector2.new(-130, -170) },
	{ "forest", Vector2.new(-320, -330), Vector2.new(170, -74) },
	{ "route2", Vector2.new(-100, -500), Vector2.new(100, -330) },
	{ "ember", Vector2.new(-320, -805), Vector2.new(345, -500) },
	{ "route3", Vector2.new(-160, -1062), Vector2.new(160, -805) },
	{ "kaze", Vector2.new(-160, -1280), Vector2.new(160, -1062) },
	{ "amazon", Vector2.new(908, -1180), Vector2.new(1172, -690) },
}
Audio.DefaultArea = "village"

Audio.Sfx = {
	click = { id = 119393948345399, volume = 0.4 },
	hit = { id = 132504023010884, volume = 0.6 },
	heavyHit = { id = 79476956608476, volume = 0.6 },
	slash = { id = 125132253621935, volume = 0.55 },
	blast = { id = 120917326002370, volume = 0.55 },
	power = { id = 77494535558657, volume = 0.5 },
	heal = { id = 127925310892841, volume = 0.5 },
	levelUp = { id = 73774648241042, volume = 0.5 },
	victory = { id = 1836473422, volume = 0.6 },
	faint = { id = 89308439124902, volume = 0.4 },
}

return Audio
