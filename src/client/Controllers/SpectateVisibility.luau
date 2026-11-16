--!strict
-- PlayerModule may leave the spectator's own body locally transparent after first person.
-- Keep that fallen body visible while hiding the followed avatar from its own eye position.
local Visibility = {}
export type State = { target: Model?, hidden: { [BasePart]: number }, own: { [BasePart]: number } }

function Visibility.New(): State
	return { target = nil, hidden = {}, own = {} }
end

local function restore(parts: { [BasePart]: number })
	for part, value in parts do if part.Parent then part.LocalTransparencyModifier = value end end
	table.clear(parts)
end

function Visibility.Follow(state: State, character: Model?)
	if character ~= state.target then
		restore(state.hidden)
		state.target = character
	end
	if character then
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") then
				if state.hidden[part] == nil then state.hidden[part] = part.LocalTransparencyModifier end
				part.LocalTransparencyModifier = 1
			end
		end
	end
end

function Visibility.ShowOwn(state: State, character: Model?)
	if not character then return end
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			if state.own[part] == nil then state.own[part] = part.LocalTransparencyModifier end
			part.LocalTransparencyModifier = 0
		end
	end
end

function Visibility.Clear(state: State)
	restore(state.hidden)
	restore(state.own)
	state.target = nil
end

return Visibility
