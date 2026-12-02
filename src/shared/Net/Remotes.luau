--!strict
-- Remote names, in one place. The server creates them (RemoteService); the
-- client waits for them. Every client->server remote is validated and rate
-- limited on the server; see server/Systems/RemoteService.

local Remotes = {}

Remotes.FOLDER_NAME = "Remotes"

-- Client -> server requests (RemoteFunction, returns { ok, err, ... }).
-- Value = rate-limit bucket in Config.RATE_LIMITS.
Remotes.Functions = table.freeze({
	Cast = "Cast",
	SubmitReel = "SubmitReel",
	AutoReel = "SubmitReel",
	CancelFishing = "Default",
	SellFish = "Sell",
	SellAll = "Sell",
	SetLocked = "Default",
	BuyRod = "Purchase",
	EquipRod = "Default",
	BuyBait = "Purchase",
	EquipBait = "Default",
	BuyBoat = "Purchase",
	UnlockZone = "Purchase",
	Travel = "Default",
	BuyCosmetic = "Purchase",
	EquipCosmetic = "Default",
	ClaimEventReward = "Purchase",
	GetLeaderboard = "Default",
})

-- Server -> client pushes (RemoteEvent).
Remotes.Events = table.freeze({
	StateChanged = true, -- (ClientState)
	Bite = true, -- (MiniGameParams)
	FishingEnded = true, -- (CatchPayload)
	WorldInfo = true, -- (WorldInfo: time, weather, events)
	Notify = true, -- (message: string)
})

return table.freeze(Remotes)
