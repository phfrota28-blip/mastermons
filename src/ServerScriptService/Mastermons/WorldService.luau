-- NPCs, dialog, quests, tall-grass encounters and secrets.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local M = ReplicatedStorage.Mastermons
local GameConfig = require(M.Data.GameConfig)
local Characters = require(M.Data.Characters)
local World = require(M.Data.World)
local Net = require(M.Shared.Net)

local DataService = require(script.Parent.DataService)
local RigFactory = require(script.Parent.RigFactory)
local BattleService = require(script.Parent.BattleService)
local MoveLearn = require(script.Parent.MoveLearn)

local WorldService = {}

---------------------------------------------------------------------------
-- Notifications & dialog
---------------------------------------------------------------------------
function WorldService.notify(player: Player, text: string, color: Color3?)
	Net.event("Notify"):FireClient(player, text, color)
end

local pending: { [Player]: { id: string, thread: thread } } = {}

-- Shows lines (and optional choices) to the player. Yields until they close it; returns chosen index (0 = none).
function WorldService.dialog(player: Player, speaker: string, lines: { string }, choices: { string }?): number
	if pending[player] then
		return 0
	end
	local id = HttpService:GenerateGUID(false)
	pending[player] = { id = id, thread = coroutine.running() }
	player:SetAttribute("InDialog", true)
	Net.event("Dialog"):FireClient(player, { id = id, speaker = speaker, lines = lines, choices = choices })
	local timeout = task.delay(180, function()
		local pd = pending[player]
		if pd and pd.id == id then
			pending[player] = nil
			task.spawn(pd.thread, 0)
		end
	end)
	local choice = coroutine.yield()
	task.cancel(timeout)
	player:SetAttribute("InDialog", false)
	return choice
end

Net.event("DialogChoice").OnServerEvent:Connect(function(player, id, choice)
	local pd = pending[player]
	if pd and pd.id == id then
		pending[player] = nil
		task.spawn(pd.thread, typeof(choice) == "number" and math.floor(choice) or 0)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	pending[player] = nil
end)

---------------------------------------------------------------------------
-- Quests
---------------------------------------------------------------------------
local function giveRewards(player: Player, reward: any)
	local parts = {}
	if reward.items then
		DataService.addItems(player, reward.items)
		for k, v in reward.items do
			table.insert(parts, v .. "x " .. World.Items[k].name)
		end
	end
	if reward.character then
		local where = DataService.addCharacter(player, reward.character.id, reward.character.level)
		table.insert(parts, Characters.List[reward.character.id].name .. (where == "box" and " (in Box)" or ""))
	end
	return table.concat(parts, ", ")
end

function WorldService.questEvent(player: Player, evType: string, data: any?)
	local p = DataService.get(player)
	if not p then
		return
	end
	local q = World.Quests[p.quest.index]
	if not q or q.goal.type ~= evType then
		return
	end
	local g = q.goal
	data = data or {}
	if g.zone and data.zone ~= g.zone then
		return
	end
	if g.npc and data.npc ~= g.npc then
		return
	end
	p.quest.progress += 1
	if p.quest.progress >= (g.count or 1) then
		p.quest.done[q.id] = true
		local rewardText = q.reward and giveRewards(player, q.reward) or ""
		p.quest.index += 1
		p.quest.progress = 0
		WorldService.notify(player, "Quest complete: " .. q.title .. (rewardText ~= "" and ("  Reward: " .. rewardText) or ""), Color3.fromRGB(255, 214, 80))
		local nq = World.Quests[p.quest.index]
		if nq then
			task.delay(2.5, function()
				WorldService.notify(player, "New quest: " .. nq.title, Color3.fromRGB(120, 220, 255))
			end)
		end
	end
	DataService.push(player)
end

---------------------------------------------------------------------------
-- NPC interactions
---------------------------------------------------------------------------
local function hasStarter(player: Player): boolean
	local p = DataService.get(player)
	return p and #p.party + #p.box > 0
end

local busy: { [Player]: boolean } = {}
local handlers = {}

handlers.quest = function(player: Player, id: string, npc: any)
	local p = DataService.get(player)
	if not hasStarter(player) then
		local lines = table.clone(npc.lines)
		table.insert(lines, "Professor Kiri's lab is at the south end of the village.")
		table.insert(lines, "He will give you your first partner. Hurry along!")
		WorldService.dialog(player, npc.name, lines)
		return
	end
	local q = World.Quests[p.quest.index]
	if q then
		WorldService.dialog(player, npc.name, { "Your current task: " .. q.title .. ".", q.desc })
	else
		WorldService.dialog(player, npc.name, { "You have done all I could ask, Master. The Rift holds many more worlds... soon." })
	end
end

-- the healing machine scene on the client: each partner's HP refills from what it was
local function healScene(player: Player)
	local p = DataService.get(player)
	local Math = require(M.Shared.BattleMath)
	local team = {}
	for _, m in p.party do
		local max = Math.stats(m.id, m.level).hp
		table.insert(team, { id = m.id, level = m.level, frac = math.clamp((m.hp or max) / max, 0, 1) })
	end
	Net.event("HealFx"):FireClient(player, team)
	task.wait(1.9 + 0.28 * #team)
end

handlers.healer = function(player: Player, id: string, npc: any)
	local p = DataService.get(player)
	healScene(player)
	DataService.healAll(player)
	-- remember this Healing House: losing a battle sends you back here
	p.flags = p.flags or {}
	p.flags.lastHealer = npc.marker
	-- unlocks this Healing House as a Fast Travel spot (Map button)
	p.flags.healers = p.flags.healers or {}
	p.flags.healers[id] = true
	local lines = table.clone(npc.lines)
	if p.quest.done.wild_grass and (p.items.RecruitScroll or 0) < 3 then
		p.items.RecruitScroll = 3
		table.insert(lines, "I've also restocked your Aniballs. Good luck!")
	end
	DataService.push(player)
	WorldService.dialog(player, npc.name, lines)
end

handlers.stylist = function(player: Player, id: string, npc: any)
	local pick = WorldService.dialog(player, npc.name, npc.lines, { "Change my look", "Maybe later" })
	if pick == 1 then
		player:SetAttribute("Customizing", true)
		Net.event("OpenCustomize"):FireClient(player)
	end
end

local function battleNpc(kind: string)
	return function(player: Player, id: string, npc: any)
		local p = DataService.get(player)
		if not hasStarter(player) then
			WorldService.dialog(player, npc.name, { "You have no partners yet. Visit Professor Kiri's lab at the south end of the village." })
			return
		end
		if p.beaten[id] then
			local pick = WorldService.dialog(player, npc.name, npc.beatenLines or { "Good battle." }, { "Rematch!", "Goodbye" })
			if pick ~= 1 then
				return
			end
		else
			local pick = WorldService.dialog(player, npc.name, npc.lines, { "Battle!", "Not yet" })
			if pick ~= 1 then
				return
			end
		end
		BattleService.start(player, { kind = kind, enemies = npc.team, npcId = id, zone = kind == "boss" and "cavern" or npc.arena })
	end
end
handlers.trainer = battleNpc("trainer")
handlers.boss = battleNpc("boss")

-- Gym Leader: must beat the gym's trainers first (npc.requires); winning gives npc.badge
local leaderBattle = battleNpc("trainer")
handlers.leader = function(player: Player, id: string, npc: any)
	local p = DataService.get(player)
	for _, req in npc.requires or {} do
		if not p.beaten[req] then
			WorldService.dialog(player, npc.name, npc.lockedLines or { "Beat my gym trainers first!" })
			return
		end
	end
	leaderBattle(player, id, npc)
end

handlers.talk = function(player: Player, id: string, npc: any)
	WorldService.dialog(player, npc.name, npc.lines)
	WorldService.questEvent(player, "talk", { npc = id })
end

local function interact(player: Player, id: string)
	if busy[player] or player:GetAttribute("InBattle") or player:GetAttribute("Customizing") then
		return
	end
	local npc = World.NPCs[id]
	local h = npc and handlers[npc.role]
	if not h then
		return
	end
	busy[player] = true
	local ok, err = pcall(h, player, id, npc)
	busy[player] = nil
	if not ok then
		warn("[Mastermons] NPC error:", err)
	end
end

local function nameTag(adornee: BasePart, text: string, sub: string?, color: Color3?)
	local bb = Instance.new("BillboardGui")
	bb.Name = "NameTag"
	bb.Size = UDim2.fromOffset(200, 50)
	bb.StudsOffset = Vector3.new(0, 4.2, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 90
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 0.6)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = text
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.3
	t.Parent = bb
	if sub then
		local s = t:Clone()
		s.Text = sub
		s.Position = UDim2.fromScale(0, 0.6)
		s.Size = UDim2.fromScale(1, 0.4)
		s.TextColor3 = Color3.fromRGB(255, 230, 120)
		s.Parent = bb
	end
	bb.Parent = adornee
end

local ROLE_TAG = { professor = "! Professor", rival = "Rival", quest = "! Quest", healer = "+ Heal", stylist = "Customize", trainer = "Trainer", boss = "BOSS", leader = "Gym Leader" }
local ROLE_ACTION = { mom = "Talk", professor = "Talk", rival = "Talk", quest = "Talk", healer = "Heal team", stylist = "Customize", trainer = "Challenge", boss = "Challenge", talk = "Talk", leader = "Challenge" }

-- Route trainers with npc.sight: if a player steps into the line in front of them, they walk up and battle.
local sightNpcs: { [string]: any } = {}
local WALK_ANIM = "rbxassetid://913402848"

local function exclaim(rig: Model)
	local head = rig:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(60, 60)
	bb.StudsOffset = Vector3.new(0, 3.2, 0)
	bb.AlwaysOnTop = true
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = "!"
	t.TextColor3 = Color3.fromRGB(255, 70, 70)
	t.TextStrokeTransparency = 0
	t.Parent = bb
	bb.Parent = head
	task.delay(1.4, function()
		bb:Destroy()
	end)
end

local function walkRig(rig: Model, goal: CFrame, speed: number)
	local hum = rig:FindFirstChildOfClass("Humanoid")
	local track
	if hum then
		pcall(function()
			local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
			local a = Instance.new("Animation")
			a.AnimationId = WALK_ANIM
			track = animator:LoadAnimation(a)
			track:Play()
		end)
	end
	local start = rig:GetPivot()
	local dist = (goal.Position - start.Position).Magnitude
	local t, dur = 0, math.max(0.2, dist / speed)
	while t < dur and rig.Parent do
		t += task.wait()
		rig:PivotTo(start:Lerp(goal, math.min(1, t / dur)))
	end
	if track then
		track:Stop(0.2)
	end
end


local function spotted(player: Player, id: string, s: any)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	s.active = true
	busy[player] = true
	root.Anchored = true
	local ok, err = pcall(function()
		exclaim(s.rig)
		task.wait(0.9)
		local from = s.rig:GetPivot()
		local flat = Vector3.new(root.Position.X, from.Y, root.Position.Z) - from.Position
		if flat.Magnitude > 0.1 then
			local dir = flat.Unit
			local stop = math.max(0, flat.Magnitude - 4)
			walkRig(s.rig, CFrame.lookAt(from.Position, from.Position + dir) + dir * stop, 14)
			local npcPos = s.rig:GetPivot().Position
			root.CFrame = CFrame.lookAt(root.Position, Vector3.new(npcPos.X, root.Position.Y, npcPos.Z))
		end
		WorldService.dialog(player, s.npc.name, s.npc.lines)
	end)
	root.Anchored = false
	busy[player] = nil
	if not ok then
		warn("[Mastermons] trainer sight error:", err)
	else
		BattleService.start(player, { kind = "trainer", enemies = s.npc.team, npcId = id, zone = s.npc.arena })
	end
	-- walk back home once the battle is over
	task.spawn(function()
		task.wait(1)
		while player.Parent and player:GetAttribute("InBattle") do
			task.wait(0.5)
		end
		task.wait(1.5)
		walkRig(s.rig, CFrame.lookAt(s.rig:GetPivot().Position, s.home.Position) , 10)
		s.rig:PivotTo(s.home)
		s.active = nil
	end)
end

---------------------------------------------------------------------------
-- Story: Mom -> Professor Kiri's lab -> pick a starter -> rival battle
---------------------------------------------------------------------------
local MOM_INTRO = {
	"Good morning, sweetie! Did you sleep well?",
	"Professor Kiri came by earlier. He said today is the big day!",
	"His lab is at the south end of the village, past the hedges. Hurry, he's waiting for you!",
}

function WorldService.storyIntro(player: Player)
	local p = DataService.get(player)
	if not p or p.flags.metMom or hasStarter(player) then
		return
	end
	local t = os.clock()
	while player.Parent and (player:GetAttribute("Customizing") or player:GetAttribute("InDialog") or not player.Character) and os.clock() - t < 300 do
		task.wait(0.5)
	end
	if not player.Parent or p.flags.metMom then
		return
	end
	p.flags.metMom = true
	DataService.push(player)
	WorldService.dialog(player, World.NPCs.mom.name, MOM_INTRO)
	WorldService.notify(player, "Go to Professor Kiri's lab at the south end of the village!", Color3.fromRGB(120, 220, 255))
end

handlers.mom = function(player: Player, id: string, npc: any)
	local p = DataService.get(player)
	if not p.flags.metMom and not hasStarter(player) then
		p.flags.metMom = true
		WorldService.dialog(player, npc.name, MOM_INTRO)
		return
	end
	if not hasStarter(player) then
		WorldService.dialog(player, npc.name, { "The lab is at the south end of the village. Professor Kiri is waiting!" })
		return
	end
	healScene(player)
	DataService.healAll(player)
	DataService.push(player)
	local lines = table.clone(npc.lines)
	table.insert(lines, 1, "Oh, your team looks tired! Let me take care of them... There, all better!")
	WorldService.dialog(player, npc.name, lines)
end

local scenePlaying: { [Player]: boolean } = {}

local function npcRig(id: string): Model?
	local folder = workspace:FindFirstChild("NPCs")
	return folder and folder:FindFirstChild(id) :: Model?
end

function WorldService.rivalScene(player: Player, starterId: string?)
	local p = DataService.get(player)
	if not p or p.flags.rival1 or scenePlaying[player] or not hasStarter(player) then
		return
	end
	scenePlaying[player] = true
	local kai = World.NPCs.rival_kai
	local prof = World.NPCs.prof_kiri
	starterId = starterId or (p.party[1] and p.party[1].id)
	local counter = World.RivalCounter[starterId] or "rensuke"
	local cname = Characters.List[counter].name
	local rig = npcRig("rival_kai")
	local home = rig and rig:GetPivot()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local ok, err = pcall(function()
		busy[player] = true
		if root then
			root.Anchored = true
		end
		if rig then
			exclaim(rig)
		end
		task.wait(0.8)
		WorldService.dialog(player, kai.name, { "Hey! No fair, Gramps! I want a partner too!" })
		WorldService.dialog(player, prof.name, { "Patience, Kai! You may take one of the other two." })
		if rig and root then
			local from = rig:GetPivot()
			local flat = Vector3.new(root.Position.X, from.Y, root.Position.Z) - from.Position
			if flat.Magnitude > 5 then
				local dir = flat.Unit
				walkRig(rig, CFrame.lookAt(from.Position, from.Position + dir) + dir * (flat.Magnitude - 4.5), 12)
			end
			local npcPos = rig:GetPivot().Position
			root.CFrame = CFrame.lookAt(root.Position, Vector3.new(npcPos.X, root.Position.Y, npcPos.Z))
		end
		WorldService.dialog(player, kai.name, {
			"Then I'll take " .. cname .. "!",
			"Heh. My " .. cname .. " has the type advantage over yours.",
			"Come on, let's see who picked better. Battle me!",
		})
	end)
	if root then
		root.Anchored = false
	end
	busy[player] = nil
	if not ok then
		warn("[Mastermons] rival scene error:", err)
		scenePlaying[player] = nil
		return
	end
	DataService.healAll(player)
	local started = BattleService.start(player, { kind = "trainer", enemies = { { id = counter, level = World.StarterLevel } }, npcId = "rival_kai", story = true, gentle = true })
	if started then
		task.wait(1)
		while player.Parent and player:GetAttribute("InBattle") do
			task.wait(0.5)
		end
		task.wait(3.5)
		if player.Parent then
			local won = p.beaten.rival_kai
			if not won then
				WorldService.dialog(player, kai.name, { "Ha! Told you I picked the better one!", "Go heal up, then try to keep up with me!" })
			end
			DataService.healAll(player)
			WorldService.dialog(player, prof.name, {
				"What a battle! Let me heal your team.",
				"Wild Animons live in the tall grass on Route 1, through the north gate.",
				"Weaken one in battle and throw an Aniball to invite it to your team. Good luck, young Master!",
			})
			WorldService.dialog(player, kai.name, { "I'm heading to Route 1 first. Smell ya later!" })
			p.flags.rival1 = true
			WorldService.questEvent(player, "rival_battle")
			DataService.push(player)
		end
	end
	if rig and home then
		walkRig(rig, CFrame.lookAt(rig:GetPivot().Position, home.Position), 10)
		rig:PivotTo(home)
	end
	scenePlaying[player] = nil
end

handlers.professor = function(player: Player, id: string, npc: any)
	local p = DataService.get(player)
	if not hasStarter(player) then
		local lines = table.clone(npc.lines)
		table.insert(lines, "On the table are three Aniballs. Each one holds a hero from another world.")
		table.insert(lines, "Walk up to them, take a look, and choose the partner who will begin this journey with you!")
		WorldService.dialog(player, npc.name, lines)
		return
	end
	if not p.flags.rival1 then
		WorldService.dialog(player, npc.name, { "Kai has been itching to battle you. Go on, show him what you've got!" })
		task.spawn(WorldService.rivalScene, player)
		return
	end
	DataService.healAll(player)
	DataService.push(player)
	local q = World.Quests[p.quest.index]
	WorldService.dialog(player, npc.name, { "Your team is fully healed. Come back anytime!", q and ("Your current task: " .. q.title .. ". " .. q.desc) or "You've grown into a fine Master!" })
end

handlers.rival = function(player: Player, id: string, npc: any)
	local p = DataService.get(player)
	if not hasStarter(player) then
		WorldService.dialog(player, npc.name, npc.lines)
		return
	end
	if not p.flags.rival1 then
		task.spawn(WorldService.rivalScene, player)
		return
	end
	WorldService.dialog(player, npc.name, npc.beatenLines)
end

---------------------------------------------------------------------------
-- Story: Team Rift tries to steal Kai's Animons in Ember Town (after the Tide Badge).
-- flags.riftRaid: nil = not yet, 1 = grunts beaten (Kai wants a 1v1), 2 = done.
---------------------------------------------------------------------------
local riftCooldown: { [Player]: number } = {}

local function baseStarter(p: any): string
	for _, list in { p.party, p.box } do
		for _, mem in list do
			for _, sid in World.Starters do
				local evo = Characters.List[sid].evolvesTo
				if mem.id == sid or (evo and mem.id == evo.id) then
					return sid
				end
			end
		end
	end
	return "riku"
end

local function sceneRig(id: string, cf: CFrame): Model?
	local npc = World.NPCs[id]
	local rig = npc and RigFactory.build("npc_" .. id, npc.model, npc.name)
	if not rig then
		return nil
	end
	rig.Name = "Scene_" .. id
	RigFactory.place(rig, cf)
	local root = rig:FindFirstChild("HumanoidRootPart")
	if root then
		nameTag(root :: BasePart, npc.name, id == "rival_kai_2" and "Rival" or "Team Rift", id ~= "rival_kai_2" and Color3.fromRGB(255, 110, 110) or nil)
	end
	rig.Parent = workspace
	return rig
end

local function waitBattle(player: Player)
	task.wait(1)
	while player.Parent and player:GetAttribute("InBattle") do
		task.wait(0.5)
	end
	task.wait(3)
end

function WorldService.riftScene(player: Player)
	local p = DataService.get(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not p or not root or scenePlaying[player] then
		return
	end
	scenePlaying[player] = true
	busy[player] = true
	local stage = p.flags.riftRaid
	local counter = World.RivalCounter[baseStarter(p)] or "rensuke"
	local evo = Characters.List[counter].evolvesTo
	local evolved = evo and evo.id or counter
	local kaiName = World.NPCs.rival_kai_2.name
	local zed, vex = World.NPCs.rift_grunt_zed, World.NPCs.rift_grunt_vex
	local rigs = {}
	local ok, err = pcall(function()
		root.Anchored = true
		root.AssemblyLinearVelocity = Vector3.zero
		-- stage the scene in front of the player
		local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
		look = look.Magnitude > 0.1 and look.Unit or Vector3.new(0, 0, -1)
		local right = look:Cross(Vector3.yAxis)
		local base = root.Position - Vector3.new(0, 3, 0)
		local center = base + look * 13
		rigs.kai = sceneRig("rival_kai_2", CFrame.lookAt(center - right * 3, center - right * 3 + right))
		if not stage then
			rigs.zed = sceneRig("rift_grunt_zed", CFrame.lookAt(center + right * 3 + look * 2, center - right * 3))
			rigs.vex = sceneRig("rift_grunt_vex", CFrame.lookAt(center + right * 4 - look * 2, center - right * 3))
		end
		task.wait(0.5)
		if not stage then
			---------------------------------------------------------------- 2v2
			if rigs.kai then
				exclaim(rigs.kai)
			end
			task.wait(0.8)
			WorldService.dialog(player, zed.name, { "Hand over those Aniballs, kid! Team Rift needs strong Animons for the boss!" })
			WorldService.dialog(player, kaiName, { "No way! Get your hands off my team!" })
			WorldService.dialog(player, vex.name, { "Heh. Two of us, one of you. Do the math, brat." })
			if rigs.kai then
				rigs.kai:PivotTo(CFrame.lookAt(rigs.kai:GetPivot().Position, Vector3.new(root.Position.X, rigs.kai:GetPivot().Y, root.Position.Z)))
			end
			WorldService.dialog(player, kaiName, { player.DisplayName .. "?! Perfect timing!", "Don't just stand there, help me teach these thieves a lesson!" }, { "Let's do this, Kai!" })
			DataService.healAll(player)
			local started = BattleService.start(player, {
				kind = "trainer", npcId = "rift_grunt_zed", enemies = zed.team, zone = "forest", story = true,
				duo = { allyNpc = "rival_kai_2", allyName = kaiName, allyTeam = { { id = counter, level = 18 }, { id = "roka", level = 17 } },
					npcId2 = "rift_grunt_vex", enemies2 = vex.team },
			})
			if not started then
				return
			end
			waitBattle(player)
			if not player.Parent then
				return
			end
			if not p.beaten.rift_grunt_zed then
				WorldService.dialog(player, kaiName, { "Ugh... they're tougher than they look.", "Go heal up! I'll keep them busy. Come back and we'll finish this!" })
				DataService.healAll(player)
				return
			end
			p.flags.riftRaid = 1
			DataService.push(player)
			WorldService.dialog(player, zed.name, { "Tch! Team Rift won't forget this!" })
			WorldService.dialog(player, vex.name, { "The boss is gonna be furious... Run!" })
			local leaving = 0
			for _, k in { "zed", "vex" } do
				local r = rigs[k]
				if r then
					leaving += 1
					task.spawn(function()
						walkRig(r, CFrame.lookAt(r:GetPivot().Position, r:GetPivot().Position + right) + right * 60, 18)
						r:Destroy()
						leaving -= 1
					end)
				end
			end
			-- Kai only calls the player after both grunts are gone
			local waitStart = os.clock()
			while leaving > 0 and os.clock() - waitStart < 8 do
				task.wait(0.1)
			end
			task.wait(1)
			if not player.Parent then
				return
			end
			WorldService.dialog(player, kaiName, {
				"Ha! We make a pretty good team... but don't get the wrong idea!",
				"I saw you take the Tide Badge. While you were in that tower, I trained nonstop.",
				"My team evolved and got way stronger. So now it's you and me. One on one!",
			})
		else
			WorldService.dialog(player, kaiName, { "There you are! My team is ready. Let's settle this, one on one!" })
		end
		---------------------------------------------------------------- 1v1 vs Kai
		local pick = WorldService.dialog(player, kaiName, { "Ready?" }, { "Battle!", "Not now" })
		if pick ~= 1 then
			WorldService.dialog(player, kaiName, { "Chicken! I'll be waiting around Ember Town." })
			return
		end
		DataService.healAll(player)
		local team = { { id = "spark_hunter", level = 24 }, { id = "gen_awakened", level = 24 }, { id = evolved, level = 26 } }
		local started = BattleService.start(player, { kind = "trainer", npcId = "rival_kai_2", enemies = team, zone = "forest", story = true })
		if not started then
			return
		end
		waitBattle(player)
		if not player.Parent then
			return
		end
		DataService.healAll(player)
		if p.beaten.rival_kai_2 then
			p.flags.riftRaid = 2
			p.items.TrainingScroll = (p.items.TrainingScroll or 0) + 3
			p.items.Potion = (p.items.Potion or 0) + 3
			WorldService.dialog(player, kaiName, {
				"Team Rift is still out there. Whatever their boss is planning, it's big.",
				"Take these. And don't you dare lose to anyone but me!",
			})
			WorldService.notify(player, "Kai gave you 3 Training Scrolls and 3 Potions!", Color3.fromRGB(255, 214, 80))
			WorldService.dialog(player, kaiName, { "I'm heading north to Kaze Village. Smell ya later!" })
		else
			WorldService.dialog(player, kaiName, { "Hah! Evolution wins! Heal up and come find me again." })
		end
		DataService.push(player)
	end)
	if not ok then
		warn("[Mastermons] rift scene error:", err)
	end
	if root.Parent then
		root.Anchored = false
	end
	busy[player] = nil
	riftCooldown[player] = os.clock()
	task.delay(1.5, function()
		for _, r in rigs do
			if r and r.Parent then
				r:Destroy()
			end
		end
	end)
	scenePlaying[player] = nil
end

-- starts the scene when a player with the Tide Badge walks around Ember Town (ground level)
local function riftLoop()
	while true do
		task.wait(1)
		for _, player in Players:GetPlayers() do
			local p = DataService.get(player)
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if p and root and p.badges and p.badges["Tide Badge"] and (p.flags.riftRaid or 0) < 2 and #p.party > 0
				and not busy[player] and not scenePlaying[player] and not player:GetAttribute("InBattle") and not player:GetAttribute("InDialog")
				and not player:GetAttribute("Customizing") and os.clock() - (riftCooldown[player] or -999) > 45 then
				local pos = root.Position
				if pos.X > -110 and pos.X < 180 and pos.Z < -520 and pos.Z > -765 and pos.Y < 40 then
					task.spawn(WorldService.riftScene, player)
				end
			end
		end
	end
end

-- No partner yet: the village exits are closed (the lab yard to the south stays open)
local function storyGateLoop()
	local lastSafe: { [Player]: Vector3 } = {}
	local warned: { [Player]: number } = {}
	while true do
		task.wait(0.25)
		for _, player in Players:GetPlayers() do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local p = DataService.get(player)
			if root and p and not player:GetAttribute("InBattle") then
				local pos = root.Position
				local inVillage = math.abs(pos.X) <= 64 and pos.Z >= -73 and pos.Z <= 82
				local inLabYard = math.abs(pos.X) <= 40 and pos.Z >= 78 and pos.Z <= 190
				if inVillage or inLabYard or hasStarter(player) then
					lastSafe[player] = pos
				elseif lastSafe[player] then
					local back = lastSafe[player]
					local toCenter = (Vector3.new(0, back.Y, 10) - back)
					local nudge = toCenter.Magnitude > 0 and toCenter.Unit * 4 or Vector3.zero
					char:PivotTo(CFrame.lookAt(back + nudge, back + nudge * 2))
					root.AssemblyLinearVelocity = Vector3.zero
					if not player:GetAttribute("InDialog") and os.clock() - (warned[player] or 0) > 3 then
						warned[player] = os.clock()
						task.spawn(WorldService.dialog, player, World.NPCs.gate_guard.name, {
							"Hold it! It's dangerous to leave the village without an Animon.",
							"Professor Kiri's lab is at the south end of the village. Go see him first!",
						})
					end
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- Coins & XP helpers
---------------------------------------------------------------------------
local BattleMath = require(M.Shared.BattleMath)

function WorldService.addCoins(player: Player, amount: number)
	local p = DataService.get(player)
	if not p then
		return
	end
	p.coins = (p.coins or 0) + amount
	DataService.push(player)
end

-- XP outside battle (fishing): levels up the member and evolves the party if needed
-- (new moves that need a choice are returned as prompts, shown after the dialog)
local function giveXp(player: Player, m: any, amount: number): ({ string }, { any })
	local lines = {}
	local prompts = {}
	local name = Characters.List[m.id].name
	m.xp = (m.xp or 0) + amount
	table.insert(lines, name .. " gained " .. amount .. " XP!")
	while m.level < 100 and m.xp >= BattleMath.xpForLevel(m.level + 1) do
		MoveLearn.lock(m)
		m.level += 1
		table.insert(lines, name .. " grew to level " .. m.level .. "!")
		for _, r in MoveLearn.levelUp(player, m, m.level - 1) do
			table.insert(r.prompt and prompts or lines, r.prompt and r or r.text)
		end
	end
	for _, e in BattleService.evolveParty(player) do
		table.insert(lines, "What? " .. e.from .. " evolved into " .. e.to .. "!")
		for _, t in e.learned or {} do
			table.insert(lines, t)
		end
		for _, pr in e.prompts or {} do
			table.insert(prompts, { prompt = pr })
		end
	end
	return lines, prompts
end

---------------------------------------------------------------------------
-- Aqua Gym: the blue tower's door leads to the gym hall (built high above the map)
---------------------------------------------------------------------------
local function setupAquaGym(worldFolder: Instance)
	local ember = worldFolder:FindFirstChild("EmberTown")
	local tower = ember and ember:FindFirstChild("FlameTower")
	local gym = ember and ember:FindFirstChild("AquaGym")
	local door = tower and tower:FindFirstChild("Door") :: BasePart?
	local arrive = gym and gym:FindFirstChild("Arrive") :: BasePart?
	local exitPad = gym and gym:FindFirstChild("ExitPad") :: BasePart?
	if not (door and arrive and exitPad) then
		warn("[Mastermons] Aqua Gym parts missing")
		return
	end
	local function teleport(player: Player, cf: CFrame)
		local char = player.Character
		if char and not player:GetAttribute("InBattle") and not player:GetAttribute("InDialog") then
			char:PivotTo(cf)
		end
	end
	local enter = Instance.new("ProximityPrompt")
	enter.ActionText = "Enter"
	enter.ObjectText = "Aqua Gym"
	enter.KeyboardKeyCode = Enum.KeyCode.E
	enter.MaxActivationDistance = 9
	enter.RequiresLineOfSight = false
	enter.Parent = door
	enter.Triggered:Connect(function(player)
		teleport(player, CFrame.new(arrive.Position) * CFrame.Angles(0, 0, 0))
	end)
	local leave = Instance.new("ProximityPrompt")
	leave.ActionText = "Leave"
	leave.ObjectText = "Aqua Gym"
	leave.KeyboardKeyCode = Enum.KeyCode.E
	leave.MaxActivationDistance = 8
	leave.RequiresLineOfSight = false
	leave.Parent = exitPad
	leave.Triggered:Connect(function(player)
		local out = door.Position + Vector3.new(0, 0, -6)
		teleport(player, CFrame.lookAt(out, out + Vector3.new(0, 0, -1)))
	end)
end

-- The Volt Gym hall has a solid ceiling and a tall front wall, so the top-down camera can't see in. Mark them so the
-- client's RoofFade hides them while the player is inside (same as the Aqua Gym), with a FadeZone covering the hall.
local function markVoltGymFade(gym: Instance, inn: Instance)
	local parts: { BasePart } = {}
	for _, d in inn:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	if #parts == 0 then
		return
	end
	local lo, hi = parts[1].Position, parts[1].Position
	for _, p in parts do
		local h = p.Size / 2
		lo = lo:Min(p.Position - h)
		hi = hi:Max(p.Position + h)
	end
	local floor = inn:FindFirstChild("Floor") :: BasePart?
	local floorY = floor and (floor.Position.Y + floor.Size.Y / 2) or lo.Y
	local front = inn:FindFirstChild("WallS") :: BasePart?
	local frontZ = front and front.Position.Z or hi.Z
	for _, p in parts do
		local n = p.Name
		local onCeiling = n == "Ceiling" or n:sub(1, 9) == "CeilLight"
		-- the front (south) wall and whatever hangs high on it (the big clock), which sit between camera and player
		-- (the exit door too: right next to it, it filled the whole screen; the yellow ExitPad stays visible)
		local onFront = n == "WallS" or n == "ExitDoor" or n == "ExitFrame" or (p.Position.Z > frontZ - 6 and p.Position.Y > floorY + 10)
		if onCeiling or onFront then
			p:SetAttribute("Fade", true)
		end
	end
	local zone = Instance.new("Part")
	zone.Name = "FadeZone"
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.Transparency = 1
	zone.Size = hi - lo
	zone.CFrame = CFrame.new((lo + hi) / 2)
	zone.Parent = gym
	gym:SetAttribute("FadeRoof", true)
end

-- Volt Gym (Redbrook City): it's inside the clock tower. The City Hall door teleports into the hall built away from the city
local function setupVoltGym(worldFolder: Instance)
	local city = worldFolder:FindFirstChild("BrickCity")
	local gym = city and city:FindFirstChild("VoltGym")
	local hall = city and city:FindFirstChild("Landmarks") and city.Landmarks:FindFirstChild("CityHall")
	local inn = gym and gym:FindFirstChild("Interior")
	local door = hall and hall:FindFirstChild("Door") :: BasePart?
	local arrive = inn and inn:FindFirstChild("Arrive") :: BasePart?
	local exitPad = inn and inn:FindFirstChild("ExitPad") :: BasePart?
	if not (door and arrive and exitPad) then
		warn("[Mastermons] Volt Gym parts missing")
		return
	end
	markVoltGymFade(gym :: Instance, inn :: Instance)
	local function teleport(player: Player, cf: CFrame)
		local char = player.Character
		if char and not player:GetAttribute("InBattle") and not player:GetAttribute("InDialog") then
			char:PivotTo(cf)
		end
	end
	local enter = Instance.new("ProximityPrompt")
	enter.ActionText = "Enter"
	enter.ObjectText = "Volt Gym"
	enter.KeyboardKeyCode = Enum.KeyCode.E
	enter.MaxActivationDistance = 9
	enter.RequiresLineOfSight = false
	enter.Parent = door
	enter.Triggered:Connect(function(player)
		local p = arrive.Position + Vector3.new(0, 3, 0)
		teleport(player, CFrame.lookAt(p, p + Vector3.new(0, 0, -1)))
	end)
	local leave = Instance.new("ProximityPrompt")
	leave.ActionText = "Leave"
	leave.ObjectText = "Volt Gym"
	leave.KeyboardKeyCode = Enum.KeyCode.E
	leave.MaxActivationDistance = 8
	leave.RequiresLineOfSight = false
	leave.Parent = exitPad
	leave.Triggered:Connect(function(player)
		local out = door.Position + Vector3.new(0, 0, -6)
		teleport(player, CFrame.lookAt(out, out + Vector3.new(0, 0, -1)))
	end)
end

---------------------------------------------------------------------------
-- Fishing: stand on a fishing spot, cast, wait for the bite and reel in on time
---------------------------------------------------------------------------
local fishing: { [Player]: any } = {}
local lastFish: { [Player]: number } = {}

local function pickFrom(list: { any }, rng: Random)
	local total = 0
	for _, e in list do
		total += e.weight
	end
	local r = rng:NextNumber(0, total)
	for _, e in list do
		r -= e.weight
		if r <= 0 then
			return e
		end
	end
	return list[#list]
end

local function setupFishing(worldFolder: Instance)
	local cfg = World.Fishing
	local rng = Random.new()
	local function stop(player: Player, text: string?)
		local f = fishing[player]
		fishing[player] = nil
		lastFish[player] = os.clock()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and f then
			root.Anchored = false
		end
		Net.event("FishEnd"):FireClient(player, text)
	end
	for _, spot in worldFolder:GetDescendants() do
		if spot:IsA("BasePart") and spot.Name == "FishingSpot" then
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Fish"
			prompt.ObjectText = "Fishing Spot"
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.MaxActivationDistance = 7
			prompt.RequiresLineOfSight = false
			prompt.Parent = spot
			prompt.Triggered:Connect(function(player)
				local p = DataService.get(player)
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not p or not root or fishing[player] or busy[player] or player:GetAttribute("InBattle") or player:GetAttribute("InDialog") then
					return
				end
				if #p.party == 0 then
					WorldService.notify(player, "You need an Animon before you can fish!")
					return
				end
				if os.clock() - (lastFish[player] or 0) < cfg.cooldown then
					return
				end
				local dir = spot:GetAttribute("CastDir") or Vector3.new(-1, 0, 0)
				local stand = spot.Position + Vector3.new(0, 3, 0)
				char:PivotTo(CFrame.lookAt(stand, stand + dir))
				root.Anchored = true
				local wait = rng:NextNumber(2, 5.5)
				local f = { started = os.clock(), bite = os.clock() + 1.2 + wait, id = rng:NextInteger(1, 1e9) }
				fishing[player] = f
				Net.event("FishStart"):FireClient(player, { id = f.id, dir = dir, wait = 1.2 + wait })
				-- nobody reeled in: the fish gets away
				task.delay(1.2 + wait + 2.2, function()
					if fishing[player] == f then
						stop(player, "It got away...")
					end
				end)
			end)
		end
	end
	Net.event("FishReel").OnServerEvent:Connect(function(player, id)
		local f = fishing[player]
		if not f or f.id ~= id then
			return
		end
		local now = os.clock()
		if now < f.bite - 0.15 then
			stop(player, "Too early! The fish swam away.")
			return
		end
		if now > f.bite + 1.6 then
			stop(player, "Too late... it got away.")
			return
		end
		local p = DataService.get(player)
		local reward = pickFrom(cfg.rewards, rng)
		if reward.kind == "coins" then
			local amount = rng:NextInteger(reward.min, reward.max)
			stop(player, "You fished up a pouch with " .. amount .. " coins!")
			WorldService.addCoins(player, amount)
		elseif reward.kind == "xp" then
			local lead = p.party[1]
			local amount = rng:NextInteger(reward.min, reward.max)
			stop(player, "You caught a shiny Tide Fish! Your team feels stronger.")
			local lines, prompts = giveXp(player, lead, amount)
			DataService.push(player)
			task.spawn(function()
				WorldService.dialog(player, "Fishing", lines)
				MoveLearn.deliver(player, prompts)
			end)
		else
			local e = pickFrom(cfg.animons.table, rng)
			local level = rng:NextInteger(cfg.animons.levels[1], cfg.animons.levels[2])
			stop(player, "Something big is on the line!")
			task.wait(0.8)
			BattleService.start(player, { kind = "wild", enemies = { { id = e.id, level = level } }, zone = "island" })
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		fishing[player] = nil
		lastFish[player] = nil
	end)
end

local function sightLoop()
	while true do
		task.wait(0.2)
		for _, player in Players:GetPlayers() do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local p = DataService.get(player)
			if root and p and #p.party > 0 and not busy[player] and not player:GetAttribute("InBattle") and not player:GetAttribute("InDialog")
				and not player:GetAttribute("Customizing") and os.clock() - (player:GetAttribute("LastBattle") or 0) > 6 then
				for id, s in sightNpcs do
					if not s.active and not p.beaten[id] then
						local lp = s.home:PointToObjectSpace(root.Position)
						if lp.Z < 0 and -lp.Z <= s.npc.sight and math.abs(lp.X) <= 3.5 and math.abs(lp.Y) < 10 then
							task.spawn(spotted, player, id, s)
							break
						end
					end
				end
			end
		end
	end
end

local function spawnNpc(id: string, npc: any, markers: Instance, folder: Instance)
	local marker = markers:FindFirstChild(npc.marker) :: BasePart?
	if not marker then
		warn("[Mastermons] Missing NPC marker:", npc.marker)
		return
	end
	local rig = RigFactory.build("npc_" .. id, npc.model, npc.name)
	if not rig then
		return
	end
	rig.Name = id
	local base = marker.CFrame * CFrame.new(0, -marker.Size.Y / 2, 0)
	RigFactory.place(rig, base)
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
	local hum = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = ROLE_ACTION[npc.role] or "Talk"
	prompt.ObjectText = npc.name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Parent = root
	prompt.Triggered:Connect(function(player)
		interact(player, id)
	end)
	nameTag(root, npc.name, ROLE_TAG[npc.role], npc.role == "boss" and Color3.fromRGB(255, 90, 90) or nil)
	rig.Parent = folder
	if npc.sight then
		sightNpcs[id] = { rig = rig, home = rig:GetPivot(), npc = npc }
	end

	if npc.wander and hum then
		-- make the head/torso collide-free walkers that stroll around their marker
		root.Anchored = false
		hum.EvaluateStateMachine = true
		root.CanCollide = true
		hum.WalkSpeed = 7
		local home = base.Position
		task.spawn(function()
			local rng = Random.new()
			while rig.Parent do
				task.wait(rng:NextNumber(3, 7))
				local target = home + Vector3.new(rng:NextNumber(-12, 12), 0, rng:NextNumber(-12, 12))
				hum:MoveTo(target)
			end
		end)
	end
end

---------------------------------------------------------------------------
-- Encounters
---------------------------------------------------------------------------
local function pickWeighted(list: { any }, rng: Random)
	local total = 0
	for _, e in list do
		total += e.weight
	end
	local r = rng:NextNumber(0, total)
	for _, e in list do
		r -= e.weight
		if r <= 0 then
			return e
		end
	end
	return list[#list]
end

local function zoneAt(zones: { BasePart }, pos: Vector3): BasePart?
	for _, z in zones do
		local lp = z.CFrame:PointToObjectSpace(pos)
		local h = z.Size / 2
		if math.abs(lp.X) <= h.X and math.abs(lp.Y) <= h.Y and math.abs(lp.Z) <= h.Z then
			return z
		end
	end
	return nil
end

local function encounterLoop(zonesFolder: Instance)
	local lastPos: { [Player]: Vector3 } = {}
	local walked: { [Player]: number } = {}
	local rng = Random.new()
	while true do
		task.wait(0.2)
		local zones = {}
		for _, z in zonesFolder:GetChildren() do
			if z:IsA("BasePart") then
				table.insert(zones, z)
			end
		end
		for _, player in Players:GetPlayers() do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local p = DataService.get(player)
			if root and p and #p.party > 0 and not player:GetAttribute("InBattle") and not player:GetAttribute("InDialog")
				and not player:GetAttribute("Customizing") and os.clock() - (player:GetAttribute("LastBattle") or 0) > GameConfig.Encounters.Cooldown then
				local pos = root.Position
				local prev = lastPos[player]
				lastPos[player] = pos
				local zone = zoneAt(zones, pos)
				if prev and zone then
					local d = (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(prev.X, 0, prev.Z)).Magnitude
					walked[player] = (walked[player] or 0) + (if d < 10 then d else 0)
					if walked[player] >= GameConfig.Encounters.StepDistance then
						walked[player] = 0
						local zoneId = zone:GetAttribute("ZoneId")
						local enc = World.Encounters[zoneId]
						if enc and rng:NextNumber() < enc.rate then
							local pick = pickWeighted(enc.table, rng)
							local level = rng:NextInteger(enc.levels[1], enc.levels[2])
							task.spawn(BattleService.start, player, { kind = "wild", enemies = { { id = pick.id, level = level } }, zone = zoneId })
						end
					end
				end
			else
				lastPos[player] = nil
			end
		end
	end
end

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------
function WorldService.init()
	local worldFolder = workspace:WaitForChild("World")
	local markers = worldFolder:WaitForChild("NPCMarkers")
	for _, m in markers:GetChildren() do
		if m:IsA("BasePart") then
			m.Transparency = 1
			m.CanCollide = false
		end
	end
	local npcFolder = Instance.new("Folder")
	npcFolder.Name = "NPCs"
	npcFolder.Parent = workspace
	for id, npc in World.NPCs do
		if not npc.noSpawn then
			task.spawn(spawnNpc, id, npc, markers, npcFolder)
		end
	end

	-- starter table: three Aniballs, each opens a preview card on the client
	local starterTable = worldFolder:FindFirstChild("StarterTable", true)
	if starterTable then
		for _, ball in starterTable:GetChildren() do
			local idx = ball:GetAttribute("StarterIndex")
			local sid = idx and World.Starters[idx]
			local base = ball:FindFirstChild("Base")
			if sid and base then
				local prompt = Instance.new("ProximityPrompt")
				prompt.ActionText = "Look"
				prompt.ObjectText = "Aniball"
				prompt.KeyboardKeyCode = Enum.KeyCode.E
				prompt.MaxActivationDistance = 7
				prompt.RequiresLineOfSight = false
				prompt.Parent = base
				prompt.Triggered:Connect(function(player)
					if not DataService.get(player) or player:GetAttribute("InBattle") then
						return
					end
					if hasStarter(player) then
						WorldService.notify(player, "These Aniballs belong to other new Masters now.")
						return
					end
					Net.event("StarterPick"):FireClient(player, sid, idx)
				end)
			end
		end
	end
	local choosing: { [Player]: boolean } = {}
	Net.event("StarterChoose").OnServerEvent:Connect(function(player, sid)
		if typeof(sid) ~= "string" or not table.find(World.Starters, sid) then
			return
		end
		if choosing[player] or not DataService.get(player) or hasStarter(player) then
			return
		end
		choosing[player] = true
		DataService.addCharacter(player, sid, World.StarterLevel)
		local prof = World.NPCs.prof_kiri
		WorldService.dialog(player, prof.name, { Characters.List[sid].name .. " has joined your team!", "Take good care of each other. A Master and an Animon grow stronger together." })
		WorldService.questEvent(player, "choose_starter")
		choosing[player] = nil
		task.spawn(WorldService.rivalScene, player, sid)
	end)

	-- secret chest
	local chest = worldFolder:FindFirstChild("SecretChest", true)
	if chest then
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Open"
		prompt.ObjectText = "Old Chest"
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt.Parent = chest:IsA("Model") and chest.PrimaryPart or chest
		prompt.Triggered:Connect(function(player)
			local p = DataService.get(player)
			if not p then
				return
			end
			if p.flags.secretChest then
				WorldService.notify(player, "The chest is empty.")
				return
			end
			p.flags.secretChest = true
			local text = giveRewards(player, World.SecretChest)
			WorldService.notify(player, "Secret found! " .. text, Color3.fromRGB(255, 214, 80))
			DataService.push(player)
		end)
	end

	BattleService.onEnd = function(player, b, result)
		if result == "recruited" and b.kind == "wild" then
			-- a catch in the tall grass counts as a won wild battle too
			WorldService.questEvent(player, "defeat_wild", { zone = b.zone })
		end
		if result == "win" then
			if b.kind == "wild" then
				WorldService.questEvent(player, "defeat_wild", { zone = b.zone })
			elseif b.npcId then
				WorldService.questEvent(player, "defeat_npc", { npc = b.npcId })
				local npc = World.NPCs[b.npcId]
				local pp = DataService.get(player)
				if npc and npc.team and pp and not (pp.flags.paid and pp.flags.paid[b.npcId]) then
					pp.flags.paid = pp.flags.paid or {}
					pp.flags.paid[b.npcId] = true
					local top = 0
					for _, e in npc.team do
						top = math.max(top, e.level)
					end
					local prize = top * (npc.badge and 30 or 12)
					WorldService.addCoins(player, prize)
					task.delay(2, function()
						WorldService.notify(player, "You got " .. prize .. " coins for winning!", Color3.fromRGB(255, 214, 80))
					end)
					-- secret battles: the first win also gives npc.reward (e.g. a character)
					if npc.reward then
						local text = giveRewards(player, npc.reward)
						DataService.push(player)
						task.delay(4, function()
							WorldService.notify(player, (npc.rewardText or "Secret reward!") .. " " .. text, Color3.fromRGB(255, 120, 60))
						end)
					end
				end
				if npc and npc.badge then
					local p = DataService.get(player)
					p.badges = p.badges or {}
					if not p.badges[npc.badge] then
						p.badges[npc.badge] = true
						DataService.push(player)
						-- badge ceremony on the client (plays once the battle screen has closed)
						Net.event("BadgeGet"):FireClient(player, npc.badge, npc.name)
					end
				end
			end
		end
	end
	BattleService.onRecruit = function(player, charId)
		WorldService.questEvent(player, "recruit")
	end

	task.spawn(encounterLoop, worldFolder:WaitForChild("EncounterZones"))
	setupAquaGym(worldFolder)
	setupVoltGym(worldFolder)
	setupFishing(worldFolder)
	task.spawn(sightLoop)
	task.spawn(storyGateLoop)
	task.spawn(riftLoop)
	task.spawn(require(script.Parent.FollowerService).init)
end

return WorldService
