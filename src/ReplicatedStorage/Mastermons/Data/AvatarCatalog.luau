--[[
	CHARACTER CUSTOMIZATION CATALOG
	================================
	To add an item: copy its number from the Roblox Catalog URL
	  (https://www.roblox.com/catalog/<THIS NUMBER>/Item-Name)
	and add a line  { id = <number>, name = "Display name" }  to the right category.

	The current IDs are PLACEHOLDERS (free catalog items) so the screen works today.
	Replace them with your own picks whenever you like. Nothing else needs to change.

	kind:
	  "accessory" - any accessory (hair, hats, glasses, layered jackets...). Needs accessoryType.
	  "face"      - classic face decal
	  "shirt" / "pants" / "tshirt" - classic clothing
	  "skin"      - body color (items use color instead of id)
	  "bodypart"  - head/torso/arms/legs bundles parts (field = HumanoidDescription property, e.g. "Head")
	layered = true for 3D layered clothing (jackets, sweaters, layered shirts/pants...).
	optional = true shows a "None" choice.
	The server only accepts IDs listed here, so players can't inject other items.
]]

local AvatarCatalog = {}

AvatarCatalog.Categories = {
	{
		key = "Skin", label = "Skin", kind = "skin",
		items = {
			{ color = Color3.fromRGB(255, 224, 196), name = "Fair" },
			{ color = Color3.fromRGB(241, 194, 158), name = "Light" },
			{ color = Color3.fromRGB(214, 160, 120), name = "Tan" },
			{ color = Color3.fromRGB(170, 116, 80), name = "Brown" },
			{ color = Color3.fromRGB(116, 76, 52), name = "Deep" },
			{ color = Color3.fromRGB(253, 234, 141), name = "Classic Yellow" },
		},
	},
	{
		key = "Hair", label = "Hair", kind = "accessory", accessoryType = "Hair", optional = true,
		items = {
			{ id = 114587352965557, name = "White Messy Spiky" },
			{ id = 73146410386157, name = "Black Spiky Rock" },
			{ id = 96268528338080, name = "Messy Black & Blue" },
			{ id = 136040628690534, name = "Fluffy Messy" },
			{ id = 91359342577431, name = "Pink/Purple Anime" },
			{ id = 136634732604851, name = "Pink Spiky" },
			{ id = 83241302061887, name = "Rainbow Spiky" },
			{ id = 14375799544, name = "Red Pigtails" },
			{ id = 14625983094, name = "Spiky Bun Red" },
			{ id = 7193442167, name = "Pony Tail Black" },
			{ id = 451221329, name = "True Blue Hair" },
			{ id = 2956239660, name = "Long Red Hair" },
			{ id = 451220849, name = "Lavender Updo" },
			{ id = 63690008, name = "Pal Hair" },
			{ id = 3814474927, name = "Cool Side Shave" },
		},
	},
	{
		key = "Face", label = "Face", kind = "face",
		items = {
			{ id = 144075659, name = "Smile" },
			{ id = 7317793, name = "Good Intentioned" },
			{ id = 31117267, name = "Skeptic" },
			{ id = 12145366, name = "Freckles" },
			{ id = 7699174, name = "Silly Fun" },
			{ id = 10907551, name = "Dizzy" },
			{ id = 8329679, name = "Stitchface" },
			{ id = 7699193, name = "Frightful" },
		},
	},
	{
		key = "Shirt", label = "Shirt", kind = "shirt", optional = true,
		items = {
			{ id = 398633584, name = "Denim + White Hoodie" },
			{ id = 607785314, name = "Roblox Jacket" },
			{ id = 398635081, name = "Blue Plaid" },
			{ id = 398634295, name = "Starburst + Gray Jacket" },
			{ id = 144076358, name = "Motorcycle Shirt" },
			{ id = 382538059, name = "Green Jersey" },
			{ id = 3670737444, name = "Simple Pattern" },
		},
	},
	{
		key = "Pants", label = "Pants", kind = "pants", optional = true,
		items = {
			{ id = 398633812, name = "Black Jeans + White Shoes" },
			{ id = 398635338, name = "Ripped Skater Pants" },
			{ id = 144076760, name = "Dark Green Jeans" },
			{ id = 382538503, name = "Black Jeans + Sneakers" },
			{ id = 382537950, name = "Jean Shorts" },
			{ id = 398634487, name = "Light Jeans" },
		},
	},
	{
		key = "Jacket", label = "Jacket", kind = "accessory", accessoryType = "Jacket", layered = true, optional = true,
		items = {
			{ id = 7192553841, name = "Zip Hoodie Black" },
			{ id = 6984765766, name = "Zip Hoodie Orange" },
			{ id = 8648389231, name = "Zip Hoodie Teal" },
			{ id = 8648380153, name = "Trench Coat White" },
			{ id = 7192549218, name = "Leather Jacket" },
			{ id = 8516620262, name = "Hooded Jacket Gray" },
			{ id = 8516609675, name = "Denim Jacket" },
		},
	},
	{
		key = "Hat", label = "Hat", kind = "accessory", accessoryType = "Hat", optional = true,
		items = {
			{ id = 617605556, name = "Hood of Mystery" },
			{ id = 607702162, name = "Baseball Cap" },
			{ id = 48474313, name = "Red Cap" },
			{ id = 607700713, name = "Visor" },
		},
	},
	{
		key = "FaceAcc", label = "Glasses", kind = "accessory", accessoryType = "Face", optional = true,
		items = {
			{ id = 376527500, name = "Orange Shades" },
			{ id = 376526673, name = "Aviators" },
		},
	},
	{
		key = "Neck", label = "Neck", kind = "accessory", accessoryType = "Neck", optional = true,
		items = {
			{ id = 86414820275391, name = "White Scarf" },
			{ id = 99479237518424, name = "Black Scarf" },
			{ id = 376527115, name = "Jade Necklace" },
		},
	},
	{
		key = "Back", label = "Back", kind = "accessory", accessoryType = "Back", optional = true,
		items = {
			{ id = 118227979681148, name = "Azure Brick Backpack" },
		},
	},
	{
		key = "Waist", label = "Waist", kind = "accessory", accessoryType = "Waist", optional = true,
		items = {
			{ id = 17005228460, name = "Lightning Katana" },
			{ id = 140170846251010, name = "Chained Belt" },
		},
	},
	{
		key = "Aura", label = "Aura", kind = "accessory", accessoryType = "Shoulder", optional = true,
		items = {
			{ id = 14973080832, name = "Neon Crystal Aura" },
		},
	},
}

-- Look used when a player has never customized (index into each category's items; 0 = none)
AvatarCatalog.Default = { Skin = 2, Hair = 2, Face = 1, Shirt = 1, Pants = 1, Jacket = 0, Hat = 0, FaceAcc = 0, Neck = 0, Back = 0, Waist = 0, Aura = 0 }

function AvatarCatalog.getCategory(key: string)
	for _, c in AvatarCatalog.Categories do
		if c.key == key then
			return c
		end
	end
	return nil
end

-- Selections are stored by ITEM ID (not index) so reordering/adding items never breaks saved looks.
-- selection = { Hair = 114587352965557, Skin = 2 (skin uses index), ... }
function AvatarCatalog.isValid(key: string, value: any): boolean
	local c = AvatarCatalog.getCategory(key)
	if not c then
		return false
	end
	if value == 0 or value == nil then
		return c.optional == true
	end
	if c.kind == "skin" then
		return typeof(value) == "number" and c.items[value] ~= nil
	end
	for _, it in c.items do
		if it.id == value then
			return true
		end
	end
	return false
end

function AvatarCatalog.defaultSelection()
	local sel = {}
	for _, c in AvatarCatalog.Categories do
		local idx = AvatarCatalog.Default[c.key] or 0
		if c.kind == "skin" then
			sel[c.key] = math.max(idx, 1)
		elseif idx > 0 and c.items[idx] then
			sel[c.key] = c.items[idx].id
		else
			sel[c.key] = 0
		end
	end
	return sel
end

return AvatarCatalog
