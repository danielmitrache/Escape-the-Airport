--!strict
-- Moving a character somewhere else. A seated character is welded to its seat, and the seat is
-- anchored with its room, so moving the character as it is would drag the seat along.

-- While seated on an anchored seat the server owns the character; once freed, its client takes it
-- back and would send its old position over a move made right away. Called under a black screen.
local UNSEAT_SETTLE_SECONDS = 0.25

local Teleport = {}

-- Returns true if the character was seated.
function Teleport.Unseat(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if not humanoid or not seat then
		return false
	end
	-- Destroying the weld frees the character at once; Sit = false alone only takes effect later.
	local weld = seat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	humanoid.Sit = false
	return true
end

-- Yields briefly when the character has to get up first.
function Teleport.To(character: Model, destination: CFrame)
	if Teleport.Unseat(character) then
		task.wait(UNSEAT_SETTLE_SECONDS)
		if not character.Parent then
			return
		end
	end
	character:PivotTo(destination)
end

return Teleport
