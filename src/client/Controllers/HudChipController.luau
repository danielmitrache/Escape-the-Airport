--!strict
-- HUD labels drawn as chips (a dark rounded backing with a stroke, tagged HudChip in Studio) show
-- the backing only while they have something to say: the keycard and master key lines, for one,
-- are empty most of the run, and an empty chip reads as a broken one.

local CollectionService = game:GetService("CollectionService")

local TAG = "HudChip"

local HudChipController = {}

local function watch(instance: Instance)
	if not (instance:IsA("TextLabel") or instance:IsA("TextButton")) then
		return
	end
	local label = instance :: TextLabel
	-- The designed look, read once from Studio.
	local backing = label.BackgroundTransparency
	local stroke = label:FindFirstChildOfClass("UIStroke")
	local function sync()
		local empty = label.Text == ""
		label.BackgroundTransparency = if empty then 1 else backing
		if stroke then
			stroke.Enabled = not empty
		end
	end
	label:GetPropertyChangedSignal("Text"):Connect(sync)
	sync()
end

function HudChipController.Start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(watch)
	for _, instance in CollectionService:GetTagged(TAG) do
		watch(instance)
	end
end

return HudChipController
