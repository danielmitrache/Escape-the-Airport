--!strict
-- The server awards cash; the client uses the same formula to display its offer.
local Shared = script.Parent
local Config = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any
local CashPacks = {}

function CashPacks.Seconds(product: any): number
	if not product.Grant or not product.Grant.ProductionCash then return 0 end
	local reference = Config.Monetization.CashPackReference
	return reference.Hours * 3600 * product.Price / reference.Price * (product.Bonus or 1)
end

function CashPacks.Amount(product: any, perSecond: number): number
	if not (perSecond > 0 and perSecond < math.huge) then return 0 end
	local amount = math.floor(perSecond * CashPacks.Seconds(product))
	return if amount < math.huge then amount else 0
end

function CashPacks.Rate(player: Player): number
	local index = player:GetAttribute("CellIndex")
	local hangar = workspace:FindFirstChild("Hangar")
	local cells = hangar and hangar:FindFirstChild("Cells")
	local cell = cells and index and cells:FindFirstChild(`Cell_{index}`)
	if not cell or cell:GetAttribute("OwnerUserId") ~= player.UserId then return 0 end
	local rate = (cell:GetAttribute("MilesRate") :: number?) or 0
	return rate * Perks.Get(player, "MilesMult")
end

return CashPacks
