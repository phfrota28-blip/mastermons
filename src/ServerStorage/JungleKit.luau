-- Edit-time helpers for the Amazon Trail (Route 5) rainforest (not used at runtime). Uses BuildKit for the ground height.
-- Leaves never collide and are skipped by raycasts, so they don't push the follow camera in.
local J = {}
local K = require(script.Parent.BuildKit)
local rng = Random.new(51)
J.rng = rng

local GREENS = { Color3.fromRGB(34, 116, 58), Color3.fromRGB(46, 134, 62), Color3.fromRGB(30, 100, 54), Color3.fromRGB(66, 150, 66), Color3.fromRGB(88, 168, 70) }
local BARK = { Color3.fromRGB(116, 84, 58), Color3.fromRGB(132, 100, 72), Color3.fromRGB(98, 72, 52) }
local STONE = Color3.fromRGB(142, 146, 132)
local MOSS = Color3.fromRGB(92, 138, 74)
local function pick(t) return t[rng:NextInteger(1, #t)] end
J.stone, J.moss = STONE, MOSS

-- stretched sphere (canopies, leaves, animal bodies)
function J.blob(parent, size, cf, color, name, props)
	local p = K.part(parent, size, cf, color, { Name = name or "Leaves", CanCollide = false, CanQuery = false, CanTouch = false })
	for k, v in props or {} do
		p[k] = v
	end
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = p
	return p
end

function J.vine(parent, top, len, color)
	K.part(parent, Vector3.new(0.22, len, 0.22), CFrame.new(top - Vector3.new(0, len / 2, 0)), color or Color3.fromRGB(70, 130, 56), { Name = "Vine", CanCollide = false, CanQuery = false, CastShadow = false })
end

-- giant tree: buttress roots, tall trunk, flat layered crown with hanging vines. About 27 * s tall
function J.kapok(parent, x, z, s)
	local g = K.g(x, z)
	local m = K.model(parent, "Kapok")
	local h, bark, c = 19 * s, pick(BARK), pick(GREENS)
	K.cyl(m, g - Vector3.new(0, 1, 0), g + Vector3.new(0, h, 0), 2.5 * s, bark)
	local a0 = rng:NextNumber(0, 6)
	for i = 0, 3 do
		local cf = CFrame.new(g) * CFrame.Angles(0, a0 + i * math.pi / 2, 0)
		K.part(m, Vector3.new(0.7 * s, 5 * s, 2.8 * s), cf * CFrame.new(0, 2.2 * s, 2.3 * s) * CFrame.Angles(0, math.pi, 0), bark, { class = "WedgePart", Name = "Root" })
	end
	J.blob(m, Vector3.new(17, 6, 17) * s, CFrame.new(g + Vector3.new(0, h, 0)), c)
	for i = 1, 3 do
		local a = a0 + i * 2.1
		local off = Vector3.new(math.cos(a) * 5.4, rng:NextNumber(-2.4, 0.4), math.sin(a) * 5.4) * s
		J.blob(m, Vector3.new(11, 4.6, 11) * s, CFrame.new(g + Vector3.new(0, h, 0) + off), c:Lerp(Color3.new(1, 1, 0.5), 0.06 * i))
		if i < 3 then
			J.vine(m, g + Vector3.new(0, h - 1.5 * s, 0) + off * 1.2, rng:NextNumber(5, 10) * s)
		end
	end
	J.blob(m, Vector3.new(10, 5, 10) * s, CFrame.new(g + Vector3.new(0, h + 3.4 * s, 0)), c:Lerp(Color3.new(1, 1, 0.6), 0.16))
	return m
end

-- acai-style palm with a bent trunk. About 14 * s tall
function J.palm(parent, x, z, s)
	local g = K.g(x, z)
	local m = K.model(parent, "Palm")
	local bark, c = Color3.fromRGB(146, 118, 84), pick(GREENS):Lerp(Color3.fromRGB(120, 190, 70), 0.35)
	local a = rng:NextNumber(0, 6.28)
	local lean = Vector3.new(math.cos(a), 0, math.sin(a)) * s
	local p1, p2 = g + Vector3.new(0, 6 * s, 0) + lean * 0.7, g + Vector3.new(0, 11.5 * s, 0) + lean * 2.2
	K.cyl(m, g - Vector3.new(0, 1, 0), p1, 1 * s, bark)
	K.cyl(m, p1, p2, 0.85 * s, bark)
	for i = 0, 6 do
		local cf = CFrame.new(p2) * CFrame.Angles(0, a + i * 0.898, 0) * CFrame.Angles(math.rad(-6 - 16 * (i % 2)), 0, 0)
		J.blob(m, Vector3.new(1.9, 0.45, 7.5) * s, cf * CFrame.new(0, 0.2, -3.5 * s), c:Lerp(Color3.new(1, 1, 0.4), (i % 3) * 0.07))
	end
	J.blob(m, Vector3.new(1.3, 1.5, 1.3) * s, CFrame.new(p2 - Vector3.new(0, 0.9 * s, 0)), Color3.fromRGB(74, 44, 92), "Acai")
	return m
end

-- banana plant: big upright leaves. About 6.5 * s tall
function J.banana(parent, x, z, s)
	local g = K.g(x, z)
	local m = K.model(parent, "BananaPlant")
	local c = pick(GREENS):Lerp(Color3.fromRGB(130, 200, 80), 0.4)
	K.cyl(m, g - Vector3.new(0, 0.5, 0), g + Vector3.new(0, 2.6 * s, 0), 0.8 * s, Color3.fromRGB(128, 150, 84))
	local a = rng:NextNumber(0, 6)
	for i = 0, 4 do
		local cf = CFrame.new(g + Vector3.new(0, 2.2 * s, 0)) * CFrame.Angles(0, a + i * 1.257, 0) * CFrame.Angles(math.rad(48 - (i % 2) * 20), 0, 0)
		J.blob(m, Vector3.new(2, 0.3, 5.4) * s, cf * CFrame.new(0, 0, -2.5 * s), c:Lerp(Color3.new(1, 1, 0.5), i * 0.04))
	end
	return m
end

function J.fern(parent, x, z, s)
	local g = K.g(x, z)
	local m = K.model(parent, "Fern")
	local c = pick(GREENS)
	local a = rng:NextNumber(0, 6)
	for i = 0, 4 do
		local cf = CFrame.new(g + Vector3.new(0, 0.4 * s, 0)) * CFrame.Angles(0, a + i * 1.257, 0) * CFrame.Angles(math.rad(28), 0, 0)
		J.blob(m, Vector3.new(0.9, 0.25, 3.4) * s, cf * CFrame.new(0, 0, -1.6 * s), c:Lerp(Color3.new(1, 1, 0.5), i * 0.05), "Leaves", { CastShadow = false })
	end
	return m
end

-- heliconia: the red and yellow hanging flower of the rainforest
function J.heliconia(parent, x, z, s)
	local m = J.fern(parent, x, z, s * 0.8)
	m.Name = "Heliconia"
	local g = K.g(x, z)
	K.part(m, Vector3.new(0.2, 3.4 * s, 0.2), g + Vector3.new(0, 1.7 * s, 0), Color3.fromRGB(80, 140, 60), { Name = "Stem", CanCollide = false, CanQuery = false })
	for i = 0, 3 do
		local side = i % 2 == 0 and 1 or -1
		J.blob(m, Vector3.new(1.3, 0.5, 0.5) * s, CFrame.new(g + Vector3.new(side * 0.5 * s, (3.4 - i * 0.55) * s, 0)) * CFrame.Angles(0, 0, side * 0.5), i == 3 and Color3.fromRGB(255, 206, 70) or Color3.fromRGB(232, 62, 66), "Bloom", { CastShadow = false })
	end
	return m
end

-- giant water lily (vitoria-regia): flat pad with a raised rim, solid enough to stand on
function J.lilypad(parent, x, z, d, flower)
	local g = K.g(x, z)
	local m = K.model(parent, "LilyPad")
	local cf = CFrame.new(g + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.rad(90))
	K.part(m, Vector3.new(0.5, d, d), cf, Color3.fromRGB(150, 92, 86), { Shape = Enum.PartType.Cylinder, Name = "Rim" })
	K.part(m, Vector3.new(0.56, d - 0.5, d - 0.5), cf, Color3.fromRGB(86, 172, 82), { Shape = Enum.PartType.Cylinder, Name = "Pad" })
	if flower then
		for i = 0, 4 do
			J.blob(m, Vector3.new(0.6, 0.35, 1.5), CFrame.new(g + Vector3.new(d * 0.2, 0.7, 0)) * CFrame.Angles(0, i * 1.257, 0) * CFrame.Angles(math.rad(35), 0, 0) * CFrame.new(0, 0, -0.6), Color3.fromRGB(255, 214, 232), "Petal", { CastShadow = false })
		end
		K.ball(m, g + Vector3.new(d * 0.2, 0.8, 0), 0.6, Color3.fromRGB(255, 214, 90), "Bloom").CanCollide = false
	end
	return m
end

-- plank bridge between two points (the deck sits at the points' height)
function J.bridge(parent, a, b, w)
	local m = K.model(parent, "WoodBridge")
	local len = (b - a).Magnitude
	local cf = CFrame.lookAt((a + b) / 2, b)
	local wood = Color3.fromRGB(160, 114, 74)
	K.part(m, Vector3.new(w, 0.5, len), cf * CFrame.new(0, -0.3, 0), wood:Lerp(Color3.new(0, 0, 0), 0.3), { Name = "Deck" })
	local n = math.floor(len / 1.6)
	for i = 0, n do
		K.part(m, Vector3.new(w + rng:NextNumber(0, 0.8), 0.3, 1.3), cf * CFrame.new(rng:NextNumber(-0.2, 0.2), 0.02, -len / 2 + i * len / n), wood:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.18)), { Name = "Plank" })
	end
	for _, sx in { -1, 1 } do
		local prev
		for i = 0, 4 do
			local p = (cf * CFrame.new(sx * w / 2, 0, -len / 2 + i * len / 4)).Position
			K.part(m, Vector3.new(0.7, 4.4, 0.7), CFrame.new(p + Vector3.new(0, 0.8, 0)), Color3.fromRGB(112, 78, 52), { Name = "Post" })
			local top = p + Vector3.new(0, 2.6, 0)
			if prev then
				local mid = (prev + top) / 2 - Vector3.new(0, 0.5, 0)
				K.cyl(m, prev, mid, 0.3, Color3.fromRGB(206, 176, 120), "Rope")
				K.cyl(m, mid, top, 0.3, Color3.fromRGB(206, 176, 120), "Rope")
			end
			prev = top
		end
	end
	return m
end

function J.macaw(parent, cf, color)
	local m = K.model(parent, "Macaw")
	local blue, yellow = Color3.fromRGB(40, 110, 220), Color3.fromRGB(255, 205, 60)
	J.blob(m, Vector3.new(1, 1.9, 1.1), cf * CFrame.new(0, 1, 0) * CFrame.Angles(0.25, 0, 0), color, "Body")
	J.blob(m, Vector3.new(0.95, 0.95, 1), cf * CFrame.new(0, 2.1, -0.25), color, "Head")
	J.blob(m, Vector3.new(0.35, 0.6, 0.6), cf * CFrame.new(0, 2, -0.8), Color3.fromRGB(40, 38, 44), "Beak")
	for _, sx in { -1, 1 } do
		J.blob(m, Vector3.new(0.3, 1.7, 0.9), cf * CFrame.new(sx * 0.55, 0.95, 0.15) * CFrame.Angles(0.3, 0, 0), blue, "Wing")
		J.blob(m, Vector3.new(0.12, 0.25, 0.25), cf * CFrame.new(sx * 0.42, 2.2, -0.5), Color3.new(1, 1, 1), "Eye")
	end
	K.part(m, Vector3.new(0.5, 2.2, 0.2), cf * CFrame.new(0, -0.7, 0.75) * CFrame.Angles(0.4, 0, 0), yellow, { Name = "Tail", CanCollide = false, CanQuery = false })
	return m
end

function J.capybara(parent, x, z, yaw, s)
	local m = K.model(parent, "Capybara")
	local cf = CFrame.new(K.g(x, z)) * CFrame.Angles(0, yaw, 0)
	local fur, dark = Color3.fromRGB(156, 108, 68), Color3.fromRGB(84, 58, 42)
	J.blob(m, Vector3.new(2.3, 2.3, 3.8) * s, cf * CFrame.new(0, 1.9 * s, 0), fur, "Body", { CanCollide = true })
	J.blob(m, Vector3.new(1.5, 1.5, 2) * s, cf * CFrame.new(0, 2.7 * s, -2.1 * s), fur, "Head")
	J.blob(m, Vector3.new(1.2, 1.1, 1) * s, cf * CFrame.new(0, 2.5 * s, -2.9 * s), dark, "Snout")
	for _, sx in { -1, 1 } do
		J.blob(m, Vector3.new(0.4, 0.5, 0.3) * s, cf * CFrame.new(sx * 0.55 * s, 3.4 * s, -1.6 * s), dark, "Ear")
		J.blob(m, Vector3.new(0.2, 0.28, 0.28) * s, cf * CFrame.new(sx * 0.68 * s, 2.95 * s, -2.4 * s), Color3.fromRGB(20, 18, 20), "Eye")
		for _, sz in { -1, 1 } do
			K.part(m, Vector3.new(0.6, 1.2, 0.7) * s, cf * CFrame.new(sx * 0.7 * s, 0.6 * s, sz * 1.1 * s), dark, { Name = "Leg", CanCollide = false })
		end
	end
	return m
end

-- three-toed dinosaur footprint pressed into the ground
function J.footprint(parent, x, z, yaw)
	local m = K.model(parent, "Footprint")
	local cf = CFrame.new(K.g(x, z) + Vector3.new(0, 0.42, 0)) * CFrame.Angles(0, yaw, 0)
	local c = Color3.fromRGB(92, 66, 44)
	J.blob(m, Vector3.new(1.3, 0.16, 1.5), cf, c, "Print", { CastShadow = false })
	for i = -1, 1 do
		J.blob(m, Vector3.new(0.5, 0.16, 1.7), cf * CFrame.Angles(0, -i * 0.5, 0) * CFrame.new(0, 0, -1.4), c, "Print", { CastShadow = false })
	end
	return m
end

-- broken mossy column
function J.column(parent, x, z, h)
	local g = K.g(x, z)
	local m = K.model(parent, "Column")
	K.part(m, Vector3.new(4, 1, 4), g + Vector3.new(0, 0.4, 0), STONE, { Name = "Base" })
	K.cyl(m, g, g + Vector3.new(0, h, 0), 2.6, STONE:Lerp(Color3.new(1, 1, 1), 0.1), "Shaft")
	K.part(m, Vector3.new(2.8, 0.7, 2.8), CFrame.new(g + Vector3.new(0, h, 0)) * CFrame.Angles(0.12, 0.5, 0.1), MOSS, { Name = "Moss" })
	return m
end

return J
