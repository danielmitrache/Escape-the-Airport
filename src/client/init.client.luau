--!strict
local Controllers = script:WaitForChild("Controllers")

local controllers = {
	require(Controllers:WaitForChild("BoardUIController") :: ModuleScript) :: any,
	require(Controllers:WaitForChild("ExitFadeController") :: ModuleScript) :: any,
	require(Controllers:WaitForChild("AtmosphereController") :: ModuleScript) :: any,
	require(Controllers:WaitForChild("AnnouncementController") :: ModuleScript) :: any,
	require(Controllers:WaitForChild("KeycardController") :: ModuleScript) :: any,
	require(Controllers:WaitForChild("MalaiseController") :: ModuleScript) :: any,
	require(Controllers:WaitForChild("FlashlightController") :: ModuleScript) :: any,
	require(Controllers:WaitForChild("SeatController") :: ModuleScript) :: any,
	require(Controllers:WaitForChild("PizzaController") :: ModuleScript) :: any,
	require(Controllers:WaitForChild("CleanerController") :: ModuleScript) :: any,
	require(Controllers:WaitForChild("QueueController") :: ModuleScript) :: any,
	require(Controllers:WaitForChild("EndController") :: ModuleScript) :: any,
}

for _, controller in controllers do
	controller.Start()
end
