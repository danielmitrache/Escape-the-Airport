--!strict
-- Sitting is a key press, not a touch. Seats no longer catch whoever walks into them; the client
-- asks through Remotes/RequestSit, and the server seats the player on the nearest free seat.
-- Standing up is the usual jump.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Seat

local SeatService = {}

local overlapParams: OverlapParams
local lastRequest: { [Player]: number } = {}

-- A seat seats whoever touches it; without touch events only Seat:Sit can seat anyone.
local function disableTouchSitting(root: Instance)
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("Seat") then
			descendant.CanTouch = false
		end
	end
end

local function findFreeSeat(position: Vector3): Seat?
	local best: Seat? = nil
	local bestDistance = math.huge
	for _, part in workspace:GetPartBoundsInRadius(position, Config.MaxDistance, overlapParams) do
		if part:IsA("Seat") and not part.Disabled and part.Occupant == nil then
			local distance = (part.Position - position).Magnitude
			if distance < bestDistance then
				best = part
				bestDistance = distance
			end
		end
	end
	return best
end

local function onSitRequest(player: Player)
	local now = os.clock()
	if now - (lastRequest[player] or 0) < Config.Cooldown then
		return
	end
	lastRequest[player] = now

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root or humanoid.SeatPart then
		return
	end
	if player:GetAttribute("Hidden") == true or player:GetAttribute("ExitBlackout") == true
		or player:GetAttribute("CoopDowned") == true then
		return
	end
	local seat = findFreeSeat(root.Position)
	if seat then
		seat:Sit(humanoid)
	end
end

function SeatService.Init()
	-- Rooms and wings are cloned from these, so their seats come out the same.
	disableTouchSitting(ServerStorage:WaitForChild("Rooms"))
	disableTouchSitting(ServerStorage:WaitForChild("Wings"))

	overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Include

	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("RequestSit") :: RemoteEvent
	remote.OnServerEvent:Connect(onSitRequest)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastRequest[player] = nil
	end)
end

function SeatService.Start()
	-- RunService creates it in its Init; every run's rooms and wings are inside.
	overlapParams.FilterDescendantsInstances = { workspace:WaitForChild("Runs") }
end

return SeatService
