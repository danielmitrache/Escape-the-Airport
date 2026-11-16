--!strict
-- Reference rates exclude district difficulty, other equipment and carried luggage.
local Config = require(script.Parent.Config) :: any
local Preview = {}

local function number(value: number): string
	return (string.format("%.2f", value):gsub("0+$", ""):gsub("%.$", ""))
end

local function metrics(product: any, level: number): {{string}}
	local id, bonus = product.Id, product.PerLevel * level
	if id == "Battery" then
		return {{"Battery", number(Config.Flashlight.MaxBattery / Config.Flashlight.DrainPerSecond * (1 + bonus)), "s"}}
	elseif id == "Malaise" then
		local mult = math.max(0, 1 - bonus)
		return {
			{"Lit room", number(Config.Malaise.RisePerSecond * mult), " /s"},
			{"Dark room", number((Config.Malaise.RisePerSecond + Config.Malaise.DarkRisePerSecond) * mult), " /s"},
		}
	elseif id == "Respirator" then
		local removed = math.clamp(level, 0, #product.Prices) * product.SlowReliefPerLevel
		local speed = Config.Movement.RunWalkSpeed * (1 - (1 - Config.Purge.SpeedMult) * (1 - removed))
		return {
			{"Gas damage", number(Config.Purge.RisePerSecond * math.max(0, 1 - bonus)), " /s"},
			{"Speed", number(speed), " studs/s"},
		}
	elseif id == "Sensor" then
		local tier = Config.BlindSpot.SensorLevels[math.max(1, level)]
		return {
			{"Range", number(Config.BlindSpot.SensorBaseRange + bonus), " studs"},
			{"Error", number(tier.Jitter), " studs"},
			{"Approach alert", if level >= Config.BlindSpot.SensorWarnLevel then "ON" else "OFF", ""},
		}
	elseif id == "Delay" then
		return {
			{"Recharge time", number(math.max(Config.DelaySlip.MinCooldown, Config.DelaySlip.BaseCooldown - bonus)), "s"},
		}
	elseif id == "Adrenaline" then
		local index = math.clamp(level, 1, #Config.Adrenaline.Durations)
		return {
			{"Duration", number(Config.Adrenaline.Durations[index]), "s"},
			{"Recharge", number(Config.Adrenaline.Cooldowns[index]), "s"},
		}
	elseif id == "PackedLunch" then
		return {{"Slices at start", number(math.min(bonus, Config.Pizza.MaxCarried)), ""}}
	elseif id == "GhostSpace" then
		return {{"Ghost spaces", number(Config.Cell.Pads + bonus), ""}}
	elseif id == "Incubators" then
		return {{"Hatchers", number(Config.Cell.Machines + bonus), ""}}
	elseif id == "RackSpace" then
		return {{"Rack spots", number(Config.Cell.RackSpots + bonus), ""}}
	end
	return {{"Bonus", number(bonus), ""}}
end

function Preview.Text(product: any, level: number): string
	local lines = {}
	local unlocking = level == 0 and product.UnlockGate ~= nil
	local maxed = level >= #product.Prices
	local nextLevel = math.min(level + 1, #product.Prices)
	local current = metrics(product, level)
	local after = metrics(product, nextLevel)
	if unlocking then table.insert(lines, "Unlock Item") end
	for i, row in current do
		-- The top-level sensor warning is introduced only when the next level grants it.
		if product.Id == "Sensor" and i == 3 and nextLevel < Config.BlindSpot.SensorWarnLevel then continue end
		local value = if unlocking and product.Id ~= "Respirator" then after[i][2] elseif maxed or row[2] == after[i][2] then row[2] else `{row[2]} >>> {after[i][2]}`
		table.insert(lines, `{row[1]}: {value}{row[3]}`)
	end
	return table.concat(lines, "\n")
end

return Preview
