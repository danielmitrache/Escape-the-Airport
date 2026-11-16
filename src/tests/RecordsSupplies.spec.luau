--!strict
-- The factory executes the production room-generated callbacks, with only lock/darkness scheduling disabled.
return function(factory: any, template: Model): any
	local results = {}
	local keyGenerated, itemsGenerated = factory()
	for _, seed in {1, 18, 749221635} do
		for _, players in {1, 4} do
			local room = template:Clone()
			room:PivotTo(CFrame.new(0, 6000, 0) * CFrame.Angles(0, seed % 4 * math.pi / 2, 0))
			local run: any = {players = table.create(players, {}), data = {
				Items = {rng = Random.new(seed), pizzaRng = Random.new(seed + 10),
					pizzaSections = {[26] = {players = players, stops = {}}}},
				Keycards = {masterBag = {rng = Random.new(seed + 14), red = 100, black = 0,
					fullRed = 100, fullBlack = 0}, masterPointRng = Random.new(seed + 15)},
			}}
			keyGenerated(room, 31, run)
			itemsGenerated(room, 31, run)
			local keys, batteries, pizzas = 0, 0, 0
			for _, child in room:GetChildren() do
				if child.Name == "MasterKey" then keys += 1
				elseif child.Name == "Battery" then batteries += 1
				elseif child.Name == "PizzaSlice" then pizzas += 1 end
			end
			assert(keys == 1, "Guaranteed master key missing or duplicated by random draw")
			assert(batteries == 1, "Guaranteed battery missing or duplicated by random roll")
			assert(pizzas == players, "Guaranteed pizza must supply each player without a scheduled stop")
			for _, name in {"MasterKey", "Battery_UnderStairs", "Pizza_UnderStairs"} do
				local p = room.Spawns:FindFirstChild(name) :: Attachment
				local localPos = assert(room.PrimaryPart).CFrame:PointToObjectSpace(p.WorldPosition)
				local z = if name == "Pizza_UnderStairs" then -57 else -62
				assert(math.abs(localPos.Z - z) < 0.001 and localPos.X > 12 and localPos.X < 20, "Supply marker moved out from under stairs")
			end
			table.insert(results, {seed = seed, players = players, keys = keys, batteries = batteries, pizzas = pizzas})
			room:Destroy()
			task.wait()
		end
	end
	-- A room without the authored master-key point still obeys its normal black-ball draw.
	local ordinary = template:Clone()
	ordinary.Spawns.MasterKey:Destroy()
	keyGenerated(ordinary, 31, {data = {Keycards = {masterBag = {rng = Random.new(3), red = 0, black = 100}}}})
	assert(not ordinary:FindFirstChild("MasterKey"), "Guaranteed key leaked into an ordinary room")
	ordinary:Destroy()
	return results
end
