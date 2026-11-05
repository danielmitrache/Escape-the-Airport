--!strict
local Services = script:WaitForChild("Services")

local services = {
	require(Services:WaitForChild("RoomService") :: ModuleScript) :: any,
	require(Services:WaitForChild("BoardService") :: ModuleScript) :: any,
	require(Services:WaitForChild("ExitService") :: ModuleScript) :: any,
	require(Services:WaitForChild("PowerService") :: ModuleScript) :: any,
	require(Services:WaitForChild("FlashlightService") :: ModuleScript) :: any,
	require(Services:WaitForChild("ItemService") :: ModuleScript) :: any,
	require(Services:WaitForChild("EntityService") :: ModuleScript) :: any,
}

for _, service in services do
	service.Init()
end

for _, service in services do
	service.Start()
end
