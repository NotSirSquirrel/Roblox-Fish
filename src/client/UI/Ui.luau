--!strict
-- Tiny declarative helper for building UI in code, plus common pieces
-- (rounded panels, buttons with tweened feedback, labels).
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local Ui = {}

-- create("Frame", { Size = ..., [children] = { ... } })
function Ui.create(className: string, props: { [any]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	local parent = nil
	for key, value in (props or {}) :: { [any]: any } do
		if key == "Parent" then
			parent = value
		else
			(inst :: any)[key] = value
		end
	end
	for _, child in (children or {}) :: { Instance } do
		child.Parent = inst
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function Ui.corner(radius: UDim?): UICorner
	return Ui.create("UICorner", { CornerRadius = radius or Theme.Corner })
end

function Ui.stroke(color: Color3?, thickness: number?): UIStroke
	return Ui.create("UIStroke", {
		Color = color or Theme.Stroke,
		Thickness = thickness or 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Ui.padding(px: number): UIPadding
	local u = UDim.new(0, px)
	return Ui.create(
		"UIPadding",
		{ PaddingTop = u, PaddingBottom = u, PaddingLeft = u, PaddingRight = u }
	)
end

function Ui.list(
	direction: Enum.FillDirection?,
	gap: number?,
	align: Enum.HorizontalAlignment?
): UIListLayout
	return Ui.create("UIListLayout", {
		FillDirection = direction or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, gap or 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
	})
end

function Ui.label(props: { [any]: any }): TextLabel
	local base = {
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextColor3 = Theme.Text,
		TextScaled = false,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
	}
	for k, v in props do
		base[k] = v
	end
	return Ui.create("TextLabel", base)
end

function Ui.panel(props: { [any]: any }, children: { Instance }?): Frame
	local base = {
		BackgroundColor3 = Theme.Panel,
		BorderSizePixel = 0,
	}
	for k, v in props do
		base[k] = v
	end
	local frame = Ui.create("Frame", base, children)
	Ui.corner().Parent = frame
	return frame
end

function Ui.tween(
	inst: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
): Tween
	local tween = TweenService:Create(
		inst,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out),
		goal
	)
	tween:Play()
	return tween
end

-- A rounded text button that squishes when pressed. onClick is debounced.
function Ui.button(props: { [any]: any }, onClick: () -> ()): TextButton
	local base = {
		BackgroundColor3 = Theme.Accent,
		AutoButtonColor = false,
		Font = Theme.Font,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 20,
		Size = UDim2.fromOffset(140, 44),
		BorderSizePixel = 0,
	}
	for k, v in props do
		base[k] = v
	end
	local button: TextButton = Ui.create("TextButton", base)
	Ui.corner(Theme.SmallCorner).Parent = button
	local scale = Ui.create("UIScale", { Parent = button })
	local busy = false
	button.MouseEnter:Connect(function()
		Ui.tween(scale, 0.12, { Scale = 1.05 })
	end)
	button.MouseLeave:Connect(function()
		Ui.tween(scale, 0.12, { Scale = 1 })
	end)
	button.Activated:Connect(function()
		if busy then
			return
		end
		busy = true
		scale.Scale = 0.92
		Ui.tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
		task.spawn(function()
			local ok, err = pcall(onClick :: any)
			if not ok then
				warn("[Ui] button handler failed: " .. tostring(err))
			end
			busy = false
		end)
	end)
	return button
end

function Ui.clear(container: Instance)
	for _, child in container:GetChildren() do
		if
			not child:IsA("UIListLayout")
			and not child:IsA("UIGridLayout")
			and not child:IsA("UIPadding")
		then
			child:Destroy()
		end
	end
end

return Ui
