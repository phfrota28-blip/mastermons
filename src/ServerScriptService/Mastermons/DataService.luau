-- Player profiles: avatar look, team of 6, storage box, items, quests, codex. Saved with DataStores.
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = ReplicatedStorage.Mastermons
local GameConfig = require(M.Data.GameConfig)
local Characters = require(M.Data.Characters)
local World = require(M.Data.World)
local BattleMath = require(M.Shared.BattleMath)
local Net = require(M.Shared.Net)

local DataService = {}
DataService.Profiles = {} :: { [Player]: any }

local store: DataStore? = nil
pcall(function()
	store = DataStoreService:GetDataStore(GameConfig.DataStoreName)
end)

local function newProfile()
	local items = {}
	for k, v in GameConfig.StartItems do
		items[k] = v
	end
	return {
		version = 1,
		avatar = nil, -- nil = never customized -> show customization screen
		party = {},
		box = {},
		items = items,
		quest = { index = 1, progress = 0, done = {} },
		flags = {},
		dex = { seen = {}, owned = {} },
		beaten = {},
		coins = 0,
	}
end

local function key(player: Player)
	return "u_" .. player.UserId
end

function DataService.load(player: Player)
	local data = nil
	if store then
		for _ = 1, 3 do
			local ok, res = pcall(function()
				return store:GetAsync(key(player))
			end)
			if ok then
				data = res
				break
			end
			warn("[Mastermons] Load failed, retrying:", res)
			task.wait(1)
		end
	end
	local profile = newProfile()
	if typeof(data) == "table" then
		for k, v in data do
			profile[k] = v
		end
	end
	-- drop animons that no longer exist (removed from the game)
	local function valid(list)
		local out = {}
		for _, m in (typeof(list) == "table" and list or {}) do
			if typeof(m) == "table" and Characters.List[m.id] then
				table.insert(out, m)
			end
		end
		return out
	end
	profile.party = valid(profile.party)
	profile.box = valid(profile.box)
	if #profile.party == 0 and #profile.box > 0 then
		table.insert(profile.party, table.remove(profile.box, 1))
	end
	if typeof(profile.dex) == "table" then
		for _, k in { "seen", "owned" } do
			local d = profile.dex[k]
			if typeof(d) == "table" then
				for id in d do
					if typeof(id) == "string" and not Characters.List[id] then
						d[id] = nil
					end
				end
			end
		end
	end
	DataService.Profiles[player] = profile
	return profile
end

function DataService.save(player: Player)
	local profile = DataService.Profiles[player]
	if not profile or not store then
		return
	end
	local ok, err = pcall(function()
		store:SetAsync(key(player), profile, { player.UserId })
	end)
	if not ok then
		warn("[Mastermons] Save failed (in Studio, enable Game Settings > Security > Studio Access to API Services):", err)
	end
end

function DataService.get(player: Player)
	return DataService.Profiles[player]
end

-- A party/box entry: { uid, id, level, xp, hp } (hp = current hp; nil means full)
function DataService.makeMember(charId: string, level: number)
	return { uid = HttpService:GenerateGUID(false), id = charId, level = level, xp = BattleMath.xpForLevel(level), hp = nil }
end

function DataService.addCharacter(player: Player, charId: string, level: number): string
	local p = DataService.Profiles[player]
	local m = DataService.makeMember(charId, level)
	p.dex.owned[charId] = true
	p.dex.seen[charId] = true
	if #p.party < GameConfig.Party.MaxSize then
		table.insert(p.party, m)
		return "party"
	end
	table.insert(p.box, m)
	return "box"
end

function DataService.healAll(player: Player)
	local p = DataService.Profiles[player]
	for _, m in p.party do
		m.hp = nil
	end
end

function DataService.addItems(player: Player, items: { [string]: number })
	local p = DataService.Profiles[player]
	for k, v in items do
		p.items[k] = (p.items[k] or 0) + v
	end
end

local function summarize(m: any)
	local c = Characters.List[m.id]
	local st = BattleMath.stats(m.id, m.level)
	return {
		uid = m.uid, id = m.id, name = c.name, universe = c.universe, types = c.types, rarity = c.rarity,
		level = m.level, hp = m.hp or st.hp, maxHp = st.hp, stats = st, ability = c.ability,
		xp = m.xp, xpNext = BattleMath.xpForLevel(m.level + 1), xpCur = BattleMath.xpForLevel(m.level),
		moves = Characters.movesAtLevel(m.id, m.level),
		special = (function()
			-- power-up ability learned by level (e.g. Godspeed), shown in the summary
			local Moves = require(game:GetService("ReplicatedStorage").Mastermons.Data.Moves)
			for _, e in c.learnset do
				local mv = Moves[e[2]]
				if mv and mv.form then
					return mv.name .. " (Lv " .. e[1] .. ")"
				end
			end
			return nil
		end)(),
		evolvesTo = c.evolvesTo and { name = Characters.List[c.evolvesTo.id].name, level = c.evolvesTo.level } or nil,
	}
end
DataService.summarize = summarize

function DataService.push(player: Player)
	local p = DataService.Profiles[player]
	if not p then
		return
	end
	local party, box = {}, {}
	for _, m in p.party do
		table.insert(party, summarize(m))
	end
	for _, m in p.box do
		table.insert(box, summarize(m))
	end
	local q = World.Quests[p.quest.index]
	local seen, owned = 0, 0
	for _ in p.dex.seen do
		seen += 1
	end
	for _ in p.dex.owned do
		owned += 1
	end
	local total = 0
	for _, c in Characters.List do
		if c.catchRate > 0 then
			total += 1
		end
	end
	Net.event("Profile"):FireClient(player, {
		settings = p.settings,
		coins = p.coins or 0,
		avatar = p.avatar,
		party = party,
		box = box,
		items = p.items,
		quest = q and { id = q.id, title = q.title, desc = q.desc, progress = p.quest.progress, count = q.goal.count } or nil,
		dex = { seen = seen, owned = owned, total = total, ownedIds = p.dex.owned, seenIds = p.dex.seen },
	})
end

Players.PlayerRemoving:Connect(function(player)
	DataService.save(player)
	DataService.Profiles[player] = nil
end)

game:BindToClose(function()
	for _, player in Players:GetPlayers() do
		task.spawn(DataService.save, player)
	end
	task.wait(2)
end)

-- autosave
task.spawn(function()
	while true do
		task.wait(120)
		for _, player in Players:GetPlayers() do
			DataService.save(player)
		end
	end
end)

return DataService
