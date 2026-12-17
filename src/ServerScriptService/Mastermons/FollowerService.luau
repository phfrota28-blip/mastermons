-- Little versions of the player's team that follow them around the overworld.
-- The server builds the rigs (Workspace.Followers.<UserId>); every client moves them locally
-- (FollowerClient), so walking is smooth and the Settings menu can hide them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Characters = require(ReplicatedStorage.Mastermons.Data.Characters)
local DataService = require(script.Parent.DataService)
local RigFactory = require(script.Parent.RigFactory)
local Weapons = require(script.Parent.Weapons)

local FollowerService = {}
local MAX_FOLLOWERS = 3
local SCALE = 0.5

local root: Folder
local sigs: { [Player]: string } = {}

local function signature(p: any): string
	local t = {}
	for i = 1, math.min(MAX_FOLLOWERS, #p.party) do
		t[i] = p.party[i].id
	end
	return table.concat(t, ",")
end

local function rebuild(player: Player, p: any)
	local folder = root:FindFirstChild(tostring(player.UserId))
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = tostring(player.UserId)
		folder.Parent = root
	end
	folder:ClearAllChildren()
	local char = player.Character
	local proot = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	for i = 1, math.min(MAX_FOLLOWERS, #p.party) do
		local id = p.party[i].id
		local data = Characters.List[id]
		local rig = data and RigFactory.build(id, data.model, data.name)
		if rig then
			local list = data.model.weapons
			if data.model.swords then
				list = { { kind = "katana", hand = "R" }, { kind = "katana", hand = "L" }, { kind = "katana", hand = "mouth" } }
			end
			if list then
				pcall(Weapons.attach, rig, list)
			end
			if data.model.noFace then
				local head = rig:FindFirstChild("Head")
				local decal = head and head:FindFirstChildOfClass("Decal")
				if decal then
					decal:Destroy()
				end
			end
			pcall(function()
				rig:ScaleTo(rig:GetScale() * SCALE)
			end)
			for _, d in rig:GetDescendants() do
				if d:IsA("BasePart") then
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
					d.Massless = true
					d.CastShadow = true
				end
			end
			local hum = rig:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
				hum.EvaluateStateMachine = false
			end
			local rr = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
			if rr then
				rr.Anchored = true
			end
			rig.Name = "F" .. i
			rig:SetAttribute("Index", i)
			rig:SetAttribute("CharId", id)
			if proot then
				rig:PivotTo(proot.CFrame * CFrame.new(1.5 * i, 0, 3 * i))
			else
				rig:PivotTo(CFrame.new(0, -500, 0))
			end
			rig.Parent = folder
		end
	end
end

function FollowerService.init()
	root = workspace:FindFirstChild("Followers") or Instance.new("Folder")
	root.Name = "Followers"
	root.Parent = workspace
	Players.PlayerRemoving:Connect(function(player)
		sigs[player] = nil
		local f = root:FindFirstChild(tostring(player.UserId))
		if f then
			f:Destroy()
		end
	end)
	while true do
		task.wait(1)
		for _, player in Players:GetPlayers() do
			local p = DataService.get(player)
			if p and player.Character then
				local s = signature(p)
				if s ~= sigs[player] then
					sigs[player] = s
					local ok, err = pcall(rebuild, player, p)
					if not ok then
						warn("[Mastermons] follower build failed:", err)
					end
				end
			end
		end
	end
end

return FollowerService
