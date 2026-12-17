-- Stylized scenery props (anime / monster-catcher look) built from plain parts.
-- Used to build the world in Studio and the battle arena templates.
local Scenery = {}

local function mk(class: string, props: any, parent: Instance?): any
	local p = Instance.new(class)
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		(p :: any)[k] = v
	end
	if parent then
		p.Parent = parent
	end
	return p
end
Scenery.part = mk

Scenery.Palette = {
	grassDark = Color3.fromRGB(38, 128, 52),
	grassMid = Color3.fromRGB(58, 158, 60),
	grassLight = Color3.fromRGB(96, 192, 72),
	leaf = { Color3.fromRGB(46, 140, 64), Color3.fromRGB(62, 158, 70), Color3.fromRGB(80, 172, 78), Color3.fromRGB(38, 120, 60) },
	trunk = Color3.fromRGB(110, 74, 48),
	wood = Color3.fromRGB(176, 128, 82),
	woodDark = Color3.fromRGB(122, 86, 56),
	dirt = Color3.fromRGB(214, 180, 122),
	flowers = { Color3.fromRGB(255, 92, 120), Color3.fromRGB(255, 214, 70), Color3.fromRGB(255, 255, 255), Color3.fromRGB(170, 120, 255), Color3.fromRGB(255, 150, 60) },
}
local P = Scenery.Palette

-- Round cartoon tree: trunk + stacked leaf balls
function Scenery.tree(pos: Vector3, scale: number?, rng: Random?, parent: Instance?): Model
	local s = scale or 1
	rng = rng or Random.new()
	local m = Instance.new("Model")
	m.Name = "Tree"
	local h = 7 * s
	mk("Part", { Name = "Trunk", Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, 1.6 * s, 1.6 * s), CFrame = CFrame.new(pos + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = P.trunk, Material = Enum.Material.Wood }, m)
	local col = P.leaf[rng:NextInteger(1, #P.leaf)]
	local function ball(off: Vector3, d: number, c: Color3)
		mk("Part", { Name = "Leaves", Shape = Enum.PartType.Ball, Size = Vector3.one * d, Position = pos + off, Color = c, CastShadow = true }, m)
	end
	ball(Vector3.new(0, h + 2.5 * s, 0), 9 * s, col)
	ball(Vector3.new(2.6 * s, h + 1 * s, 1.2 * s), 6.5 * s, col:Lerp(Color3.new(0, 0, 0), 0.08))
	ball(Vector3.new(-2.4 * s, h + 1.4 * s, -1.4 * s), 6.5 * s, col:Lerp(Color3.new(1, 1, 1), 0.06))
	ball(Vector3.new(0.4 * s, h + 5.6 * s, -0.4 * s), 5.5 * s, col:Lerp(Color3.new(1, 1, 1), 0.12))
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "Leaves" then
			d.CanCollide = false
		end
	end
	m.Parent = parent
	return m
end

-- Pine tree for borders (reads well from the top-down camera)
function Scenery.pine(pos: Vector3, scale: number?, rng: Random?, parent: Instance?): Model
	local s = scale or 1
	rng = rng or Random.new()
	local m = Instance.new("Model")
	m.Name = "Pine"
	mk("Part", { Name = "Trunk", Size = Vector3.new(1.4 * s, 4 * s, 1.4 * s), Position = pos + Vector3.new(0, 2 * s, 0), Color = P.trunk, Material = Enum.Material.Wood }, m)
	local base = Color3.fromRGB(34, 110, 62):Lerp(Color3.fromRGB(50, 140, 70), rng:NextNumber())
	for i = 0, 2 do
		local w = (9 - i * 2.6) * s
		local hh = 4.5 * s
		local y = (3.5 + i * 3.2) * s
		local rot = rng:NextNumber(0, math.pi)
		for k = 0, 1 do
			-- two crossed wedges pairs = a 4-sided cone
			local cf = CFrame.new(pos + Vector3.new(0, y + hh / 2, 0)) * CFrame.Angles(0, rot + k * math.pi / 2, 0)
			mk("WedgePart", { Name = "Leaves", Size = Vector3.new(w * 0.7, hh, w / 2), CFrame = cf * CFrame.new(0, 0, -w / 4) * CFrame.Angles(0, math.pi, 0), Color = base:Lerp(Color3.new(1, 1, 1), i * 0.06), CanCollide = false }, m)
			mk("WedgePart", { Name = "Leaves", Size = Vector3.new(w * 0.7, hh, w / 2), CFrame = cf * CFrame.new(0, 0, w / 4), Color = base:Lerp(Color3.new(1, 1, 1), i * 0.06), CanCollide = false }, m)
		end
	end
	m.Parent = parent
	return m
end

function Scenery.bush(pos: Vector3, scale: number?, rng: Random?, parent: Instance?): Model
	local s = scale or 1
	rng = rng or Random.new()
	local m = Instance.new("Model")
	m.Name = "Bush"
	local col = P.leaf[rng:NextInteger(1, #P.leaf)]
	for i = 1, 3 do
		local d = rng:NextNumber(3.2, 4.4) * s
		local off = Vector3.new(rng:NextNumber(-1.6, 1.6) * s, d * 0.32, rng:NextNumber(-1.6, 1.6) * s)
		mk("Part", { Name = "Leaves", Shape = Enum.PartType.Ball, Size = Vector3.one * d, Position = pos + off, Color = col:Lerp(Color3.new(1, 1, 1), (i - 1) * 0.05), CanCollide = i == 1 }, m)
	end
	m.Parent = parent
	return m
end

function Scenery.flower(pos: Vector3, rng: Random?, parent: Instance?)
	rng = rng or Random.new()
	local c = P.flowers[rng:NextInteger(1, #P.flowers)]
	mk("Part", { Name = "Stem", Size = Vector3.new(0.15, 0.7, 0.15), Position = pos + Vector3.new(0, 0.35, 0), Color = P.grassDark, CanCollide = false, CastShadow = false }, parent)
	mk("Part", { Name = "Bloom", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.6, Position = pos + Vector3.new(0, 0.8, 0), Color = c, CanCollide = false, CastShadow = false }, parent)
end

-- Tall grass patch (where wild encounters happen): dense spiky tufts on a darker base
function Scenery.tallGrass(cf: CFrame, sizeX: number, sizeZ: number, rng: Random?, parent: Instance?, cell: number?): Model
	rng = rng or Random.new()
	cell = cell or 2
	local m = Instance.new("Model")
	m.Name = "TallGrass"
	mk("Part", { Name = "Base", Size = Vector3.new(sizeX, 0.3, sizeZ), CFrame = cf * CFrame.new(0, 0.15, 0), Color = P.grassDark, Material = Enum.Material.Grass, CanCollide = false, CastShadow = false }, m)
	local nx, nz = math.floor(sizeX / cell), math.floor(sizeZ / cell)
	for ix = 0, nx - 1 do
		for iz = 0, nz - 1 do
			local x = -sizeX / 2 + (ix + 0.5) * (sizeX / nx) + rng:NextNumber(-0.4, 0.4)
			local z = -sizeZ / 2 + (iz + 0.5) * (sizeZ / nz) + rng:NextNumber(-0.4, 0.4)
			for k = 1, 3 do
				local h = rng:NextNumber(2.6, 3.6)
				local w = rng:NextNumber(1.3, 1.8)
				local yaw = rng:NextNumber(0, math.pi * 2)
				local off = Vector3.new(rng:NextNumber(-0.6, 0.6), 0, rng:NextNumber(-0.6, 0.6))
				local c = P.grassMid:Lerp(P.grassLight, rng:NextNumber()):Lerp(P.grassDark, (k == 1) and 0.35 or 0)
				mk("CornerWedgePart", {
					Name = "Blade", Size = Vector3.new(w, h, w),
					CFrame = cf * CFrame.new(x + off.X, h / 2 + 0.2, z + off.Z) * CFrame.Angles(rng:NextNumber(-0.12, 0.12), yaw, rng:NextNumber(-0.12, 0.12)),
					Color = c, CanCollide = false, CastShadow = false, CanQuery = false, CanTouch = false,
				}, m)
			end
		end
	end
	m.Parent = parent
	return m
end

-- Wooden fence between two points (posts + 2 rails)
function Scenery.fence(a: Vector3, b: Vector3, parent: Instance?): Model
	local m = Instance.new("Model")
	m.Name = "Fence"
	local len = (b - a).Magnitude
	local dir = (b - a).Unit
	local n = math.max(1, math.floor(len / 5))
	for i = 0, n do
		local p = a + dir * (len * i / n)
		mk("Part", { Name = "Post", Size = Vector3.new(0.8, 3.4, 0.8), Position = p + Vector3.new(0, 1.7, 0), Color = P.woodDark, Material = Enum.Material.Wood }, m)
		mk("Part", { Name = "Cap", Size = Vector3.new(1, 0.3, 1), Position = p + Vector3.new(0, 3.5, 0), Color = P.wood }, m)
	end
	for _, y in { 1.3, 2.6 } do
		local mid = (a + b) / 2 + Vector3.new(0, y, 0)
		mk("Part", { Name = "Rail", Size = Vector3.new(0.35, 0.5, len), CFrame = CFrame.lookAt(mid, mid + dir), Color = P.wood, Material = Enum.Material.Wood }, m)
	end
	m.Parent = parent
	return m
end

-- Signpost with text on both faces
function Scenery.sign(pos: Vector3, facing: Vector3, title: string, sub: string?, parent: Instance?): Model
	local m = Instance.new("Model")
	m.Name = "Sign"
	for _, x in { -2.2, 2.2 } do
		mk("Part", { Name = "Post", Size = Vector3.new(0.6, 4.5, 0.6), CFrame = CFrame.lookAt(pos, pos + facing) * CFrame.new(x, 2.25, 0), Color = P.woodDark, Material = Enum.Material.Wood }, m)
	end
	local board = mk("Part", { Name = "Board", Size = Vector3.new(6.4, 2.8, 0.4), CFrame = CFrame.lookAt(pos, pos + facing) * CFrame.new(0, 4.2, 0), Color = P.wood, Material = Enum.Material.Wood }, m)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local g = Instance.new("SurfaceGui")
		g.Face = face
		g.PixelsPerStud = 40
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(1, sub and 0.62 or 1)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.TextColor3 = Color3.fromRGB(255, 250, 235)
		t.Text = title
		local st = Instance.new("UIStroke")
		st.Thickness = 3
		st.Color = Color3.fromRGB(70, 44, 24)
		st.Parent = t
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 12)
		pad.PaddingRight = UDim.new(0, 12)
		pad.PaddingTop = UDim.new(0, 8)
		pad.Parent = t
		t.Parent = g
		if sub then
			local s2 = t:Clone()
			s2.Position = UDim2.fromScale(0, 0.6)
			s2.Size = UDim2.fromScale(1, 0.36)
			s2.Text = sub
			s2.TextColor3 = Color3.fromRGB(255, 226, 150)
			s2.Parent = g
		end
		g.Parent = board
	end
	m.Parent = parent
	return m
end

return Scenery
