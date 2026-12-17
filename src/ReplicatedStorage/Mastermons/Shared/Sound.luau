-- Client-side music (crossfaded, per area / battle) and one-shot sound effects. Ids live in Data.Audio.
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Audio = require(script.Parent.Parent.Data.Audio)

local Sound = {}

local folder = SoundService:FindFirstChild("GameAudio") or Instance.new("Folder")
folder.Name = "GameAudio"
folder.Parent = SoundService

-- volume groups driven by the Settings menu
local Settings = require(script.Parent.Settings)
local function group(name: string): SoundGroup
	local g = SoundService:FindFirstChild(name) :: SoundGroup?
	if not g then
		g = Instance.new("SoundGroup")
		g.Name = name
		g.Parent = SoundService
	end
	return g :: SoundGroup
end
local musicGroup = group("MusicGroup")
local sfxGroup = group("SfxGroup")
musicGroup.Volume = Settings.music
sfxGroup.Volume = Settings.sfx
Settings.Changed:Connect(function(k, v)
	if k == "music" then
		musicGroup.Volume = v
	elseif k == "sfx" then
		sfxGroup.Volume = v
	end
end)

local current: Sound? = nil
local currentKey: string? = nil
local overworldKey: string = Audio.DefaultArea
local inBattle = false
local sfxCache: { [string]: Sound } = {}

local function fadeOut(s: Sound)
	local tw = TweenService:Create(s, TweenInfo.new(0.8), { Volume = 0 })
	tw:Play()
	tw.Completed:Connect(function()
		s:Destroy()
	end)
end

function Sound.music(key: string?)
	if key == currentKey then
		return
	end
	currentKey = key
	if current then
		fadeOut(current)
		current = nil
	end
	local entry = key and Audio.Music[key]
	if not entry then
		return
	end
	local s = Instance.new("Sound")
	s.Name = "Music_" .. key
	s.SoundId = "rbxassetid://" .. entry.id
	s.Looped = true
	s.SoundGroup = musicGroup
	s.Volume = 0
	s.Parent = folder
	s:Play()
	TweenService:Create(s, TweenInfo.new(1.2), { Volume = entry.volume or 0.35 }):Play()
	current = s
end

-- Overworld: called every so often with the player's position
function Sound.updateArea(pos: Vector3)
	local key = Audio.DefaultArea
	for _, a in Audio.Areas do
		if pos.X >= a[2].X and pos.X <= a[3].X and pos.Z >= a[2].Y and pos.Z <= a[3].Y then
			key = a[1]
			break
		end
	end
	overworldKey = key
	if not inBattle then
		Sound.music(key)
	end
end

function Sound.battle(kind: string?)
	inBattle = true
	Sound.music(kind == "boss" and "battle_boss" or (kind == "wild" and "battle_wild" or "battle_trainer"))
end

function Sound.endBattle()
	inBattle = false
	Sound.music(overworldKey)
end

function Sound.sfx(name: string, pitch: number?, volumeMult: number?)
	local entry = Audio.Sfx[name]
	if not entry then
		return
	end
	local base = sfxCache[name]
	if not base then
		base = Instance.new("Sound")
		base.SoundId = "rbxassetid://" .. entry.id
		base.Volume = entry.volume or 0.5
		base.Name = "Sfx_" .. name
		base.SoundGroup = sfxGroup
		base.Parent = folder
		sfxCache[name] = base
	end
	local s = base:Clone()
	s.PlaybackSpeed = pitch or 1
	s.Volume = (entry.volume or 0.5) * (volumeMult or 1)
	s.Parent = folder
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
	task.delay(8, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

-- preload so the first hit isn't silent
task.spawn(function()
	for name in Audio.Sfx do
		pcall(Sound.sfx, name, 1, 0)
	end
end)

return Sound
