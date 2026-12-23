--!strict
-- Global tuning values. Change numbers here instead of inside the systems.
local GameConfig = {}

GameConfig.Camera = {
	-- Offset from the player's character. Camera sits behind (+Z) and above, looking down, like modern 3D monster RPGs.
	Offset = Vector3.new(0, 44, 32),
	FieldOfView = 42,
	FollowSharpness = 9, -- higher = snappier follow
	ZoomMin = 0.7, -- scroll wheel / pinch zoom range (multiplier on Offset)
	ZoomMax = 1.3,
	ZoomStep = 0.08,
	CustomizeOffset = Vector3.new(0, 2.2, -11), -- camera in front of the character on the customization screen
	-- When a building/wall is between the camera and the player, the camera zooms in in front of it.
	OcclusionRadius = 1.2, -- thickness of the line of sight check (studs)
	OcclusionPadding = 1.5, -- how far in front of the obstacle the camera stops (studs)
	OcclusionMinDistance = 8, -- never zoom closer than this to the player (studs)
	OcclusionInSharpness = 30, -- how fast it zooms in when something blocks (higher = faster)
	OcclusionOutSharpness = 4, -- how fast it zooms back out when the way is clear
	-- Cave camera: when there's a rock (Terrain) ceiling over the player, the high top-down camera would end up
	-- glued to the character, so it drops under the ceiling and looks from behind at a shallow angle instead.
	CaveBack = 24, -- how far behind the player (studs)
	CaveUp = 11, -- how high above the player's chest, lowered further when the ceiling is low
	CaveCeilingCheck = 40, -- a Terrain ceiling closer than this above the player counts as "in a cave"
	CaveCeilingGap = 2.5, -- keep the camera this far under the ceiling
	CaveFieldOfView = 60,
	CaveMinDistance = 4, -- in caves the camera may come this close before stopping at a wall
}

GameConfig.Player = {
	WalkSpeed = 22,
	SprintSpeed = 32, -- hold Shift (or the RUN button on mobile)
	JumpPower = 40,
}

GameConfig.Customization = {
	-- true: keep the player's own Roblox body/head/proportions and only swap catalog items
	--       (note: classic Faces don't show on animated/dynamic heads).
	-- false: everyone starts from the same default body, so every catalog item fits the same way.
	KeepPlayerBody = false,
}

GameConfig.Party = { MaxSize = 6 }

GameConfig.Encounters = {
	StepDistance = 5, -- studs walked in a zone between encounter rolls
	Cooldown = 4, -- seconds after a battle before another wild encounter can trigger
}

GameConfig.Battle = {
	EnergyStart = 30,
	EnergyPerTurn = 20,
	EnergyMax = 100,
	TransformCost = 50,
	ArenaOrigin = Vector3.new(0, 700, 0),
	ArenaSpacing = 800,
	XpBase = 60,
	TrainerXpMult = 1.5,
}

GameConfig.DataStoreName = "Mastermons_Profiles_v1"

GameConfig.StartItems = { Potion = 3, RecruitScroll = 0, TrainingScroll = 0 }

return GameConfig
