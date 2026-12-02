--!strict
-- Every placeholder asset id in the game lives here so art can be swapped in
-- one place (Phase 4). A value of "" or "rbxassetid://0" means "no asset yet":
-- the UI falls back to a generated icon and the world builder to plain parts.

local AssetIds = {
	-- 2D fish icons, keyed by FishDef.icon
	FishIcons = {
		Default = "",
	} :: { [string]: string },

	-- UI images
	Ui = {
		Coin = "",
		Bag = "",
		Book = "",
		Shop = "",
		Upgrade = "",
		Event = "",
	} :: { [string]: string },

	-- Meshes (Phase 3 Blender exports replace the procedural parts)
	Meshes = {
		Rod = "",
		Bobber = "",
		Boat = "",
		Dock = "",
	} :: { [string]: string },

	Sounds = {
		Cast = "",
		Splash = "",
		Bite = "",
		Catch = "",
		Escape = "",
		Ambience = "",
	} :: { [string]: string },
}

function AssetIds.isSet(id: string?): boolean
	return id ~= nil and id ~= "" and id ~= "rbxassetid://0"
end

function AssetIds.fishIcon(key: string): string?
	local id = AssetIds.FishIcons[key]
	if AssetIds.isSet(id) then
		return id
	end
	return nil
end

return AssetIds
