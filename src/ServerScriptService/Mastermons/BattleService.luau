-- Server-authoritative turn-based battles (wild, trainer, boss) in a floating 3D arena.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = ReplicatedStorage.Mastermons
local GameConfig = require(M.Data.GameConfig)
local Characters = require(M.Data.Characters)
local Moves = require(M.Data.Moves)
local TypeChart = require(M.Data.TypeChart)
local World = require(M.Data.World)
local BattleMath = require(M.Shared.BattleMath)
local Net = require(M.Shared.Net)

local DataService = require(script.Parent.DataService)
local RigFactory = require(script.Parent.RigFactory)
local Weapons = require(script.Parent.Weapons)
local MoveLearn = require(script.Parent.MoveLearn)

local CFG = GameConfig.Battle
local BattleService = {}
BattleService.Active = {} :: { [Player]: any }
BattleService.onEnd = nil :: ((Player, any, string) -> ())?
BattleService.onRecruit = nil :: ((Player, string) -> ())?

local battlesFolder = workspace:FindFirstChild("Battles") or Instance.new("Folder")
battlesFolder.Name = "Battles"
battlesFolder.Parent = workspace

local slots: { [number]: boolean } = {}
local nextId = 0

---------------------------------------------------------------------------
-- Combatants
---------------------------------------------------------------------------
local function makeCombatant(charId: string, level: number, member: any?)
	local c = Characters.List[charId]
	local st = BattleMath.stats(charId, level)
	local hp = st.hp
	if member and member.hp ~= nil then
		hp = math.clamp(member.hp, 0, st.hp)
	end
	return {
		id = charId, name = c.name, level = level, types = c.types, ability = c.ability,
		stats = st, maxHp = st.hp, hp = hp, stages = { atk = 0, def = 0, spd = 0 },
		energy = CFG.EnergyStart,
		moves = member and Characters.knownMoves(member) or Characters.movesAtLevel(charId, level), member = member, participated = false,
	}
end

local function view(c: any)
	if not c then
		return nil
	end
	local moves = {}
	for _, mid in c.moves do
		local mv = Moves[mid]
		table.insert(moves, { id = mid, name = mv.name, type = mv.type, power = mv.power, energy = mv.energy, accuracy = mv.accuracy })
	end
	return {
		id = c.id, name = c.name, level = c.level, types = c.types, hp = c.hp, maxHp = c.maxHp, energy = c.energy,
		moves = moves, ability = c.ability,
		stages = c.stages, formName = (c.formTurns or 0) > 0 and c.form and c.form.name or nil, formTurns = c.formTurns or 0,
	}
end

local function active(b: any, side: number)
	local s = b.sides[side]
	return s and s.team[s.active] or nil
end

-- Double battles (b.duo): side 1 = you, 3 = your partner, 2 and 4 = the two foes.
local function teamOf(side: number): number
	return (side == 1 or side == 3) and 1 or 2
end
local function isFoeSide(side: number): boolean
	return side == 2 or side == 4
end
local function frozen(b: any, side: number): boolean
	return b.timeStop ~= nil and teamOf(b.timeStop.side) == teamOf(side)
end
local function sideAlive(b: any, side: number): boolean
	local c = active(b, side)
	return c ~= nil and c.hp > 0
end

local function snapshot(b: any)
	local team = {}
	for i, c in b.sides[1].team do
		table.insert(team, { index = i, id = c.id, name = c.name, level = c.level, hp = c.hp, maxHp = c.maxHp, types = c.types, active = (i == b.sides[1].active) })
	end
	local enemyLeft = 0
	for _, c in b.sides[2].team do
		if c.hp > 0 then
			enemyLeft += 1
		end
	end
	local p = DataService.get(b.player)
	local enemy2Left = 0
	if b.sides[4] then
		for _, c in b.sides[4].team do
			if c.hp > 0 then
				enemy2Left += 1
			end
		end
	end
	return {
		kind = b.kind, mustSwitch = b.mustSwitch, me = view(active(b, 1)), foe = view(active(b, 2)), team = team,
		enemyCount = #b.sides[2].team, enemyLeft = enemyLeft,
		duo = b.duo and true or nil, ally = b.duo and view(active(b, 3)) or nil, foe2 = b.duo and view(active(b, 4)) or nil,
		allyName = b.duo and b.duo.allyName or nil, foe2Name = b.duo and b.duo.foe2Name or nil, foeName = b.duo and b.duo.foeName or nil,
		enemy2Count = b.sides[4] and #b.sides[4].team or 0, enemy2Left = enemy2Left,
		items = { Potion = p.items.Potion or 0, RecruitScroll = p.items.RecruitScroll or 0 },
		folder = b.folderName, origin = b.origin,
	}
end

---------------------------------------------------------------------------
-- Arena & rigs
---------------------------------------------------------------------------
local function part(props: any, parent: Instance)
	local p = Instance.new(props.Shape and "Part" or "Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

local function buildArena(b: any)
	-- Prebuilt themed arenas live in ServerStorage.ArenaTemplates (forest / island / cavern / boss).
	local templates = game:GetService("ServerStorage"):FindFirstChild("ArenaTemplates")
	-- an encounter zone can borrow another arena (e.g. echo_cave -> cavern)
	local enc = b.zone and World.Encounters[b.zone]
	local bossNpc = b.kind == "boss" and b.npcId and World.NPCs[b.npcId]
	local key = (b.kind == "boss" and (bossNpc and bossNpc.arena or "boss")) or (enc and enc.arena) or b.zone or "forest"
	local template = templates and (templates:FindFirstChild(key) or templates:FindFirstChild("forest"))
	if template then
		local m = template:Clone()
		m.Name = b.folderName
		m:PivotTo(CFrame.new(b.origin))
		m.Parent = battlesFolder
		b.arena = m
		return
	end
	local model = Instance.new("Model")
	model.Name = b.folderName
	local o = b.origin
	local boss = b.kind == "boss"
	local theme = boss and { ground = Color3.fromRGB(40, 32, 48), mat = Enum.Material.Basalt, ring = Color3.fromRGB(200, 30, 70), rock = Color3.fromRGB(30, 26, 36) }
		or (b.zone == "island" and { ground = Color3.fromRGB(236, 214, 160), mat = Enum.Material.Sand, ring = Color3.fromRGB(80, 200, 255), rock = Color3.fromRGB(120, 110, 100) })
		or (b.zone == "cavern" and { ground = Color3.fromRGB(70, 62, 80), mat = Enum.Material.Slate, ring = Color3.fromRGB(160, 80, 255), rock = Color3.fromRGB(50, 46, 58) })
		or { ground = Color3.fromRGB(96, 168, 72), mat = Enum.Material.Grass, ring = Color3.fromRGB(255, 255, 255), rock = Color3.fromRGB(110, 104, 96) }
	part({ Name = "Ground", Shape = Enum.PartType.Cylinder, Size = Vector3.new(4, 110, 110), CFrame = CFrame.new(o - Vector3.new(0, 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = theme.ground, Material = theme.mat }, model)
	part({ Name = "Base", Shape = Enum.PartType.Cylinder, Size = Vector3.new(30, 96, 96), CFrame = CFrame.new(o - Vector3.new(0, 19, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = theme.rock, Material = Enum.Material.Rock }, model)
	-- battle circle markings
	for _, z in { 14, -14 } do
		part({ Name = "Pad", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 13, 13), CFrame = CFrame.new(o + Vector3.new(0, 0.05, z)) * CFrame.Angles(0, 0, math.rad(90)), Color = theme.ring, Material = Enum.Material.Neon, Transparency = 0.55, CanCollide = false }, model)
	end
	part({ Name = "MidLine", Size = Vector3.new(60, 0.2, 0.6), CFrame = CFrame.new(o + Vector3.new(0, 0.05, 0)), Color = theme.ring, Material = Enum.Material.Neon, Transparency = 0.6, CanCollide = false }, model)
	-- surrounding rocks / pillars
	local rng = Random.new(b.id)
	for i = 1, 14 do
		local a = (i / 14) * math.pi * 2
		local r = rng:NextNumber(46, 54)
		local h = rng:NextNumber(4, boss and 22 or 12)
		part({ Name = "Rock", Size = Vector3.new(rng:NextNumber(5, 9), h, rng:NextNumber(5, 9)), CFrame = CFrame.new(o + Vector3.new(math.cos(a) * r, h / 2 - 1, math.sin(a) * r)) * CFrame.Angles(0, rng:NextNumber(0, 6), rng:NextNumber(-0.15, 0.15)), Color = theme.rock, Material = Enum.Material.Rock }, model)
	end
	if boss then
		local light = Instance.new("PointLight")
		light.Color = theme.ring
		light.Range = 60
		light.Brightness = 2
		light.Parent = model:FindFirstChild("MidLine")
	end
	model.Parent = battlesFolder
	b.arena = model
end

local function sideCFrame(b: any, side: number): CFrame
	local o = b.origin
	if b.duo then
		local x = (side == 1 or side == 4) and -7 or 7
		local z = teamOf(side) == 1 and 14 or -14
		return CFrame.lookAt(o + Vector3.new(x, 0, z), o + Vector3.new(x, 0, -z * 8))
	end
	if side == 1 then
		return CFrame.lookAt(o + Vector3.new(0, 0, 14), o + Vector3.new(0, 0, -100))
	end
	return CFrame.lookAt(o + Vector3.new(0, 0, -14), o + Vector3.new(0, 0, 100))
end

local function addAura(rig: Model, color: Color3)
	local root = rig:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Aura"
	pe.Texture = "rbxasset://textures/particles/fire_main.dds"
	pe.Color = ColorSequence.new(color)
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 0.5) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.6, 1)
	pe.Rate = 45
	pe.Speed = NumberRange.new(4, 8)
	pe.SpreadAngle = Vector2.new(20, 20)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Parent = root
	local hl = Instance.new("Highlight")
	hl.FillColor = color
	hl.FillTransparency = 0.75
	hl.OutlineColor = color
	hl.OutlineTransparency = 0.2
	hl.Parent = rig
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 16
	light.Brightness = 3
	light.Parent = root
end

local function spawnRig(b: any, side: number)
	local c = active(b, side)
	local old = b.arena:FindFirstChild("Side" .. side)
	if old then
		-- keep the old model briefly so the client can finish faint/swap effects on it
		old.Name = "Old" .. side
		game:GetService("Debris"):AddItem(old, 8)
	end
	local data = Characters.List[c.id]
	local model = data.model
	local key = c.id
	if (c.formTurns or 0) > 0 and c.form and c.form.look then
		model = table.clone(model)
		for k, v in c.form.look do
			if k == "accReplace" then
				local acc = {}
				for _, a in model.acc or {} do
					local swap = v[a.id]
					table.insert(acc, swap and { id = swap, type = a.type, layered = a.layered } or a)
				end
				model.acc = acc
			elseif k == "acc" then
				local acc = table.clone(model.acc or {})
				for _, a in v do
					table.insert(acc, a)
				end
				model.acc = acc
			elseif k == "accSet" then
				model.acc = v -- replaces every accessory (full body changes)
			else
				model[k] = v
			end
		end
		key = c.id .. "_F"
	end
	local rig = RigFactory.build(key, model, c.name)
	if not rig then
		return
	end
	rig.Name = "Side" .. side
	rig:SetAttribute("DisplayName", c.name)
	RigFactory.place(rig, sideCFrame(b, side))
	if (c.formTurns or 0) > 0 and c.form then
		addAura(rig, c.form.color)
	end
	if model.noFace then
		-- the face accessory already has eyes; hide the default face decal under it
		local head = rig:FindFirstChild("Head")
		local decal = head and head:FindFirstChildOfClass("Decal")
		if decal then
			decal:Destroy()
		end
	end
	-- weapons (Weapons module): model.weapons, plus the old swords = 3 shorthand (Jin)
	local weaponList = model.weapons
	if model.swords then
		weaponList = { { kind = "katana", hand = "R" }, { kind = "katana", hand = "L" }, { kind = "katana", hand = "mouth" } }
	end
	if weaponList then
		Weapons.attach(rig, weaponList)
	end
	if model.steam then
		-- body steam (e.g. Riku, Gear Second)
		local root = rig:FindFirstChild("HumanoidRootPart")
		if root then
			local pe = Instance.new("ParticleEmitter")
			pe.Name = "Steam"
			pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
			pe.Color = ColorSequence.new(Color3.fromRGB(255, 235, 235))
			pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 3) })
			pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
			pe.Lifetime = NumberRange.new(0.8, 1.4)
			pe.Rate = 14
			pe.Speed = NumberRange.new(2, 4)
			pe.SpreadAngle = Vector2.new(25, 25)
			pe.EmissionDirection = Enum.NormalId.Top
			pe.Parent = root
		end
	end
	rig.Parent = b.arena
	-- a boss that is an Animon itself (npc.selfId) leaves the trainer spot when he steps in to fight
	local npc = side == 2 and b.npcId and World.NPCs[b.npcId]
	if npc and npc.selfId == c.id then
		local waiting = b.arena:FindFirstChild("Trainer2")
		if waiting then
			game:GetService("Debris"):AddItem(waiting, 1.5)
		end
	end
end

local function spawnTrainers(b: any)
	-- the player's own avatar stands behind their character
	local char = b.player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		local ok, desc = pcall(function()
			return hum:GetAppliedDescription()
		end)
		if ok and desc then
			local rig = RigFactory.fromDescription(desc, b.player.DisplayName)
			if rig then
				rig.Name = "Trainer1"
				RigFactory.place(rig, CFrame.lookAt(b.origin + Vector3.new(-9, 0, 24), b.origin + Vector3.new(0, 0, -20)))
				rig.Parent = b.arena
			end
		end
	end
	if b.npcId then
		local npc = World.NPCs[b.npcId]
		local rig = RigFactory.build("npc_" .. b.npcId, npc.model, npc.name)
		if rig then
			rig.Name = "Trainer2"
			RigFactory.place(rig, CFrame.lookAt(b.origin + Vector3.new(b.duo and 9 or -7, 0, -27), b.origin + Vector3.new(0, 0, 20)))
			rig.Parent = b.arena
		end
	end
	if b.duo then
		for side, id in { [3] = b.duo.allyNpc, [4] = b.duo.npcId2 } do
			local npc = id and World.NPCs[id]
			local rig = npc and RigFactory.build("npc_" .. id, npc.model, npc.name)
			if rig then
				rig.Name = "Trainer" .. side
				local pos = side == 3 and Vector3.new(9, 0, 24) or Vector3.new(-9, 0, -27)
				RigFactory.place(rig, CFrame.lookAt(b.origin + pos, b.origin + Vector3.new(0, 0, side == 3 and -20 or 20)))
				rig.Parent = b.arena
			end
		end
	end
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function send(b: any, kind: string, payload: any)
	Net.event("Battle"):FireClient(b.player, kind, payload)
end

local function firstAlive(team: { any }, except: number?): number?
	for i, c in team do
		if c.hp > 0 and i ~= except then
			return i
		end
	end
	return nil
end

local function applyStages(c: any, changes: any, ev: { any }, side: number)
	for stat, delta in changes do
		local before = c.stages[stat] or 0
		c.stages[stat] = math.clamp(before + delta, -6, 6)
		local label = ({ atk = "Attack", def = "Defense", spd = "Speed" })[stat] or stat
		if c.stages[stat] == before then
			table.insert(ev, { t = "msg", text = c.name .. "'s " .. label .. " won't go any " .. (delta > 0 and "higher" or "lower") .. "!" })
		else
			table.insert(ev, { t = "stat", side = side, stat = stat, delta = delta, text = c.name .. "'s " .. label .. (delta > 0 and " rose!" or " fell!") })
		end
	end
end

local function doMove(b: any, side: number, moveId: string, ev: { any }, tside: number?)
	local a = active(b, side)
	local dside = tside or (side == 1 and 2 or 1)
	local d = active(b, dside)
	if not d then
		return
	end
	local mv = Moves[moveId]
	if not mv or a.hp <= 0 then
		return
	end
	if a.energy < mv.energy then
		mv = Moves.tackle
	end
	a.energy -= mv.energy
	a.participated = true
	if mv.timeStop then
		-- Time Stop: once per battle; the whole other side is frozen while the user keeps acting
		a.formsUsed = a.formsUsed or {}
		if a.formsUsed[moveId] then
			table.insert(ev, { t = "msg", text = a.name .. " can only use " .. mv.name .. " once per battle!" })
			return
		end
		a.formsUsed[moveId] = true
		b.timeStop = { side = dside, turns = mv.timeStop.turns, fresh = true, user = a, after = mv.timeStop.after }
		table.insert(ev, { t = "timestop", side = side, frozen = dside, color = mv.timeStop.color, energy = a.energy,
			text = a.name .. " used " .. mv.name .. "! Time has stopped for " .. mv.timeStop.turns .. " turns!" })
		return
	end
	if mv.field then
		-- arena ability (e.g. Calm Water): once per battle, lasts until the battle ends, affects both sides
		a.formsUsed = a.formsUsed or {}
		if a.formsUsed[moveId] then
			table.insert(ev, { t = "msg", text = a.name .. " can only use " .. mv.name .. " once per battle!" })
			return
		end
		a.formsUsed[moveId] = true
		if b.field and b.field.name == mv.field.name then
			table.insert(ev, { t = "msg", text = "The arena is already " .. mv.field.name .. "!" })
			return
		end
		b.field = mv.field
		table.insert(ev, { t = "field", side = side, name = mv.field.name, color = mv.field.color, ftype = mv.field.type, energy = a.energy,
			text = a.name .. " used " .. mv.name .. "! The arena became still water. " .. mv.field.type .. " moves now deal double damage!" })
		return
	end
	if mv.form then
		-- temporary mode (e.g. Godspeed): once per battle
		a.formsUsed = a.formsUsed or {}
		if a.formsUsed[moveId] then
			table.insert(ev, { t = "msg", text = a.name .. " can only use " .. mv.name .. " once per battle!" })
			return
		end
		a.formsUsed[moveId] = true
		a.form = mv.form
		a.formTurns = mv.form.turns
		a.formFresh = true -- the activation turn doesn't count
		local cost = math.min(a.hp - 1, math.floor(a.hp * (mv.form.hpCost or 0)))
		if cost > 0 then
			a.hp -= cost
			table.insert(ev, { t = "hp", side = side, hp = a.hp, maxHp = a.maxHp, text = a.name .. " pushed past their limits! (-" .. cost .. " HP)" })
		end
		spawnRig(b, side)
		table.insert(ev, { t = "transform", side = side, name = mv.form.name .. " (" .. a.formTurns .. ")", color = mv.form.color, anim = mv.form.anim,
			text = a.name .. " entered " .. mv.form.name .. " mode!" .. (mv.form.alwaysFirst and (" Nothing can outrun them for " .. a.formTurns .. " turns!") or (" Power surges for " .. a.formTurns .. " turns!")), energy = a.energy })
		return
	end
	local e: any = { t = "move", side = side, tside = dside, move = mv.id, name = mv.name, type = mv.type, vfx = mv.vfx, color = TypeChart.color(mv.type), attacker = a.name, energy = a.energy }
	if mv.power > 0 then
		if b.rng:NextInteger(1, 100) > mv.accuracy then
			e.miss = true
			table.insert(ev, e)
			return
		end
		local dmg, eff, crit = BattleMath.damage(a, d, mv, b.rng)
		if b.field and b.field.type == mv.type and dmg > 0 then
			dmg = math.floor(dmg * (b.field.mult or 1))
			e.field = b.field.name
		end
		dmg = math.min(dmg, d.hp)
		d.hp -= dmg
		e.dmg, e.eff, e.crit, e.targetHp, e.targetMax = dmg, eff, crit, d.hp, d.maxHp
		table.insert(ev, e)
		if mv.effect and mv.effect.drain and dmg > 0 then
			local heal = math.min(a.maxHp - a.hp, math.floor(dmg * mv.effect.drain))
			if heal > 0 then
				a.hp += heal
				table.insert(ev, { t = "hp", side = side, hp = a.hp, maxHp = a.maxHp, text = a.name .. " drained energy!" })
			end
		end
	else
		table.insert(ev, e)
	end
	if mv.effect then
		if mv.effect.self then
			applyStages(a, mv.effect.self, ev, side)
		end
		if mv.effect.target and d.hp > 0 then
			applyStages(d, mv.effect.target, ev, dside)
		end
		if mv.effect.heal then
			local heal = math.min(a.maxHp - a.hp, math.floor(a.maxHp * mv.effect.heal))
			a.hp += heal
			table.insert(ev, { t = "hp", side = side, hp = a.hp, maxHp = a.maxHp, text = a.name .. " recovered HP!" })
		end
	end
	-- Rage (passive): at half HP the character snaps into its angry mode for the rest of the battle
	local rc = Characters.List[d.id]
	if d.ability == "Rage" and rc and rc.rage and not d.raged and d.hp > 0 and d.hp <= d.maxHp / 2 then
		d.raged = true
		d.form = { name = rc.rage.name, mult = rc.rage.mult, color = rc.rage.color, look = rc.rage.look, permanent = true }
		d.formTurns = 99
		spawnRig(b, dside)
		table.insert(ev, { t = "transform", side = dside, name = rc.rage.name, color = rc.rage.color, energy = d.energy,
			text = rc.rage.text or (d.name .. " is furious! " .. rc.rage.name .. " activated!") })
	end
	if d.hp <= 0 then
		table.insert(ev, { t = "faint", side = dside, text = (isFoeSide(dside) and (b.kind == "wild" and "The wild " or "Foe ") or (dside == 3 and b.duo and (b.duo.allyName .. "'s ") or "")) .. d.name .. " was defeated!" })
	end
end

local function aiChoose(b: any, side: number?, tside: number?)
	local me, foe = active(b, side or 2), active(b, tside or 1)
	local best, bestScore = "tackle", -1
	for _, mid in me.moves do
		local mv = Moves[mid]
		if mv.energy <= me.energy then
			local score
			if mv.timeStop then
				score = ((me.formsUsed and me.formsUsed[mid]) or b.timeStop) and -10 or 95
			elseif mv.field then
				local used = me.formsUsed and me.formsUsed[mid]
				score = (used or b.field) and -10 or (table.find(me.types, mv.field.type) and 90 or 10)
			elseif mv.form then
				-- power-up ability: once per battle, only worth it while healthy and not already active
				local used = me.formsUsed and me.formsUsed[mid]
				score = (used or (me.formTurns or 0) > 0 or me.hp < me.maxHp * 0.6) and -10 or 70
			elseif mv.power > 0 then
				score = mv.power * TypeChart.multiplier(mv.type, foe.types) * (table.find(me.types, mv.type) and 1.5 or 1)
			else
				score = 35
				if mv.effect and mv.effect.heal and me.hp > me.maxHp * 0.6 then
					score = 5
				end
				if mv.effect and mv.effect.self and (me.stages.atk >= 2 or me.stages.def >= 2) then
					score = 5
				end
			end
			score *= b.rng:NextNumber(0.75, 1.25)
			if b.gentle and score > 0 then
				-- a rookie trainer (the first rival fight): any usable move, no type-advantage hunting
				score = b.rng:NextNumber(1, 100)
			end
			if score > bestScore then
				best, bestScore = mid, score
			end
		end
	end
	return { kind = "move", move = best }
end

local function priority(b: any, side: number, action: any): number
	local c = active(b, side)
	if c and (c.formTurns or 0) > 0 and c.form and c.form.alwaysFirst then
		return 10
	end
	local mv = Moves[action.move]
	return (mv and mv.effect and mv.effect.priority) or 0
end

---------------------------------------------------------------------------
-- XP / level ups / evolution
---------------------------------------------------------------------------
local function grantXp(b: any, defeated: any, ev: { any })
	local mult = b.kind == "wild" and 1 or CFG.TrainerXpMult
	local gain = math.floor(CFG.XpBase * defeated.level / 5 * mult)
	for _, c in b.sides[1].team do
		if c.member and c.hp > 0 then
			local amount = c.participated and gain or math.floor(gain / 2)
			local m = c.member
			m.xp += amount
			table.insert(ev, { t = "msg", text = c.name .. " gained " .. amount .. " XP!", xp = true })
			while m.level < 100 and m.xp >= BattleMath.xpForLevel(m.level + 1) do
				MoveLearn.lock(m)
				local before = BattleMath.stats(m.id, m.level)
				m.level += 1
				local st = BattleMath.stats(m.id, m.level)
				local ratio = c.hp / c.maxHp
				c.level, c.stats, c.maxHp = m.level, st, st.hp
				c.hp = math.max(1, math.floor(st.hp * ratio))
				local index = table.find(b.sides[1].team, c)
				table.insert(ev, { t = "levelup", text = c.name .. " grew to level " .. m.level .. "!", side = 1, index = index, xp = true, important = true,
					id = m.id, level = m.level, before = before, after = st })
				-- new moves: learned at once with a free slot, otherwise the player picks one to forget (or gives up)
				for _, r in MoveLearn.levelUp(b.player, m, m.level - 1) do
					if r.prompt then
						table.insert(ev, { t = "learnmove", prompt = r.prompt, index = index })
					else
						table.insert(ev, { t = "msg", text = r.text, xp = true, important = true })
					end
				end
				c.moves = table.clone(m.moves)
			end
		end
	end
end

local function evolveParty(player: Player): { any }
	local p = DataService.get(player)
	local out = {}
	for _, m in p.party do
		local c = Characters.List[m.id]
		if c.evolvesTo and m.level >= c.evolvesTo.level then
			local from = c.name
			local fromId = m.id
			m.id = c.evolvesTo.id
			p.dex.owned[m.id] = true
			p.dex.seen[m.id] = true
			-- the evolved form may know moves this member doesn't: learned or offered (prompts)
			local learned, prompts = {}, {}
			for _, r in MoveLearn.evolved(player, m) do
				if r.prompt then
					table.insert(prompts, r.prompt)
				else
					table.insert(learned, r.text)
				end
			end
			table.insert(out, { from = from, to = Characters.List[m.id].name, id = m.id, learned = learned, prompts = prompts, fromId = fromId })
		end
	end
	return out
end
BattleService.evolveParty = evolveParty

-- the player swapped a move: the fighter on the field uses the new set right away
MoveLearn.onChanged = function(player: Player, m: any)
	local b = BattleService.Active[player]
	if b and not b.done then
		for _, c in b.sides[1].team do
			if c.member == m then
				c.moves = Characters.knownMoves(m)
			end
		end
	end
	DataService.push(player)
end

---------------------------------------------------------------------------
-- Ending
---------------------------------------------------------------------------
local function finish(b: any, result: string, ev: { any })
	b.done = true
	local player = b.player
	local p = DataService.get(player)
	-- write hp back
	for _, c in b.sides[1].team do
		if c.member then
			c.member.hp = (c.hp >= c.maxHp) and nil or c.hp
		end
	end
	local evolutions = {}
	if result == "win" then
		evolutions = evolveParty(player)
		if b.npcId then
			p.beaten[b.npcId] = true
		end
		if b.duo and b.duo.npcId2 then
			p.beaten[b.duo.npcId2] = true
		end
	elseif result == "lose" then
		DataService.healAll(player)
	end
	table.insert(ev, { t = "end", result = result, evolutions = evolutions,
		winLines = (result == "win" and b.npcId) and World.NPCs[b.npcId].winLines or nil, npcName = b.npcId and World.NPCs[b.npcId].name or nil })
	send(b, "update", { events = ev, state = snapshot(b) })

	-- keep the arena until the client has finished playing the last turn's effects
	task.delay(20, function()
		if b.arena then
			b.arena:Destroy()
		end
		slots[b.slot] = nil
	end)
	BattleService.Active[player] = nil
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = false
		if result == "lose" and not b.story then
			-- back to the last Healing House used (or the nearest one), standing at the healer's counter
			local markers = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("NPCMarkers")
			local best, bestD = nil, math.huge
			local last = p.flags and p.flags.lastHealer
			if markers then
				for _, npc in World.NPCs do
					local m = npc.role == "healer" and npc.marker and markers:FindFirstChild(npc.marker) :: BasePart?
					if m then
						local d = (m.Position - root.Position).Magnitude
						if npc.marker == last then
							d = -1
						end
						if d < bestD then
							best, bestD = m, d
						end
					end
				end
			end
			if best then
				local front = best.Position + best.CFrame.LookVector * 6 + Vector3.new(0, 3, 0)
				char:PivotTo(CFrame.lookAt(front, Vector3.new(best.Position.X, front.Y, best.Position.Z)))
			end
		end
	end
	player:SetAttribute("InBattle", false)
	player:SetAttribute("LastBattle", os.clock())
	if BattleService.onEnd then
		BattleService.onEnd(player, b, result)
	end
	DataService.push(player)
end

---------------------------------------------------------------------------
-- Turn resolution
---------------------------------------------------------------------------
local function endOfTurn(b: any, ev: { any })
	local ts = b.timeStop
	if ts then
		if ts.fresh then
			ts.fresh = nil -- the turn it was used doesn't count
		else
			ts.turns -= 1
			if ts.turns <= 0 then
				b.timeStop = nil
				local u = ts.user
				if u then
					u.debuff = u.debuff or {}
					for stat, m in ts.after or {} do
						u.debuff[stat] = (u.debuff[stat] or 1) * m
					end
				end
				table.insert(ev, { t = "timeresume", side = ts.side, text = "Time moves again! " .. (u and (u.name .. " is worn out: -50% Speed and -25% Defense.") or "") })
			else
				table.insert(ev, { t = "msg", text = "Time is still stopped... (" .. ts.turns .. " more turn" .. (ts.turns > 1 and "s" or "") .. ")" })
			end
		end
	end
	for side = 1, (b.duo and 4 or 2) do
		local c = active(b, side)
		if c and c.formFresh then
			c.formFresh = nil
		elseif c and c.hp > 0 and (c.formTurns or 0) > 0 and not (c.form and c.form.permanent) then
			c.formTurns -= 1
			if c.formTurns <= 0 then
				spawnRig(b, side)
				table.insert(ev, { t = "transform", side = side, revert = true, name = "", color = Color3.new(1, 1, 1), text = c.name .. "'s " .. c.form.name .. " wore off.", energy = c.energy })
			end
		end
		if c and c.hp > 0 then
			c.energy = math.min(CFG.EnergyMax, c.energy + CFG.EnergyPerTurn)
			if c.ability == "Regenerator" and c.hp < c.maxHp then
				c.hp = math.min(c.maxHp, c.hp + math.max(1, math.floor(c.maxHp / 16)))
				table.insert(ev, { t = "hp", side = side, hp = c.hp, maxHp = c.maxHp, text = c.name .. " regenerated a little HP." })
			end
		end
	end
end

-- returns true if the battle ended
local function checkFaints(b: any, ev: { any }): boolean
	local foe = active(b, 2)
	if foe.hp <= 0 and not foe.xpGiven then
		foe.xpGiven = true
		grantXp(b, foe, ev)
		local nextIdx = firstAlive(b.sides[2].team)
		if nextIdx then
			b.sides[2].active = nextIdx
			spawnRig(b, 2)
			local n = active(b, 2)
			local npc = b.npcId and World.NPCs[b.npcId]
			local stepsIn = npc and npc.selfId == n.id and npc.stepInText
			table.insert(ev, { t = "switch", side = 2, text = stepsIn or (b.npcId and World.NPCs[b.npcId].name or "Foe") .. " sent out " .. n.name .. "!" })
		else
			finish(b, "win", ev)
			return true
		end
	end
	local me = active(b, 1)
	if me.hp <= 0 then
		if firstAlive(b.sides[1].team) then
			b.mustSwitch = true
		else
			table.insert(ev, { t = "msg", text = b.story and "Your whole team was defeated..." or "Your whole team was defeated... You rush back to the Healing House." })
			finish(b, "lose", ev)
			return true
		end
	end
	return false
end

-- Double battle faints: each foe trainer sends their next Animon; the partner fights until their team is out.
local function duoTrainerName(b: any, side: number): string
	local id = side == 2 and b.npcId or (side == 4 and b.duo.npcId2) or (side == 3 and b.duo.allyNpc)
	return id and World.NPCs[id] and World.NPCs[id].name or "Foe"
end

local function checkFaintsDuo(b: any, ev: { any }): boolean
	for _, fs in { 2, 4 } do
		local foe = active(b, fs)
		if foe and foe.hp <= 0 and not foe.xpGiven then
			foe.xpGiven = true
			grantXp(b, foe, ev)
			local nextIdx = firstAlive(b.sides[fs].team)
			if nextIdx then
				b.sides[fs].active = nextIdx
				spawnRig(b, fs)
				table.insert(ev, { t = "switch", side = fs, text = duoTrainerName(b, fs) .. " sent out " .. active(b, fs).name .. "!" })
			end
		end
	end
	if not sideAlive(b, 2) and not sideAlive(b, 4) then
		finish(b, "win", ev)
		return true
	end
	local ally = active(b, 3)
	if ally and ally.hp <= 0 and not ally.outHandled then
		ally.outHandled = true
		local nextIdx = firstAlive(b.sides[3].team)
		if nextIdx then
			b.sides[3].active = nextIdx
			spawnRig(b, 3)
			table.insert(ev, { t = "switch", side = 3, text = b.duo.allyName .. " sent out " .. active(b, 3).name .. "!" })
		else
			table.insert(ev, { t = "msg", text = b.duo.allyName .. " has no Animons left! It's all up to you!" })
		end
	end
	local me = active(b, 1)
	if me.hp <= 0 then
		if firstAlive(b.sides[1].team) then
			b.mustSwitch = true
		else
			table.insert(ev, { t = "msg", text = b.story and "Your whole team was defeated..." or "Your whole team was defeated... You rush back to the Healing House." })
			finish(b, "lose", ev)
			return true
		end
	end
	return false
end

local function otherTarget(b: any, side: number, wanted: number?): number?
	local opts = teamOf(side) == 1 and { 2, 4 } or { 1, 3 }
	if wanted and table.find(opts, wanted) and sideAlive(b, wanted) then
		return wanted
	end
	for _, s in opts do
		if sideAlive(b, s) then
			return s
		end
	end
	return nil
end

local function duoTurn(b: any, action: any, playerFirstAction: boolean?, ev: { any })
	local actors = {}
	if not playerFirstAction then
		table.insert(actors, { side = 1, act = action, t = otherTarget(b, 1, tonumber(action.target)) })
	end
	if sideAlive(b, 3) then
		-- partner goes after the weaker foe
		local t, best = nil, math.huge
		for _, s in { 2, 4 } do
			local c = active(b, s)
			if c and c.hp > 0 and c.hp / c.maxHp < best then
				t, best = s, c.hp / c.maxHp
			end
		end
		if t then
			table.insert(actors, { side = 3, act = aiChoose(b, 3, t), t = t })
		end
	end
	for _, s in { 2, 4 } do
		if sideAlive(b, s) then
			local t = (b.rng:NextNumber() < 0.6) and otherTarget(b, s, 1) or otherTarget(b, s, 3)
			if t then
				table.insert(actors, { side = s, act = aiChoose(b, s, t), t = t })
			end
		end
	end
	for _, a in actors do
		local c = active(b, a.side)
		a.pri = priority(b, a.side, a.act)
		local spd = BattleMath.effective(c, "spd")
		if c.ability == "Swift" then
			spd *= 1.1
		end
		a.spd = spd + b.rng:NextNumber() * 0.01
	end
	table.sort(actors, function(x, y)
		if x.pri ~= y.pri then
			return x.pri > y.pri
		end
		return x.spd > y.spd
	end)
	for _, a in actors do
		local c = active(b, a.side)
		if c and c.hp > 0 then
			local t = otherTarget(b, a.side, a.t)
			if t then
				if frozen(b, a.side) then
					table.insert(ev, { t = "msg", text = c.name .. " is frozen in stopped time and can't move!" })
				else
					doMove(b, a.side, a.act.move, ev, t)
				end
			end
		end
	end
	if checkFaintsDuo(b, ev) then
		return
	end
	endOfTurn(b, ev)
	b.turn += 1
	send(b, "update", { events = ev, state = snapshot(b) })
end

local function resolveTurn(b: any, action: any)
	local ev = {}
	local player = b.player
	local p = DataService.get(player)
	local me = active(b, 1)
	local foe = active(b, 2)

	-- forced switch after a faint: free action
	if b.mustSwitch then
		local idx = action.kind == "switch" and tonumber(action.index)
		local target = idx and b.sides[1].team[idx]
		if not target or target.hp <= 0 then
			return
		end
		b.sides[1].active = idx
		b.mustSwitch = false
		spawnRig(b, 1)
		table.insert(ev, { t = "switch", side = 1, text = "Go, " .. target.name .. "!" })
		send(b, "update", { events = ev, state = snapshot(b) })
		return
	end

	local playerFirstAction = nil -- non-move actions happen before the enemy acts
	if action.kind == "run" then
		if b.kind ~= "wild" then
			table.insert(ev, { t = "msg", text = "You can't run from this battle!" })
			send(b, "update", { events = ev, state = snapshot(b) })
			return
		end
		local chance = math.clamp(0.6 + 0.4 * (me.stats.spd / math.max(1, foe.stats.spd)) - 0.3, 0.5, 1)
		if b.rng:NextNumber() < chance then
			table.insert(ev, { t = "msg", text = "Got away safely!" })
			finish(b, "run", ev)
			return
		end
		table.insert(ev, { t = "msg", text = "Couldn't get away!" })
		playerFirstAction = true
	elseif action.kind == "switch" then
		local idx = tonumber(action.index)
		local target = idx and b.sides[1].team[idx]
		if not target or target.hp <= 0 or idx == b.sides[1].active then
			return
		end
		table.insert(ev, { t = "msg", text = me.name .. ", come back!" })
		b.sides[1].active = idx
		spawnRig(b, 1)
		table.insert(ev, { t = "switch", side = 1, text = "Go, " .. target.name .. "!" })
		playerFirstAction = true
	elseif action.kind == "item" then
		local item = action.item
		if item == "Potion" then
			if (p.items.Potion or 0) <= 0 or me.hp >= me.maxHp then
				return
			end
			p.items.Potion -= 1
			me.hp = math.min(me.maxHp, me.hp + math.ceil(me.maxHp * 0.5))
			table.insert(ev, { t = "hp", side = 1, hp = me.hp, maxHp = me.maxHp, heal = true, text = "You used a Potion on " .. me.name .. "!" })
			playerFirstAction = true
		elseif item == "RecruitScroll" then
			if b.kind ~= "wild" then
				table.insert(ev, { t = "msg", text = "You can't recruit another Master's character!" })
				send(b, "update", { events = ev, state = snapshot(b) })
				return
			end
			if (p.items.RecruitScroll or 0) <= 0 then
				return
			end
			p.items.RecruitScroll -= 1
			local rate = Characters.List[foe.id].catchRate
			local chance = math.clamp(rate * (1 - 0.7 * foe.hp / foe.maxHp) * 1.6, 0.02, 0.98)
			local success = b.rng:NextNumber() < chance
			local shakes = success and 3 or b.rng:NextInteger(0, 2)
			if success then
				local isNew = not (p.dex and p.dex.owned and p.dex.owned[foe.id])
				local where = DataService.addCharacter(player, foe.id, foe.level)
				local list = where == "party" and p.party or p.box
				list[#list].hp = foe.hp
				table.insert(ev, { t = "recruit", success = true, shakes = 3, id = foe.id, isNew = isNew, text = foe.name .. " joined your team!" .. (where == "box" and " (sent to your Box)" or "") })
				if BattleService.onRecruit then
					BattleService.onRecruit(player, foe.id)
				end
				finish(b, "recruited", ev)
				return
			end
			table.insert(ev, { t = "recruit", success = false, shakes = shakes, text = foe.name .. " refused to join!" })
			playerFirstAction = true
		else
			return
		end
	elseif action.kind == "move" then
		if not table.find(me.moves, action.move) then
			return
		end
		if (Moves[action.move].form or Moves[action.move].field or Moves[action.move].timeStop) and me.formsUsed and me.formsUsed[action.move] then
			table.insert(ev, { t = "msg", text = me.name .. " can only use " .. Moves[action.move].name .. " once per battle!" })
			send(b, "update", { events = ev, state = snapshot(b) })
			return
		end
		if Moves[action.move].energy > me.energy then
			table.insert(ev, { t = "msg", text = "Not enough energy!" })
			send(b, "update", { events = ev, state = snapshot(b) })
			return
		end
	else
		return
	end

	if b.duo then
		duoTurn(b, action, playerFirstAction, ev)
		return
	end
	local foeAction = aiChoose(b)
	if playerFirstAction then
		if b.timeStop and b.timeStop.side == 2 then
			table.insert(ev, { t = "msg", text = foe.name .. " is frozen in stopped time and can't move!" })
		else
			doMove(b, 2, foeAction.move, ev)
		end
	else
		local order
		local p1, p2 = priority(b, 1, action), priority(b, 2, foeAction)
		if p1 ~= p2 then
			order = p1 > p2 and { 1, 2 } or { 2, 1 }
		else
			local s1, s2 = BattleMath.effective(me, "spd"), BattleMath.effective(foe, "spd")
			if me.ability == "Swift" then
				s1 *= 1.1
			end
			if foe.ability == "Swift" then
				s2 *= 1.1
			end
			if s1 == s2 then
				order = b.rng:NextNumber() < 0.5 and { 1, 2 } or { 2, 1 }
			else
				order = s1 > s2 and { 1, 2 } or { 2, 1 }
			end
		end
		for _, side in order do
			local act = side == 1 and action or foeAction
			local c = active(b, side)
			if c.hp > 0 and active(b, side == 1 and 2 or 1).hp > 0 then
				if b.timeStop and b.timeStop.side == side then
					table.insert(ev, { t = "msg", text = c.name .. " is frozen in stopped time and can't move!" })
				else
					doMove(b, side, act.move, ev)
				end
			end
		end
	end

	if checkFaints(b, ev) then
		return
	end
	endOfTurn(b, ev)
	b.turn += 1
	send(b, "update", { events = ev, state = snapshot(b) })
end

---------------------------------------------------------------------------
-- Starting battles
---------------------------------------------------------------------------
-- opts: { kind = "wild"|"trainer"|"boss", enemies = {{id, level}}, npcId?, zone? }
function BattleService.start(player: Player, opts: any): boolean
	if BattleService.Active[player] or player:GetAttribute("InBattle") then
		return false
	end
	local p = DataService.get(player)
	if not p or #p.party == 0 then
		return false
	end
	local myTeam = {}
	for _, m in p.party do
		table.insert(myTeam, makeCombatant(m.id, m.level, m))
	end
	local lead = firstAlive(myTeam)
	if not lead then
		DataService.healAll(player)
		for _, c in myTeam do
			c.hp = c.maxHp
		end
		lead = 1
	end
	local foes = {}
	for _, e in opts.enemies do
		local fc = makeCombatant(e.id, e.level, nil)
		if e.moves then
			fc.moves = table.clone(e.moves) -- fixed moveset (e.g. a gym trainer showing an ability early)
		end
		table.insert(foes, fc)
		p.dex.seen[e.id] = true
	end

	local duo = nil
	if opts.duo then
		local d = opts.duo
		local allyTeam, foes2 = {}, {}
		for _, e in d.allyTeam do
			local c = makeCombatant(e.id, e.level, nil)
			if e.moves then
				c.moves = table.clone(e.moves)
			end
			table.insert(allyTeam, c)
		end
		for _, e in d.enemies2 do
			local c = makeCombatant(e.id, e.level, nil)
			if e.moves then
				c.moves = table.clone(e.moves)
			end
			table.insert(foes2, c)
			p.dex.seen[e.id] = true
		end
		duo = { allyNpc = d.allyNpc, allyName = d.allyName or (d.allyNpc and World.NPCs[d.allyNpc].name) or "Partner", npcId2 = d.npcId2,
			foeName = opts.npcId and World.NPCs[opts.npcId].name, foe2Name = d.npcId2 and World.NPCs[d.npcId2].name, allyTeam = allyTeam, foes2 = foes2 }
	end

	local slot = 1
	while slots[slot] do
		slot += 1
	end
	slots[slot] = true
	nextId += 1
	local b = {
		id = nextId, slot = slot, player = player, kind = opts.kind, npcId = opts.npcId, zone = opts.zone, story = opts.story,
		-- wild Animons (and the first rival) pick any usable move, like wild monsters in the classics
		gentle = opts.gentle or opts.kind == "wild",
		sides = { { team = myTeam, active = lead }, { team = foes, active = 1 } },
		origin = CFG.ArenaOrigin + Vector3.new(slot * CFG.ArenaSpacing, 0, 0),
		mustSwitch = false, rng = Random.new(), turn = 0, done = false, busy = false,
	}
	b.folderName = "Battle_" .. b.id
	if duo then
		b.duo = duo
		b.sides[3] = { team = duo.allyTeam, active = 1 }
		b.sides[4] = { team = duo.foes2, active = 1 }
	end
	BattleService.Active[player] = b
	player:SetAttribute("InBattle", true)

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
	end

	send(b, "intro", { kind = b.kind, npcName = b.npcId and World.NPCs[b.npcId].name or nil, foeName = foes[1].name })
	buildArena(b)
	spawnRig(b, 1)
	spawnRig(b, 2)
	if b.duo then
		spawnRig(b, 3)
		spawnRig(b, 4)
	end
	spawnTrainers(b)
	task.wait(0.4) -- let the arena replicate

	local opener
	if b.kind == "wild" then
		opener = (opts.zone == "grove" and "A legendary " or "A wild ") .. foes[1].name .. " appeared!"
	elseif b.duo then
		opener = b.duo.foeName .. " and " .. b.duo.foe2Name .. " want to battle! They send out " .. foes[1].name .. " and " .. b.duo.foes2[1].name .. "!"
	elseif b.kind == "boss" then
		opener = World.NPCs[b.npcId].opener or World.NPCs[b.npcId].name .. " blocks your path! He sends out " .. foes[1].name .. "!"
	else
		opener = World.NPCs[b.npcId].name .. " wants to battle! They send out " .. foes[1].name .. "!"
	end
	send(b, "start", { state = snapshot(b), text = opener, myLead = myTeam[lead].name, allyLead = b.duo and b.duo.allyTeam[1].name or nil, allyName = b.duo and b.duo.allyName or nil })
	return true
end

Net.event("BattleAction").OnServerEvent:Connect(function(player, action)
	local b = BattleService.Active[player]
	if not b or b.done or b.busy or typeof(action) ~= "table" then
		return
	end
	b.busy = true
	local ok, err = pcall(resolveTurn, b, action)
	b.busy = false
	if not ok then
		warn("[Mastermons] Battle error:", err)
		send(b, "update", { events = { { t = "msg", text = "Something went wrong. Try another action." } }, state = snapshot(b) })
	end
end)

Players.PlayerRemoving:Connect(function(player)
	local b = BattleService.Active[player]
	if b then
		for _, c in b.sides[1].team do
			if c.member then
				c.member.hp = (c.hp >= c.maxHp) and nil or c.hp
			end
		end
		if b.arena then
			b.arena:Destroy()
		end
		slots[b.slot] = nil
		BattleService.Active[player] = nil
	end
end)

return BattleService
