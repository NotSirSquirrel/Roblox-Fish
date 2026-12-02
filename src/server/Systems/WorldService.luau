--!strict
-- Builds every zone at startup and answers spatial questions: which zone is
-- this point in, where does a zone spawn players.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local WorldBuilder = require(script.Parent.Parent.Util.WorldBuilder)

local WorldService = {}

local bounds: { [string]: WorldBuilder.ZoneBounds } = {}

function WorldService.init()
	local world = Instance.new("Folder")
	world.Name = "World"
	world.Parent = workspace
	for i, zone in Data.ZoneList do
		local ok, result = pcall(WorldBuilder.build, zone, world, i == 1)
		if ok then
			bounds[zone.id] = result
		else
			warn(`[WorldService] failed to build zone {zone.id}: {result}`)
		end
	end
end

function WorldService.start() end

-- Zone whose water contains the point (horizontal), with a margin.
function WorldService.zoneAtWater(point: Vector3, margin: number?): string?
	local m = margin or 0
	for id, b in bounds do
		local d = point - b.center
		if
			math.abs(d.X) <= b.halfX + m
			and math.abs(d.Z) <= b.halfZ + m
			and math.abs(point.Y - b.surfaceY) <= 6
		then
			return id
		end
	end
	return nil
end

function WorldService.bounds(zoneId: string): WorldBuilder.ZoneBounds?
	return bounds[zoneId]
end

function WorldService.spawnFor(zoneId: string): CFrame?
	local b = bounds[zoneId]
	return b and b.spawn
end

return WorldService
