-- Server entry point: player join, avatar customization, team management.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = ReplicatedStorage.Mastermons
local GameConfig = require(M.Data.GameConfig)
local Characters = require(M.Data.Characters)
local AvatarBuilder = require(M.Shared.AvatarBuilder)
local BattleMath = require(M.Shared.BattleMath)
local Net = require(M.Shared.Net)

local DataService = require(script.Parent.DataService)
local BattleService = require(script.Parent.BattleService)
local WorldService = require(script.Parent.WorldService)

Players.CharacterAutoLoads = false

---------------------------------------------------------------------------
-- Avatar
---------------------------------------------------------------------------
local baseDescriptions: { [Player]: HumanoidDescription } = {}

local function baseDescription(player: Player): HumanoidDescription?
	if not GameConfig.Customization.KeepPlayerBody then
		return nil
	end
	if baseDescriptions[player] then
		return baseDescriptions[player]
	end
	local ok, desc = pcall(function()
		return Players:GetHumanoidDescriptionFromUserId(math.max(1, player.UserId))
	end)
	if ok and desc then
		baseDescriptions[player] = desc
		return desc
	end
	return nil
end

local function describe(player: Player, selection: any): HumanoidDescription
	local model = AvatarBuilder.selectionToModel(selection)
	return AvatarBuilder.fromModel(model, baseDescription(player))
end

local function spawnCharacter(player: Player)
	local p = DataService.get(player)
	local sel = AvatarBuilder.sanitize(p.avatar)
	local ok, err = pcall(function()
		player:LoadCharacterWithHumanoidDescription(describe(player, sel))
	end)
	if not ok then
		warn("[Mastermons] Load with description failed:", err)
		player:LoadCharacter()
	end
end

local function onCharacter(player: Player, char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	hum.WalkSpeed = GameConfig.Player.WalkSpeed
	hum.UseJumpPower = true
	hum.JumpPower = GameConfig.Player.JumpPower
	hum.Died:Connect(function()
		task.wait(3)
		if player.Parent then
			spawnCharacter(player)
		end
	end)
end

local applying: { [Player]: number } = {}
local function applyLook(player: Player, selection: any)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local token = (applying[player] or 0) + 1
	applying[player] = token
	local desc = describe(player, selection)
	if applying[player] ~= token then
		return
	end
	local ok, err = pcall(function()
		hum:ApplyDescription(desc)
	end)
	if not ok then
		warn("[Mastermons] ApplyDescription failed:", err)
	end
end

local lastPreview: { [Player]: number } = {}
Net.event("PreviewAvatar").OnServerEvent:Connect(function(player, selection)
	if not player:GetAttribute("Customizing") then
		return
	end
	local now = os.clock()
	if now - (lastPreview[player] or 0) < 0.15 then
		return
	end
	lastPreview[player] = now
	applyLook(player, AvatarBuilder.sanitize(selection))
end)

Net.func("SaveAvatar").OnServerInvoke = function(player, selection)
	local p = DataService.get(player)
	if not p then
		return false
	end
	if selection == nil then -- cancel: restore saved look
		player:SetAttribute("Customizing", false)
		if p.avatar then
			task.spawn(applyLook, player, AvatarBuilder.sanitize(p.avatar))
		end
		return true
	end
	local firstTime = p.avatar == nil
	p.avatar = AvatarBuilder.sanitize(selection)
	task.spawn(applyLook, player, p.avatar)
	player:SetAttribute("Customizing", false)
	DataService.push(player)
	task.spawn(DataService.save, player)
	if firstTime then
		task.delay(1.2, WorldService.storyIntro, player)
	end
	return true
end

---------------------------------------------------------------------------
-- Team management (outside battle)
---------------------------------------------------------------------------
local function findMember(list: { any }, uid: string)
	for i, m in list do
		if m.uid == uid then
			return i, m
		end
	end
	return nil, nil
end

Net.func("TeamAction").OnServerInvoke = function(player, op, uid)
	local p = DataService.get(player)
	if not p or player:GetAttribute("InBattle") or typeof(uid) ~= "string" then
		return false, "Not now."
	end
	local pi, pm = findMember(p.party, uid)
	local bi, bm = findMember(p.box, uid)
	local msg = nil
	if op == "lead" and pi then
		table.remove(p.party, pi)
		table.insert(p.party, 1, pm)
		msg = Characters.List[pm.id].name .. " now leads your team."
	elseif op == "toBox" and pi then
		if #p.party <= 1 then
			return false, "You need at least one character in your team."
		end
		table.remove(p.party, pi)
		table.insert(p.box, pm)
		msg = Characters.List[pm.id].name .. " was sent to the Box."
	elseif op == "toParty" and bi then
		if #p.party >= GameConfig.Party.MaxSize then
			return false, "Your team is full (6)."
		end
		table.remove(p.box, bi)
		table.insert(p.party, bm)
		msg = Characters.List[bm.id].name .. " joined your team."
	elseif op == "train" and (pm or bm) then
		local m = pm or bm
		if (p.items.TrainingScroll or 0) <= 0 then
			return false, "No Training Scrolls left."
		end
		if m.level >= 100 then
			return false, "Already at max level."
		end
		p.items.TrainingScroll -= 1
		m.level += 1
		m.xp = math.max(m.xp, BattleMath.xpForLevel(m.level))
		msg = Characters.List[m.id].name .. " grew to level " .. m.level .. "!"
		local evolutions = BattleService.evolveParty(player)
		for _, e in evolutions do
			msg ..= "  " .. e.from .. " evolved into " .. e.to .. "!"
		end
	else
		return false, "Not possible."
	end
	DataService.push(player)
	return true, msg
end

---------------------------------------------------------------------------
-- Join / leave
---------------------------------------------------------------------------
local function onPlayer(player: Player)
	player:SetAttribute("InBattle", false)
	player:SetAttribute("InDialog", false)
	local p = DataService.load(player)
	if not player.Parent then
		return
	end
	player:SetAttribute("Customizing", p.avatar == nil)
	if p.avatar then
		task.delay(4, WorldService.storyIntro, player)
	end
	player.CharacterAdded:Connect(function(char)
		onCharacter(player, char)
	end)
	spawnCharacter(player)
	DataService.push(player)
end

Net.event("ClientReady").OnServerEvent:Connect(function(player)
	DataService.push(player)
end)

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end
Players.PlayerRemoving:Connect(function(player)
	baseDescriptions[player] = nil
	applying[player] = nil
	lastPreview[player] = nil
end)

WorldService.init()

-- Settings menu (client): visual effects level, volumes, followers
Net.event("SaveSettings").OnServerEvent:Connect(function(player, t)
	local p = DataService.get(player)
	if not p or typeof(t) ~= "table" then
		return
	end
	local function num(v, lo, hi, def)
		return typeof(v) == "number" and v == v and math.clamp(v, lo, hi) or def
	end
	p.settings = {
		vfx = math.floor(num(t.vfx, 0, 2, 2)),
		music = num(t.music, 0, 1, 1),
		sfx = num(t.sfx, 0, 1, 1),
		followers = t.followers ~= false,
	}
end)
-- Codes (settings menu). ANIMONDEV is a tester code: only works in Studio or for the game's owner.
local World = require(M.Data.World)
local function isOwner(player: Player): boolean
	if game:GetService("RunService"):IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User then
		return player.UserId == game.CreatorId
	end
	local ok, rank = pcall(player.GetRankInGroup, player, game.CreatorId)
	return ok and rank >= 255
end
local CODES = {
	ANIMONDEV = { ownerOnly = true, run = function(player: Player, p: any)
		-- every animon (Lv 30) + every route trainer marked as beaten
		local added = 0
		for id in Characters.List do
			if not p.dex.owned[id] then
				DataService.addCharacter(player, id, 30)
				added += 1
			end
		end
		local skipped = 0
		p.beaten = p.beaten or {}
		for id, npc in World.NPCs do
			if npc.role == "trainer" and not string.find(id, "^aqua_") and not p.beaten[id] then
				p.beaten[id] = true
				skipped += 1
			end
		end
		DataService.push(player)
		return ("Done! +%d animons (in your Box) and %d route battles skipped."):format(added, skipped)
	end },
}
Net.func("RedeemCode").OnServerInvoke = function(player: Player, code: any)
	local p = DataService.get(player)
	if not p or typeof(code) ~= "string" then
		return false, "Invalid code."
	end
	local key = string.upper((code:gsub("%s", "")))
	local c = CODES[key]
	if not c then
		return false, "Invalid code."
	end
	if c.ownerOnly and not isOwner(player) then
		return false, "This code is only for the game's testers."
	end
	return true, c.run(player, p)
end

require(script.Parent.RigFactory).prebuildRoster()
