--!strict
-- Slow, individual rises and falls layered with a small continuous bob.
local GhostFloat = {}
export type Motion = { seed: number, size: number, minimum: number, segment: number?, from: number?, to: number? }

function GhostFloat.New(model: Model): Motion
	local identity = `{model:GetAttribute("id") or model.Name}/{if model.Parent then model.Parent.Name else ""}`
	local seed = 0
	for i = 1, #identity do seed = (seed * 31 + string.byte(identity, i)) % 1000000007 end
	local scale = (model:GetAttribute("RarityScale") :: number?) or 1
	return { seed = seed, size = math.sqrt(scale), minimum = math.max(0.3, (model:GetAttribute("HoverClearance") :: number?) or 0) }
end

local function altitude(motion: Motion, segment: number): number
	return Random.new((motion.seed + segment * 7919) % 1000000007):NextNumber(0.15, 1.4)
end

function GhostFloat.Sample(motion: Motion, time: number): (number, CFrame)
	local clock = time + motion.seed % 90
	local segment = math.floor(clock / 9)
	if motion.segment ~= segment then
		motion.from = if motion.segment == segment - 1 then motion.to else altitude(motion, segment)
		motion.to = altitude(motion, segment + 1)
		motion.segment = segment
	end
	local alpha = clock % 9 / 9
	local eased = alpha * alpha * (3 - 2 * alpha)
	local slow = (motion.from :: number) + ((motion.to :: number) - (motion.from :: number)) * eased
	local phase = motion.seed % 6283 / 1000
	local bob = (math.sin(clock * 1.15 + phase) + 1) * 0.09 + (math.sin(clock * 0.73 + phase) + 1) * 0.04
	local lift = motion.minimum + (slow + bob) * motion.size
	local tilt = CFrame.Angles(math.sin(clock * 0.57 + phase) * 0.02, 0, math.sin(clock * 0.43 + phase) * 0.025)
	return lift, tilt
end

return GhostFloat
