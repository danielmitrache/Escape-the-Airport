--!strict
-- Per-room markings that depend on where in the run a room lands: the gate number over its door, and
-- the district's name where a district begins. Rooms keep their own door, textures and colours; the
-- district's look comes from its own rooms (Server/Rooms) and its light (client, DistrictLook).
-- Nothing is placed in front of the door: the client swings its leaves open, and anything standing
-- before them was left hanging in the air.
local RS = game:GetService("ReplicatedStorage")
local Revamp = require(RS.Shared.RunRevamp)
local Art = require(script.Parent.TerminalArt)
local RoomArt = {}

function RoomArt.Apply(room: Model, index: number, _seed: number)
	local district = Revamp.District(index)
	local tier = Revamp.DistrictIndex(index)
	local next = Revamp.District(index + 1)
	room:SetAttribute("District", district.Name)
	room:SetAttribute("DistrictStart", district.StartGate)
	room:SetAttribute("DistrictTier", tier)
	local door = room:FindFirstChild("Door") :: Model
	local panel = door.PrimaryPart :: BasePart
	door:SetAttribute("LeadsToDistrict", next.Name)

	local frame = Instance.new("Folder")
	frame.Name = "GateTrim"
	-- The gate number on the wall above the doorway, on the room's side.
	local inward = -(room:FindFirstChild("Exit") :: BasePart).CFrame.LookVector
	local top = panel.Position + Vector3.new(0, panel.Size.Y / 2 + 1.1, 0) + inward * (panel.Size.Z / 2 + 0.25)
	-- The door into a new district names it.
	local entering = next.StartGate == index + 1 and index + 1 > 1
	local recording = room:GetAttribute("ClosedCircuit") == true
	local header = Art.Part(frame, "GateHeader", Vector3.new(if entering or recording then 12 else 7, if recording then 2.2 else 1.5, 0.2), CFrame.lookAt(top, top + inward), Art.Ink)
	local title = Art.Text(header, if entering then `GATE {index + 1}  ·  {next.Name}` else `GATE {index + 1}`, if recording then Color3.fromRGB(224, 219, 192) else next.Color, "GateTitle", Enum.NormalId.Front)
	title.TextWrapped = true
	frame.Parent = room
end

-- The destination becomes known when the next template is selected. This is dynamic wayfinding,
-- like the gate number, and does not change the authored geometry of either room.
function RoomArt.SetDestination(room: Model, destination: Model)
	if room:GetAttribute("ClosedCircuit") ~= true then return end
	local trim = room:FindFirstChild("GateTrim")
	local title = trim and trim:FindFirstChild("GateTitle", true)
	if title and title:IsA("TextLabel") and destination:GetAttribute("Unrecorded") == true then
		title.Text = `GATE {destination:GetAttribute("RoomIndex")}\nUNRECORDED`
	end
end

return RoomArt
