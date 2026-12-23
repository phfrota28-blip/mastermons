-- Tiny remote registry. The server creates remotes, clients wait for them.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = {}

local EVENTS = { "Profile", "PreviewAvatar", "Dialog", "DialogChoice", "Battle", "BattleAction", "Notify", "OpenCustomize", "ClientReady", "StarterPick", "StarterChoose", "SaveSettings", "FishStart", "FishReel", "FishEnd", "BadgeGet", "LearnMove", "HealFx" }
local FUNCTIONS = { "SaveAvatar", "TeamAction", "RedeemCode", "FastTravel" }

local folder: Folder
if RunService:IsServer() then
	folder = ReplicatedStorage:FindFirstChild("Remotes") :: Folder
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		for _, n in EVENTS do
			local r = Instance.new("RemoteEvent")
			r.Name = n
			r.Parent = folder
		end
		for _, n in FUNCTIONS do
			local r = Instance.new("RemoteFunction")
			r.Name = n
			r.Parent = folder
		end
		folder.Parent = ReplicatedStorage
	end
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

function Net.event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

function Net.func(name: string): RemoteFunction
	return folder:WaitForChild(name) :: RemoteFunction
end

return Net
