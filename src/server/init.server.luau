--!strict
local Services = script:WaitForChild("Services")

local services = {
	require(Services:WaitForChild("RoomService") :: ModuleScript) :: any,
}

for _, service in services do
	service.Init()
end

for _, service in services do
	service.Start()
end
