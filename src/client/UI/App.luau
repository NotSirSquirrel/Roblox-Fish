--!strict
-- Shared handle passed to every screen: open windows, show toasts, talk to
-- the server. Filled in by Controllers/UIController.
local Types =
	require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Types"))

export type App = {
	gui: Frame, -- full-screen root inside the ScreenGui (scaled by UIScale)
	openWindow: (name: string) -> (),
	closeWindows: () -> (),
	toast: (message: string, color: Color3?) -> (),
	request: (name: string, ...any) -> { [string]: any },
	state: () -> Types.ClientState?,
}

return nil
