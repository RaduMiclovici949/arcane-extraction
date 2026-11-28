--!strict
-- Run in Studio (Edit mode) via the MCP execute_luau tool. Prints the same
-- "files=N total=X" line as tools/studio-checksums.ps1 does for src/.
-- Equal lines = Studio's scripts match src/ exactly (use when Rojo isn't
-- connected and edits were mirrored into Studio by hand).
local roots = { game.ReplicatedStorage.Shared, game.ServerScriptService.Server, game.StarterPlayer.StarterPlayerScripts.Client }
local lines = {}
local function hash(s)
	local v = 0
	for i = 1, #s do
		v = (v * 31 + string.byte(s, i)) % 2147483647
	end
	return v
end
for _, root in roots do
	local list = root:GetDescendants()
	table.insert(list, root)
	for i, inst in list do
		if inst:IsA("LuaSourceContainer") then
			local src = inst.Source:gsub("\r\n", "\n")
			table.insert(lines, inst:GetFullName() .. "=" .. #src .. ":" .. hash(src))
		end
		if i % 20 == 0 then
			task.wait()
		end
	end
end
table.sort(lines)
return "files=" .. #lines .. " total=" .. hash(table.concat(lines, "\n"))
