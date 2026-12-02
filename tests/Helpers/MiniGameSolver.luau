--!strict
-- Test helper: finds press times that win a mini-game. Lives in tests/ (not
-- ReplicatedStorage) so it is not handed to clients as a ready-made bot.
local MiniGame = require(Shared.Logic.MiniGame)
local Types = require(Shared.Types)

local MiniGameSolver = {}

function MiniGameSolver.solve(p: Types.MiniGameParams, step: number?): { number }?
	local dt = step or 0.01
	local presses = {}
	local t = 0
	local lastCounted = -math.huge
	while t <= p.duration and #presses < p.requiredHits do
		if t - lastCounted >= MiniGame.HIT_COOLDOWN and MiniGame.isHit(p, t) then
			table.insert(presses, t)
			lastCounted = t
		end
		t += dt
	end
	if #presses < p.requiredHits then
		return nil
	end
	return presses
end

return MiniGameSolver
