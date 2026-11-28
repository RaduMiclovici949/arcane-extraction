--!strict
-- Tiny lifecycle loader used by both server and client bootstraps.
-- Every Service/Controller is a ModuleScript returning a table with
-- optional :Init() and :Start().
--   Init  -> set up own state, grab references to other modules. No yielding.
--   Start -> connect events, begin loops. Runs after ALL modules have Init'd.
-- This removes "who loads first" bugs, the #1 source of Roblox spaghetti.

local Loader = {}

export type Module = {
	Init: ((self: any, registry: { [string]: any }) -> ())?,
	Start: ((self: any) -> ())?,
	[any]: any,
}

function Loader.run(folder: Instance): { [string]: any }
	local registry: { [string]: any } = {}

	for _, child in folder:GetChildren() do
		if child:IsA("ModuleScript") then
			registry[child.Name] = require(child) :: any
		end
	end

	for name, module in registry do
		if module.Init then
			local ok, err = pcall(module.Init, module, registry)
			if not ok then
				warn(`[Loader] {name}:Init failed: {err}`)
			end
		end
	end

	for name, module in registry do
		if module.Start then
			task.spawn(function()
				local ok, err = pcall(module.Start, module)
				if not ok then
					warn(`[Loader] {name}:Start failed: {err}`)
				end
			end)
		end
	end

	return registry
end

return Loader
