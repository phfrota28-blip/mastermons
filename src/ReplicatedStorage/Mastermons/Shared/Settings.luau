-- Client settings: visual effects level, music / sound volume and the little Animons that follow you.
-- Saved on the player's profile (SaveSettings) and loaded from the Profile event.
local Settings = {
	vfx = 2, -- 2 = full, 1 = reduced, 0 = minimal
	music = 1, -- 0..1
	sfx = 1, -- 0..1
	followers = true,
	questArrow = true, -- arrow at your feet pointing to the current quest
}

local changed = Instance.new("BindableEvent")
Settings.Changed = changed.Event

local Net
local pendingSave = false
local function save()
	if pendingSave then
		return
	end
	pendingSave = true
	task.delay(1.5, function()
		pendingSave = false
		Net = Net or require(script.Parent.Net)
		pcall(function()
			Net.event("SaveSettings"):FireServer({ vfx = Settings.vfx, music = Settings.music, sfx = Settings.sfx, followers = Settings.followers, questArrow = Settings.questArrow })
		end)
	end)
end

function Settings.set(key: string, value: any)
	if Settings[key] == value then
		return
	end
	Settings[key] = value
	changed:Fire(key, value)
	save()
end

-- from the saved profile (does not save again)
function Settings.load(t: any)
	if typeof(t) ~= "table" then
		return
	end
	for _, k in { "vfx", "music", "sfx", "followers", "questArrow" } do
		if t[k] ~= nil and Settings[k] ~= t[k] then
			Settings[k] = t[k]
			changed:Fire(k, t[k])
		end
	end
end

return Settings
