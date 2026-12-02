--!strict
-- Collection book bookkeeping: species caught, best weight, variants seen.
local Types = require(script.Parent.Parent.Types)

export type RecordResult = {
	newSpecies: boolean,
	newVariant: boolean,
	newRecord: boolean,
}

export type Completion = {
	caught: number,
	total: number,
	byRarity: { [string]: { caught: number, total: number } },
}

local Collection = {}

function Collection.record(
	collection: { [string]: Types.CollectionEntry },
	fishId: string,
	variant: string,
	weight: number,
	now: number
): RecordResult
	local entry = collection[fishId]
	if not entry then
		collection[fishId] = {
			caught = 1,
			bestWeight = weight,
			variants = { [variant] = true },
			firstCaughtAt = now,
		}
		return { newSpecies = true, newVariant = true, newRecord = true }
	end
	entry.caught += 1
	local newVariant = not entry.variants[variant]
	entry.variants[variant] = true
	local newRecord = weight > entry.bestWeight
	if newRecord then
		entry.bestWeight = weight
	end
	return { newSpecies = false, newVariant = newVariant, newRecord = newRecord }
end

function Collection.completion(
	collection: { [string]: Types.CollectionEntry },
	fishList: { Types.FishDef }
): Completion
	local result: Completion = { caught = 0, total = 0, byRarity = {} }
	for _, fish in fishList do
		local bucket = result.byRarity[fish.rarity]
		if not bucket then
			bucket = { caught = 0, total = 0 }
			result.byRarity[fish.rarity] = bucket
		end
		bucket.total += 1
		result.total += 1
		if collection[fish.id] then
			bucket.caught += 1
			result.caught += 1
		end
	end
	return result
end

-- Fish that have a given variant id recorded.
function Collection.hasVariant(
	collection: { [string]: Types.CollectionEntry },
	fishId: string,
	variant: string
): boolean
	local entry = collection[fishId]
	return entry ~= nil and entry.variants[variant] == true
end

return Collection
