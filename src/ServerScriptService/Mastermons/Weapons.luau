--[[
	Weapons built from parts and welded to battle rigs.
	Characters.model.weapons = { "cleaver" } or { { kind = "katana", hand = "L" }, ... }
	kinds: katana, katana_black, katana_flame, cleaver, rod, slingshot, knife, staff, samehada, kiribachi
	hand: "R" (default), "L", "mouth"
	Every weapon is built along local -Y (grip at the origin), so the hand offset decides where it points.
]]
local Weapons = {}

local function newPiece(m: Model, attach: BasePart, base: CFrame, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.CanCollide, p.CanQuery, p.CanTouch, p.Massless, p.Anchored = false, false, false, true, false
	p.CastShadow = false
	p.CFrame = base * cf
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = attach, p
	w.Parent = p
	p.Parent = m
	return p
end

local CYL = Enum.PartType.Cylinder
local BALL = Enum.PartType.Ball
local METAL = Enum.Material.Metal
local NEON = Enum.Material.Neon
local rad = math.rad

-- builders: (piece) where piece(name, size, cf, color, mat, shape)
local BUILD = {}

function BUILD.katana(piece, opts)
	piece("Grip", Vector3.new(0.22, 1.1, 0.22), CFrame.new(0, 0.1, 0), opts.grip or Color3.fromRGB(25, 25, 30), Enum.Material.Fabric)
	piece("Guard", Vector3.new(0.12, 0.55, 0.55), CFrame.new(0, -0.5, 0) * CFrame.Angles(0, 0, rad(90)), opts.guard or Color3.fromRGB(210, 170, 60), METAL, CYL)
	piece("Blade", Vector3.new(0.08, 3.4, 0.26), CFrame.new(0, -2.25, 0), opts.blade or Color3.fromRGB(215, 220, 230), METAL)
	if opts.edge then
		piece("Edge", Vector3.new(0.09, 3.3, 0.08), CFrame.new(0, -2.25, -0.12), opts.edge, NEON)
	end
end

BUILD.katana_black = function(piece)
	BUILD.katana(piece, { grip = Color3.fromRGB(20, 20, 20), guard = Color3.fromRGB(30, 30, 30), blade = Color3.fromRGB(28, 28, 32), edge = Color3.fromRGB(180, 30, 40) })
end
BUILD.katana_flame = function(piece)
	BUILD.katana(piece, { grip = Color3.fromRGB(20, 30, 30), guard = Color3.fromRGB(40, 40, 40), blade = Color3.fromRGB(30, 30, 34), edge = Color3.fromRGB(255, 120, 40) })
end

-- big cleaver sword (Kuro): wrapped grip, no guard, wide dark blade with a silver edge
function BUILD.cleaver(piece)
	piece("Grip", Vector3.new(0.26, 1.4, 0.26), CFrame.new(0, 0.2, 0), Color3.fromRGB(240, 240, 240), Enum.Material.Fabric)
	piece("Collar", Vector3.new(0.34, 0.2, 0.34), CFrame.new(0, -0.55, 0), Color3.fromRGB(150, 150, 160), METAL)
	piece("Blade", Vector3.new(0.14, 4.6, 1.1), CFrame.new(0, -2.95, -0.25), Color3.fromRGB(45, 45, 52), METAL)
	piece("Edge", Vector3.new(0.15, 4.6, 0.28), CFrame.new(0, -2.95, -0.85), Color3.fromRGB(225, 230, 240), METAL)
	piece("Tip", Vector3.new(0.14, 0.7, 1.35), CFrame.new(0, -5.45, -0.37) * CFrame.Angles(rad(-25), 0, 0), Color3.fromRGB(225, 230, 240), METAL)
	-- trailing cloth
	piece("Cloth", Vector3.new(0.08, 1.6, 0.2), CFrame.new(0, 1.4, 0.15) * CFrame.Angles(rad(20), 0, 0), Color3.fromRGB(240, 240, 240), Enum.Material.Fabric)
end

-- living shark-scale greatsword (Kaisa / Kisame's Samehada): long wrapped hilt, thick club-like blade covered in scales
function BUILD.samehada(piece)
	local wrap = Color3.fromRGB(235, 235, 240)
	local body = Color3.fromRGB(70, 95, 130)
	local scale = Color3.fromRGB(110, 140, 180)
	piece("Grip", Vector3.new(0.3, 1.6, 0.3), CFrame.new(0, 0.3, 0), Color3.fromRGB(60, 60, 70), Enum.Material.Fabric)
	piece("Pommel", Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, 1.15, 0), Color3.fromRGB(200, 170, 70), METAL, BALL)
	piece("Body", Vector3.new(0.55, 5.2, 1.05), CFrame.new(0, -3.0, 0), body, Enum.Material.Slate)
	piece("Tip", Vector3.new(0.55, 0.9, 1.05), CFrame.new(0, -5.75, 0) * CFrame.Angles(rad(0), 0, 0), body, Enum.Material.Slate)
	-- bandage wrapping near the hilt
	for i = 0, 2 do
		piece("Wrap" .. i, Vector3.new(0.62, 0.22, 1.12), CFrame.new(0, -0.75 - i * 0.35, 0) * CFrame.Angles(rad(12), 0, 0), wrap, Enum.Material.Fabric)
	end
	-- spiky scales along both edges
	for i = 0, 6 do
		local y = -1.8 - i * 0.62
		for _, sd in { -1, 1 } do
			piece("Scale" .. i .. "_" .. sd, Vector3.new(0.35, 0.42, 0.42), CFrame.new(0, y, sd * 0.6) * CFrame.Angles(rad(45), 0, 0), scale, Enum.Material.Slate)
		end
	end
end

-- Kiribachi (Nokogiri): long straight blade with a row of saw teeth along one edge
function BUILD.kiribachi(piece)
	local steel = Color3.fromRGB(200, 205, 215)
	piece("Grip", Vector3.new(0.3, 1.5, 0.3), CFrame.new(0, 0.25, 0), Color3.fromRGB(90, 50, 40), Enum.Material.Fabric)
	piece("Guard", Vector3.new(0.5, 0.3, 0.9), CFrame.new(0, -0.55, 0), Color3.fromRGB(70, 70, 80), METAL)
	piece("Blade", Vector3.new(0.18, 5.6, 0.75), CFrame.new(0, -3.5, 0.1), steel, METAL)
	for i = 0, 9 do
		piece("Tooth" .. i, Vector3.new(0.16, 0.42, 0.42), CFrame.new(0, -1.1 - i * 0.55, -0.35) * CFrame.Angles(rad(45), 0, 0), steel, METAL)
	end
end

-- fishing rod (Jun): long pole, reel, line with a bobber at the tip
function BUILD.rod(piece)
	piece("Handle", Vector3.new(0.26, 1.2, 0.26), CFrame.new(0, 0.1, 0), Color3.fromRGB(120, 80, 45))
	piece("Reel", Vector3.new(0.25, 0.45, 0.45), CFrame.new(0.25, -0.35, 0) * CFrame.Angles(0, 0, 0), Color3.fromRGB(200, 200, 210), METAL, CYL)
	piece("Pole", Vector3.new(0.14, 5.6, 0.14), CFrame.new(0, -3.2, 0), Color3.fromRGB(60, 140, 70))
	piece("Tip", Vector3.new(0.1, 0.4, 0.1), CFrame.new(0, -6.2, 0), Color3.fromRGB(230, 60, 60))
end

-- slingshot (Tobi): Y-shaped frame with a band
function BUILD.slingshot(piece)
	local wood = Color3.fromRGB(150, 95, 50)
	piece("Handle", Vector3.new(0.34, 1.3, 0.34), CFrame.new(0, 0.05, 0), wood)
	piece("ArmL", Vector3.new(0.3, 1.4, 0.3), CFrame.new(0, -0.7, 0) * CFrame.Angles(0, 0, rad(30)) * CFrame.new(0, -0.65, 0), wood)
	piece("ArmR", Vector3.new(0.3, 1.4, 0.3), CFrame.new(0, -0.7, 0) * CFrame.Angles(0, 0, rad(-30)) * CFrame.new(0, -0.65, 0), wood)
	piece("Band", Vector3.new(1.5, 0.12, 0.12), CFrame.new(0, -1.85, 0), Color3.fromRGB(230, 60, 60))
	piece("Pouch", Vector3.new(0.45, 0.3, 0.45), CFrame.new(0, -1.85, 0.3), Color3.fromRGB(90, 60, 40))
end

function BUILD.knife(piece)
	piece("Grip", Vector3.new(0.2, 0.6, 0.2), CFrame.new(0, 0.1, 0), Color3.fromRGB(120, 40, 40))
	piece("Guard", Vector3.new(0.5, 0.1, 0.18), CFrame.new(0, -0.25, 0), Color3.fromRGB(210, 170, 60), METAL)
	piece("Blade", Vector3.new(0.08, 1.8, 0.32), CFrame.new(0, -1.2, 0), Color3.fromRGB(220, 225, 235), METAL)
end

-- weather staff (Mira): segmented blue pole with orbs
function BUILD.staff(piece)
	piece("Pole", Vector3.new(0.18, 4.8, 0.18), CFrame.new(0, -1.4, 0), Color3.fromRGB(70, 130, 220), METAL)
	for i, y in { 1.0, -1.4, -3.8 } do
		piece("Orb" .. i, Vector3.new(0.42, 0.42, 0.42), CFrame.new(0, y, 0), Color3.fromRGB(140, 210, 255), NEON, BALL)
	end
end

-- hand offsets: blade forward and slightly down, like Jin's katanas
local function handOffset(kind: string, side: number): CFrame
	if kind == "rod" then
		return CFrame.new(0, -0.15, 0) * CFrame.Angles(rad(125), 0, rad(-10 * side))
	elseif kind == "staff" then
		return CFrame.new(0, -0.15, 0) * CFrame.Angles(rad(165), 0, 0) * CFrame.new(0, 1.2, 0)
	elseif kind == "slingshot" then
		return CFrame.new(0, -0.2, 0) * CFrame.Angles(rad(110), 0, 0)
	end
	return CFrame.new(0, -0.15, 0) * CFrame.Angles(rad(75), 0, rad(-15 * side))
end

function Weapons.attach(rig: Model, list: { any })
	for _, w in list do
		local spec = typeof(w) == "string" and { kind = w } or w
		local build = BUILD[spec.kind]
		local hand = spec.hand or "R"
		local attach, offset
		if hand == "mouth" then
			attach = rig:FindFirstChild("Head")
			offset = CFrame.new(-0.35, -0.2, -0.55) * CFrame.Angles(0, 0, rad(90))
		else
			attach = rig:FindFirstChild(hand == "L" and "LeftHand" or "RightHand")
			offset = handOffset(spec.kind, hand == "L" and -1 or 1)
		end
		if build and attach then
			local m = Instance.new("Model")
			m.Name = "Weapon_" .. spec.kind
			local base = attach.CFrame * offset
			build(function(name, size, cf, color, mat, shape)
				return newPiece(m, attach, base, name, size, cf, color, mat, shape)
			end, {})
			if spec.kind == "rod" then
				-- fishing line hangs straight down from the rod tip
				local tip = m:FindFirstChild("Tip") :: BasePart?
				if tip then
					local top = tip.Position
					local function hang(name, size, worldCF, color, shape)
						newPiece(m, attach, CFrame.identity, name, size, worldCF, color, nil, shape)
					end
					hang("Line", Vector3.new(0.04, 2.4, 0.04), CFrame.new(top - Vector3.new(0, 1.2, 0)), Color3.fromRGB(240, 240, 240))
					hang("BobberTop", Vector3.new(0.4, 0.4, 0.4), CFrame.new(top - Vector3.new(0, 2.45, 0)), Color3.fromRGB(230, 50, 50), BALL)
					hang("BobberBottom", Vector3.new(0.36, 0.36, 0.36), CFrame.new(top - Vector3.new(0, 2.75, 0)), Color3.fromRGB(250, 250, 250), BALL)
				end
			end
			m.Parent = rig
		end
	end
end

return Weapons
