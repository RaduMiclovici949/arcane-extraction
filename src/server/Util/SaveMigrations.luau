--!strict
-- Save-data migrations (CODING.md §9). The save format stays with players
-- forever, so every change to Config/Data.Template:
--   1. bumps Template.DataVersion by 1, and
--   2. adds one step here: Steps[n] upgrades a save from version n to n+1
--      (rename / move / fill fields; adding a plain field with a default is
--      also handled by ProfileStore's Reconcile, but still gets a step,
--      even an empty one, so the version history stays complete).
-- tests/SaveData.spec.luau fails if the template's shape changes without
-- this, and records each version's shape.

export type Step = (data: any) -> ()

local Steps: { Step } = {
	-- [1] = function(data) ... end, -- v1 -> v2
}

local SaveMigrations = {}

SaveMigrations.Steps = Steps

-- Upgrades `data` in place to the newest version (#Steps + 1).
function SaveMigrations.run(data: any)
	local version = if typeof(data.DataVersion) == "number" then data.DataVersion else 1
	for step = version, #Steps do
		Steps[step](data)
	end
	data.DataVersion = #Steps + 1
end

return SaveMigrations
