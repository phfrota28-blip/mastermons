-- Edit-time helpers used to build the cartoon world (not used at runtime).
local K = {}
local RNG = Random.new(7)
K.rng = RNG

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { workspace.Terrain }

function K.groundY(x, z)
	local r = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), rp)
	return r and r.Position.Y or 2
end
function K.g(x, z) return Vector3.new(x, K.groundY(x, z), z) end

function K.part(parent, size, cf, color, props)
	local p = Instance.new((props and props.class) or "Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = typeof(cf) == "Vector3" and CFrame.new(cf) or cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in props do if k ~= "class" then (p :: any)[k] = v end end
	end
	p.Parent = parent
	return p
end
function K.model(parent, name)
	local m = Instance.new("Model"); m.Name = name; m.Parent = parent; return m
end
local function ball(parent, pos, d, color, name)
	return K.part(parent, Vector3.new(d, d, d), pos, color, { Shape = Enum.PartType.Ball, Name = name or "Leaves" })
end
K.ball = ball
local function cyl(parent, a, b, d, color, name)
	local len = (b - a).Magnitude
	return K.part(parent, Vector3.new(len, d, d), CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0), color, { Shape = Enum.PartType.Cylinder, Name = name or "Trunk" })
end
K.cyl = cyl

local LEAF = { Color3.fromRGB(64, 160, 80), Color3.fromRGB(80, 178, 86), Color3.fromRGB(52, 140, 72), Color3.fromRGB(96, 190, 96) }
function K.tree(parent, x, z, s, kind)
	s = s or (0.85 + RNG:NextNumber() * 0.5)
	local base = K.g(x, z)
	local m = K.model(parent, "Tree")
	local h = 7 * s
	cyl(m, base - Vector3.new(0, 1, 0), base + Vector3.new(0, h, 0), 1.9 * s, Color3.fromRGB(122, 82, 52))
	local c = LEAF[RNG:NextInteger(1, #LEAF)]
	if kind == "pine" then
		for i = 0, 2 do
			local w = (9 - i * 2.6) * s
			K.part(m, Vector3.new(w, 4.5 * s, w), CFrame.new(base + Vector3.new(0, h - 1 + i * 3.4 * s, 0)) * CFrame.Angles(0, RNG:NextNumber() * 6, 0), c:Lerp(Color3.new(0, 0.25, 0.15), 0.25), { Name = "Leaves", Shape = Enum.PartType.Block, class = "Part" })
		end
	else
		local top = base + Vector3.new(0, h + 2.5 * s, 0)
		ball(m, top, 10 * s, c)
		for i = 1, 3 do
			local a = i * 2.1 + RNG:NextNumber()
			ball(m, top + Vector3.new(math.cos(a) * 3.6 * s, -1.2 * s + RNG:NextNumber() * 1.5 * s, math.sin(a) * 3.6 * s), (6.5 + RNG:NextNumber() * 1.5) * s, c:Lerp(Color3.new(1, 1, 0.6), 0.08 + RNG:NextNumber() * 0.08))
		end
		ball(m, top + Vector3.new(0, 4 * s, 0), 6 * s, c:Lerp(Color3.new(1, 1, 0.7), 0.15))
	end
	return m
end

function K.bush(parent, x, z, s, color)
	s = s or 1
	local b = K.g(x, z)
	local m = K.model(parent, "Bush")
	color = color or Color3.fromRGB(70, 165, 80)
	ball(m, b + Vector3.new(0, 1.2 * s, 0), 3.6 * s, color, "Leaf")
	ball(m, b + Vector3.new(1.4 * s, 0.9 * s, 0.4 * s), 2.8 * s, color:Lerp(Color3.new(1, 1, 0.6), 0.1), "Leaf")
	ball(m, b + Vector3.new(-1.3 * s, 0.9 * s, -0.3 * s), 2.8 * s, color:Lerp(Color3.new(0, 0.2, 0), 0.15), "Leaf")
	if RNG:NextNumber() < 0.5 then
		for i = 1, 3 do
			ball(m, b + Vector3.new(RNG:NextNumber(-1.5, 1.5) * s, 2.4 * s, RNG:NextNumber(-1.2, 1.2) * s), 0.6, ({ Color3.fromRGB(255, 90, 110), Color3.fromRGB(255, 220, 80), Color3.fromRGB(255, 255, 255) })[RNG:NextInteger(1, 3)], "Berry")
		end
	end
	return m
end

local FLOW = { Color3.fromRGB(255, 90, 120), Color3.fromRGB(255, 214, 70), Color3.fromRGB(255, 255, 255), Color3.fromRGB(170, 120, 255), Color3.fromRGB(255, 150, 60) }
function K.flowers(parent, cx, cz, r, n)
	local m = K.model(parent, "Flowers")
	for i = 1, n do
		local a, d = RNG:NextNumber() * 6.28, math.sqrt(RNG:NextNumber()) * r
		local p = K.g(cx + math.cos(a) * d, cz + math.sin(a) * d)
		K.part(m, Vector3.new(0.2, 0.8, 0.2), p + Vector3.new(0, 0.4, 0), Color3.fromRGB(50, 140, 60), { Name = "Stem", CanCollide = false })
		ball(m, p + Vector3.new(0, 0.9, 0), 0.7, FLOW[RNG:NextInteger(1, #FLOW)], "Bloom").CanCollide = false
	end
	return m
end

function K.rock(parent, x, z, s)
	s = s or 1
	local b = K.g(x, z)
	local m = K.model(parent, "Rock")
	local c = Color3.fromRGB(150, 146, 162)
	K.part(m, Vector3.new(4, 2.6, 3.4) * s, CFrame.new(b + Vector3.new(0, 0.9 * s, 0)) * CFrame.Angles(0.2, RNG:NextNumber() * 6, 0.15), c, { Name = "Stone" })
	K.part(m, Vector3.new(2.4, 1.6, 2.2) * s, CFrame.new(b + Vector3.new(1.8 * s, 0.6 * s, 1 * s)) * CFrame.Angles(0.3, RNG:NextNumber() * 6, 0.2), c:Lerp(Color3.new(1, 1, 1), 0.15), { Name = "Stone" })
	return m
end

-- path from a list of XZ points (Vector2), width w
function K.path(parent, pts, w, color)
	local m = K.model(parent, "Path")
	color = color or Color3.fromRGB(226, 196, 140)
	local edge = color:Lerp(Color3.new(0.45, 0.35, 0.2), 0.25)
	for i = 1, #pts do
		local a = K.g(pts[i].X, pts[i].Y)
		K.part(m, Vector3.new(0.6, w, w), CFrame.new(a + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.rad(90)), color, { Shape = Enum.PartType.Cylinder, Name = "Path" })
		if i < #pts then
			local b = K.g(pts[i + 1].X, pts[i + 1].Y)
			local len = (Vector2.new(b.X, b.Z) - Vector2.new(a.X, a.Z)).Magnitude
			local cf = CFrame.lookAt((a + b) / 2 + Vector3.new(0, 0.05, 0), b + Vector3.new(0, 0.05, 0))
			K.part(m, Vector3.new(w, 0.6, len), cf, color, { Name = "Path" })
			K.part(m, Vector3.new(w + 1.2, 0.4, len), cf * CFrame.new(0, -0.15, 0), edge, { Name = "PathEdge" })
		end
	end
	return m
end

function K.fence(parent, a2, b2)
	local m = K.model(parent, "Fence")
	local len = (b2 - a2).Magnitude
	local n = math.max(1, math.floor(len / 5))
	local post, rail = Color3.fromRGB(150, 100, 60), Color3.fromRGB(196, 142, 90)
	local prev
	for i = 0, n do
		local p2 = a2:Lerp(b2, i / n)
		local g = K.g(p2.X, p2.Y)
		K.part(m, Vector3.new(0.9, 3.4, 0.9), g + Vector3.new(0, 1.5, 0), post, { Name = "Post" })
		K.part(m, Vector3.new(1.1, 0.35, 1.1), g + Vector3.new(0, 3.3, 0), rail, { Name = "Cap" })
		if prev then
			for _, hy in { 1.2, 2.5 } do
				local A, B = prev + Vector3.new(0, hy, 0), g + Vector3.new(0, hy, 0)
				K.part(m, Vector3.new(0.35, 0.5, (B - A).Magnitude), CFrame.lookAt((A + B) / 2, B), rail, { Name = "Rail" })
			end
		end
		prev = g
	end
	return m
end

-- tall grass patch + invisible encounter zone part
function K.grass(parent, cx, cz, sx, sz, zoneId)
	local m = K.model(parent, "TallGrass")
	local g = K.g(cx, cz)
	K.part(m, Vector3.new(sx, 0.3, sz), g + Vector3.new(0, 0.1, 0), Color3.fromRGB(40, 128, 52), { Name = "Base", CanCollide = false })
	local cols = { Color3.fromRGB(62, 170, 70), Color3.fromRGB(80, 190, 76), Color3.fromRGB(50, 150, 62), Color3.fromRGB(96, 200, 84) }
	for x = -sx / 2 + 0.9, sx / 2 - 0.9, 1.7 do
		for z = -sz / 2 + 0.9, sz / 2 - 0.9, 1.7 do
			local px, pz = cx + x + RNG:NextNumber(-0.4, 0.4), cz + z + RNG:NextNumber(-0.4, 0.4)
			local h = RNG:NextNumber(2.6, 3.6)
			K.part(m, Vector3.new(1.6, h, 1.6), CFrame.new(px, g.Y + h / 2 - 0.2, pz) * CFrame.Angles(0, RNG:NextInteger(0, 3) * math.pi / 2, 0), cols[RNG:NextInteger(1, #cols)], { class = "CornerWedgePart", Name = "Blade", CanCollide = false, CastShadow = false })
		end
	end
	if zoneId then
		local z = K.part(workspace.World.EncounterZones, Vector3.new(sx, 12, sz), g + Vector3.new(0, 4, 0), Color3.new(1, 0, 0), { Name = "Zone_" .. zoneId, Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = true, CastShadow = false })
		z:SetAttribute("ZoneId", zoneId)
		z:SetAttribute("BuiltBy", parent.Name)
	end
	return m
end

function K.lamp(parent, x, z)
	local g = K.g(x, z)
	local m = K.model(parent, "Lamp")
	K.part(m, Vector3.new(0.6, 7, 0.6), g + Vector3.new(0, 3.5, 0), Color3.fromRGB(60, 60, 70), { Name = "Pole" })
	local head = K.part(m, Vector3.new(1.6, 1.6, 1.6), g + Vector3.new(0, 7.4, 0), Color3.fromRGB(255, 236, 170), { Name = "Light", Material = Enum.Material.Neon })
	K.part(m, Vector3.new(2.2, 0.4, 2.2), g + Vector3.new(0, 8.4, 0), Color3.fromRGB(60, 60, 70), { Name = "Cap" })
	local l = Instance.new("PointLight"); l.Range = 14; l.Brightness = 0.8; l.Color = Color3.fromRGB(255, 220, 160); l.Parent = head
	return m
end

function K.bench(parent, x, z, yaw)
	local g = K.g(x, z)
	local m = K.model(parent, "Bench")
	local cf = CFrame.new(g) * CFrame.Angles(0, yaw or 0, 0)
	local wood = Color3.fromRGB(190, 130, 80)
	K.part(m, Vector3.new(5, 0.4, 1.6), cf * CFrame.new(0, 1.5, 0), wood, { Name = "Seat" })
	K.part(m, Vector3.new(5, 1.4, 0.3), cf * CFrame.new(0, 2.5, 0.75), wood, { Name = "Back" })
	for _, sx in { -2, 2 } do K.part(m, Vector3.new(0.4, 1.4, 1.4), cf * CFrame.new(sx, 0.7, 0), Color3.fromRGB(70, 70, 80), { Name = "Leg" }) end
	return m
end

function K.sign(parent, x, z, yaw, text)
	local g = K.g(x, z)
	local m = K.model(parent, "Sign")
	local cf = CFrame.new(g) * CFrame.Angles(0, yaw or 0, 0)
	for _, sx in { -2.4, 2.4 } do K.part(m, Vector3.new(0.6, 4.5, 0.6), cf * CFrame.new(sx, 2.2, 0), Color3.fromRGB(150, 100, 60), { Name = "Post" }) end
	local b = K.part(m, Vector3.new(6.4, 2.8, 0.4), cf * CFrame.new(0, 3.6, 0), Color3.fromRGB(210, 160, 100), { Name = "Board" })
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local sg = Instance.new("SurfaceGui"); sg.Face = face; sg.PixelsPerStud = 40; sg.Parent = b
		local t = Instance.new("TextLabel"); t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = 1; t.Text = text; t.TextScaled = true
		t.Font = Enum.Font.FredokaOne; t.TextColor3 = Color3.fromRGB(90, 50, 20); t.Parent = sg
	end
	return m
end

-- cartoon house. cf = ground CFrame facing the door direction (-Z of cf is the front)
function K.house(parent, cf, w, d, wall, roof, opts)
	opts = opts or {}
	local m = K.model(parent, opts.name or "House")
	local h = opts.h or 9
	local trim = Color3.fromRGB(255, 250, 240)
	K.part(m, Vector3.new(w + 1, 1, d + 1), cf * CFrame.new(0, 0.3, 0), Color3.fromRGB(150, 140, 135), { Name = "Foundation" })
	K.part(m, Vector3.new(w, h, d), cf * CFrame.new(0, 0.8 + h / 2, 0), wall, { Name = "Wall" })
	-- corner trims
	for _, sx in { -1, 1 } do for _, sz in { -1, 1 } do
		K.part(m, Vector3.new(0.8, h, 0.8), cf * CFrame.new(sx * w / 2, 0.8 + h / 2, sz * d / 2), trim, { Name = "Trim" })
	end end
	-- gable roof (two wedges along X)
	local rh = opts.rh or 5
	local ov = 1.4
	local top = 0.8 + h
	K.part(m, Vector3.new(d + ov * 2, rh, w / 2 + ov), cf * CFrame.new(-(w / 4 + ov / 2), top + rh / 2, 0) * CFrame.Angles(0, math.rad(90), 0), roof, { class = "WedgePart", Name = "Roof" })
	K.part(m, Vector3.new(d + ov * 2, rh, w / 2 + ov), cf * CFrame.new((w / 4 + ov / 2), top + rh / 2, 0) * CFrame.Angles(0, math.rad(-90), 0), roof, { class = "WedgePart", Name = "Roof" })
	K.part(m, Vector3.new(0.8, 0.8, d + ov * 2 + 0.2), cf * CFrame.new(0, top + rh, 0), roof:Lerp(Color3.new(0, 0, 0), 0.25), { Name = "Ridge" })
	-- gable fill (front/back triangles)
	for _, sz in { -1, 1 } do
		K.part(m, Vector3.new(0.6, rh, w / 2), cf * CFrame.new(-w / 4, top + rh / 2, sz * d / 2) * CFrame.Angles(0, math.rad(90), 0), wall:Lerp(Color3.new(1, 1, 1), 0.2), { class = "WedgePart", Name = "Gable" })
		K.part(m, Vector3.new(0.6, rh, w / 2), cf * CFrame.new(w / 4, top + rh / 2, sz * d / 2) * CFrame.Angles(0, math.rad(-90), 0), wall:Lerp(Color3.new(1, 1, 1), 0.2), { class = "WedgePart", Name = "Gable" })
	end
	-- door + step + awning
	local fz = -d / 2
	K.part(m, Vector3.new(3.6, 6, 0.4), cf * CFrame.new(0, 0.8 + 3, fz - 0.15), Color3.fromRGB(140, 90, 55), { Name = "Door" })
	K.part(m, Vector3.new(4.4, 0.5, 0.5), cf * CFrame.new(0, 0.8 + 6.2, fz - 0.2), trim, { Name = "DoorTrim" })
	K.ball(m, cf * CFrame.new(1.1, 0.8 + 3, fz - 0.45).Position, 0.45, Color3.fromRGB(255, 210, 80), "Knob")
	K.part(m, Vector3.new(5.5, 0.5, 2.4), cf * CFrame.new(0, 0.3, fz - 1.4), Color3.fromRGB(190, 180, 170), { Name = "Step" })
	K.part(m, Vector3.new(6, 0.4, 2.4), cf * CFrame.new(0, 0.8 + 7.2, fz - 1.1) * CFrame.Angles(math.rad(-15), 0, 0), roof, { Name = "Awning" })
	-- windows (front + sides)
	local function win(lcf)
		K.part(m, Vector3.new(3, 3, 0.3), lcf, Color3.fromRGB(150, 215, 255), { Name = "Window", Material = Enum.Material.SmoothPlastic })
		K.part(m, Vector3.new(3.6, 0.4, 0.5), lcf * CFrame.new(0, 1.6, 0), trim, { Name = "Frame" })
		K.part(m, Vector3.new(3.6, 0.4, 0.5), lcf * CFrame.new(0, -1.6, 0), trim, { Name = "Frame" })
		K.part(m, Vector3.new(0.3, 3, 0.45), lcf, trim, { Name = "Frame" })
		K.part(m, Vector3.new(3.4, 0.7, 0.9), lcf * CFrame.new(0, -2.1, -0.3), Color3.fromRGB(150, 100, 60), { Name = "FlowerBox" })
		for i = -1, 1 do K.ball(m, (lcf * CFrame.new(i * 1.1, -1.6, -0.4)).Position, 0.8, FLOW[RNG:NextInteger(1, #FLOW)], "Bloom") end
	end
	if w >= 12 then
		for _, sx in { -1, 1 } do win(cf * CFrame.new(sx * (w / 2 - 3), 0.8 + 5, fz - 0.2)) end
	end
	for _, sx in { -1, 1 } do
		win(cf * CFrame.new(sx * (w / 2 + 0.05), 0.8 + 5, 0) * CFrame.Angles(0, sx * math.rad(-90), 0) * CFrame.new(0, 0, -0.15))
	end
	-- chimney
	K.part(m, Vector3.new(2, 4.5, 2), cf * CFrame.new(w / 4, top + rh * 0.6, d / 4), Color3.fromRGB(200, 120, 100), { Name = "Chimney" })
	K.part(m, Vector3.new(2.5, 0.5, 2.5), cf * CFrame.new(w / 4, top + rh * 0.6 + 2.4, d / 4), Color3.fromRGB(120, 110, 110), { Name = "ChimneyCap" })
	return m
end

return K
