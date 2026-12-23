-- Turns catalog asset IDs into a HumanoidDescription.
-- Used for the player's own look (from the customization screen) and for every collectible character / NPC model.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AvatarCatalog = require(ReplicatedStorage.Mastermons.Data.AvatarCatalog)

local AvatarBuilder = {}

local function setColors(d: HumanoidDescription, c: Color3)
	d.HeadColor = c
	d.TorsoColor = c
	d.LeftArmColor = c
	d.RightArmColor = c
	d.LeftLegColor = c
	d.RightLegColor = c
end

local function clearLegacy(d: HumanoidDescription)
	for _, p in { "HatAccessory", "HairAccessory", "FaceAccessory", "NeckAccessory", "ShouldersAccessory", "FrontAccessory", "BackAccessory", "WaistAccessory" } do
		(d :: any)[p] = ""
	end
	d.GraphicTShirt = 0
end

-- model = { skin, bodyColor, hair, face, shirt, pants, tshirt, acc = {{id, type, layered}}, scale }
function AvatarBuilder.fromModel(model: any, base: HumanoidDescription?): HumanoidDescription
	local d = base and base:Clone() or Instance.new("HumanoidDescription")
	clearLegacy(d)
	if model.bodyColor or model.skin then
		setColors(d, model.bodyColor or model.skin)
	end
	d.Face = model.face or 0
	d.Shirt = model.shirt or 0
	d.Pants = model.pants or 0
	d.GraphicTShirt = model.tshirt or 0
	-- body = { Head=, Torso=, LeftArm=, RightArm=, LeftLeg=, RightLeg= }: body part asset ids of a catalog bundle (e.g. a dinosaur)
	for partName, id in model.body or {} do
		(d :: any)[partName] = id
	end

	local list = {}
	local order = 1
	if model.hair and model.hair ~= 0 then
		table.insert(list, { AssetId = model.hair, AccessoryType = Enum.AccessoryType.Hair, IsLayered = false })
	end
	for _, a in model.acc or {} do
		if a.id and a.id ~= 0 then
			local ok, t = pcall(function()
				return (Enum.AccessoryType :: any)[a.type]
			end)
			if ok and t then
				local entry: any = { AssetId = a.id, AccessoryType = t, IsLayered = a.layered == true }
				if a.layered then
					entry.Order = order
					order += 1
				end
				table.insert(list, entry)
			end
		end
	end
	pcall(function()
		d:SetAccessories(list, true)
	end)

	local s = model.scale or 1
	d.HeightScale = s
	d.WidthScale = s
	d.DepthScale = s
	d.HeadScale = s
	return d
end

-- selection = { Skin = index, Hair = assetId, Face = assetId, ... } (see AvatarCatalog)
function AvatarBuilder.selectionToModel(selection: any): any
	local model: any = { acc = {} }
	for _, cat in AvatarCatalog.Categories do
		local v = selection[cat.key]
		if cat.kind == "skin" then
			local it = cat.items[v or 1] or cat.items[1]
			model.skin = it.color
		elseif v and v ~= 0 then
			if cat.kind == "face" then
				model.face = v
			elseif cat.kind == "shirt" then
				model.shirt = v
			elseif cat.kind == "pants" then
				model.pants = v
			elseif cat.kind == "tshirt" then
				model.tshirt = v
			elseif cat.kind == "accessory" then
				if cat.accessoryType == "Hair" then
					model.hair = v
				else
					table.insert(model.acc, { id = v, type = cat.accessoryType, layered = cat.layered })
				end
			end
		end
	end
	return model
end

-- Keeps only values that exist in the catalog (server-side validation)
function AvatarBuilder.sanitize(selection: any): any
	local clean = AvatarCatalog.defaultSelection()
	if typeof(selection) ~= "table" then
		return clean
	end
	for _, cat in AvatarCatalog.Categories do
		local v = selection[cat.key]
		if typeof(v) == "number" and AvatarCatalog.isValid(cat.key, v) then
			clean[cat.key] = v
		end
	end
	return clean
end

return AvatarBuilder
