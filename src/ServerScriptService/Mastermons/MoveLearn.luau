-- Learning new moves. Each member keeps its own moveset (m.moves, max 4). When a level (or an evolution)
-- teaches a move and the member already knows 4, the player is asked which move to forget, or to give up.
-- Members without m.moves (old saves) use the default "last 4 learned" set until their next level-up.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = ReplicatedStorage.Mastermons
local Characters = require(M.Data.Characters)
local Moves = require(M.Data.Moves)
local Net = require(M.Shared.Net)

local MAX = 4
local MoveLearn = {}
-- called after the player swaps a move (BattleService uses it to update the fighter on the field)
MoveLearn.onChanged = nil :: ((Player, any) -> ())?

local pending: { [Player]: { [string]: { m: any, move: string } } } = {}
local nextToken = 0

function MoveLearn.moveView(mid: string)
	local mv = Moves[mid]
	return { id = mid, name = mv.name, type = mv.type, power = mv.power, energy = mv.energy, accuracy = mv.accuracy }
end

-- Fix the member's current moveset so later level-ups add to it instead of recomputing it
function MoveLearn.lock(m: any)
	m.moves = Characters.knownMoves(m)
end

-- Teach one move: learned at once with a free slot, otherwise a prompt for the player.
-- Results go into `out` as { text = "..." } or { prompt = {...} }.
local function teach(player: Player, m: any, mid: string, out: { any })
	if not Moves[mid] then
		return
	end
	m.moves = Characters.knownMoves(m)
	if table.find(m.moves, mid) then
		return
	end
	local name = Characters.List[m.id].name
	if #m.moves < MAX then
		table.insert(m.moves, mid)
		table.insert(out, { text = name .. " learned " .. Moves[mid].name .. "!" })
		return
	end
	nextToken += 1
	local token = tostring(nextToken)
	pending[player] = pending[player] or {}
	pending[player][token] = { m = m, move = mid }
	local cur = {}
	for _, id in m.moves do
		table.insert(cur, MoveLearn.moveView(id))
	end
	table.insert(out, { prompt = { token = token, uid = m.uid, charId = m.id, name = name, move = MoveLearn.moveView(mid), moves = cur } })
end

-- Moves taught by the levels in (fromLevel, m.level]. Call MoveLearn.lock(m) before raising the level.
function MoveLearn.levelUp(player: Player, m: any, fromLevel: number): { any }
	local out = {}
	local c = Characters.List[m.id]
	for _, e in c.learnset do
		if e[1] > fromLevel and e[1] <= m.level then
			teach(player, m, e[2], out)
		end
	end
	return out
end

-- After an evolution: offer the new form's moves for its level that the member doesn't know yet
function MoveLearn.evolved(player: Player, m: any): { any }
	local out = {}
	if typeof(m.moves) ~= "table" then
		return out -- default moveset already follows the new form
	end
	for _, mid in Characters.movesAtLevel(m.id, m.level) do
		teach(player, m, mid, out)
	end
	return out
end

-- Outside battle: add the "learned" lines to `lines` and send the prompts to the player
function MoveLearn.deliver(player: Player, results: { any }, lines: { string }?)
	for _, r in results do
		if r.text and lines then
			table.insert(lines, r.text)
		elseif r.prompt then
			Net.event("LearnMove"):FireClient(player, r.prompt)
		end
	end
end

Net.event("LearnMove").OnServerEvent:Connect(function(player: Player, token: any, slot: any)
	local list = pending[player]
	local p = list and typeof(token) == "string" and list[token]
	if not p then
		return
	end
	list[token] = nil
	if typeof(slot) ~= "number" then
		return -- gave up on the new move
	end
	local m = p.m
	m.moves = Characters.knownMoves(m)
	slot = math.floor(slot)
	if slot < 1 or slot > #m.moves or table.find(m.moves, p.move) then
		return
	end
	m.moves[slot] = p.move
	if MoveLearn.onChanged then
		MoveLearn.onChanged(player, m)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	pending[player] = nil
end)

return MoveLearn
