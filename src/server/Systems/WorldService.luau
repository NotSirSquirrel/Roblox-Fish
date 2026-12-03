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
	-- The default template's Baseplate sits exactly where the lakes go and
	-- hides the water. The world is generated, so it is not needed.
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		warn("[WorldService] Removed the template Baseplate (it covers the lakes).")
		baseplate:Destroy()
	end

	local world = Instance.new("Folder")
	world.Name = "World"
	world.Parent = workspace

	-- Land under every zone first, so they form one island.
	local minX, maxX, halfZ = math.huge, -math.huge, 0
	for _, zone in Data.ZoneList do
		local w = zone.world
		local hx = w.waterSize[1] / 2 + w.shoreWidth + WorldBuilder.RING
		local hz = w.waterSize[2] / 2 + w.shoreWidth + WorldBuilder.RING
		minX = math.min(minX, w.origin[1] - hx)
		maxX = math.max(maxX, w.origin[1] + hx)
		halfZ = math.max(halfZ, hz)
	end
	if #Data.ZoneList > 0 then
		local ok, err = pcall(
			WorldBuilder.buildLand :: any,
			minX,
			maxX,
			halfZ,
			Data.ZoneList[1].world.groundMaterial,
			world
		)
		if not ok then
			warn(`[WorldService] failed to build land: {err}`)
		end
	end

	for i, zone in Data.ZoneList do
		local ok, result = pcall(WorldBuilder.build, zone, world, i == 1)
		if ok then
			bounds[zone.id] = result
		else
			warn(`[WorldService] failed to build zone {zone.id}: {result}`)
		end
	end

	-- A gate between each zone and the next, at the seam between them.
	for i = 2, #Data.ZoneList do
		local prev = bounds[Data.ZoneList[i - 1].id]
		local cur = bounds[Data.ZoneList[i].id]
		if prev and cur then
			local seam = ((prev.center.X + prev.outerHalfX) + (cur.center.X - cur.outerHalfX)) / 2
			local ok, err =
				pcall(WorldBuilder.buildGate :: any, seam, halfZ, Data.ZoneList[i], world)
			if not ok then
				warn(`[WorldService] failed to build gate {Data.ZoneList[i].id}: {err}`)
			end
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

-- Zone whose land (any part of it, not just the water) contains the point.
-- Zones are laid out along X, so only X decides.
function WorldService.zoneAtPosition(point: Vector3): string?
	local best: string? = nil
	local bestDist = math.huge
	for id, b in bounds do
		local dx = math.abs(point.X - b.center.X)
		local dist = dx / b.outerHalfX -- < 1 inside this zone's land
		if dx <= b.outerHalfX + 4 and dist < bestDist then
			best = id
			bestDist = dist
		end
	end
	return best
end

function WorldService.bounds(zoneId: string): WorldBuilder.ZoneBounds?
	return bounds[zoneId]
end

function WorldService.spawnFor(zoneId: string): CFrame?
	local b = bounds[zoneId]
	return b and b.spawn
end

return WorldService
