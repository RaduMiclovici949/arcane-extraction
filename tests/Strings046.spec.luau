--!strict
-- 0.46 WP16 MON.11: player-facing strings are centralized, English first and
-- localization-ready. Text lives in Config/Strings and is read through
-- Util/Text. This spec proves every key used in src exists, keys are unique,
-- placeholders are well formed, and the client controllers / windows and
-- server Notify calls gain no new inline literals (static source scan).

local fs = require("@lune/fs")

local function luauFiles(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			if name ~= "Packages" then
				luauFiles(path, out)
			end
		elseif string.sub(name, -5) == ".luau" then
			table.insert(out, path)
		end
	end
	return out
end

-- Text that a player would read: at least two letters outside {placeholders}.
local function isWords(text: string): boolean
	local stripped = string.gsub(text, "{[^}]*}", "")
	local _, letters = string.gsub(stripped, "%a", "")
	return letters >= 2
end

-- Deliberate inline literals that stay (documented, MON.11 allowlist):
-- none at present. Add "path|literal" entries here only with a reason.
local ALLOWLIST: { [string]: true } = {}

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Strings = Runtime.require("ReplicatedStorage/Shared/Config/Strings")
	local Text = Runtime.require("ReplicatedStorage/Shared/Util/Text")

	local files = luauFiles("src/server", luauFiles("src/client", luauFiles("src/shared", {})))

	describe("0.46 WP16 | MON.11 centralized strings", function()
		it("every Text key referenced in src exists in Config/Strings", function()
			local used, missing = 0, {}
			for _, path in files do
				local source = fs.readFile(path)
				for key in string.gmatch(source, 'Text%.get%("([%w%.]+)"%)') do
					used += 1
					if Strings.en[key] == nil then
						table.insert(missing, `{path}: {key}`)
					end
				end
				for key in string.gmatch(source, 'Text%.format%(%s*"([%w%.]+)"') do
					used += 1
					if Strings.en[key] == nil then
						table.insert(missing, `{path}: {key}`)
					end
				end
			end
			expect(table.concat(missing, "\n")).toBe("")
			expect(used >= 700).toBe(true)
		end)

		it("keys are unique, namespaced and every value is English text with well-formed placeholders", function()
			local source = fs.readFile("src/shared/Config/Strings.luau")
			-- 0.48 WP00: lane text files merged into Config/Strings
			for _, name in fs.readDir("src/shared/Config/Strings048") do
				source ..= "\n" .. fs.readFile(`src/shared/Config/Strings048/{name}`)
			end
			-- 0.49 (FA-0.49-02): and the 0.49 lane files (Config/Strings049)
			if fs.isDir("src/shared/Config/Strings049") then
				for _, name in fs.readDir("src/shared/Config/Strings049") do
					source ..= "\n" .. fs.readFile(`src/shared/Config/Strings049/{name}`)
				end
			end
			local seen, duplicates, count = {}, {}, 0
			for key in string.gmatch(source, '%["([^"]+)"%]%s*=') do
				count += 1
				if seen[key] then
					table.insert(duplicates, key)
				end
				seen[key] = true
				expect(string.find(key, "^[%a][%w]*%.[%w%.]+$") ~= nil).toBe(true)
			end
			expect(table.concat(duplicates, ", ")).toBe("")
			local live = 0
			for key, value in Strings.en do
				live += 1
				expect(typeof(value)).toBe("string")
				expect(seen[key]).toBe(true)
				-- every {placeholder} is a plain word so Text.format can fill it
				for inner in string.gmatch(value, "{([^}]*)}") do
					expect(string.find(inner, "^%w+$") ~= nil).toBe(true)
				end
			end
			expect(live).toBe(count)
		end)

		it("Text.format fills placeholders and keeps wording identical", function()
			expect(Text.format("Contracts.Complete", { gold = 50 })).toBe("Contract complete: +50 gold.")
			expect(Text.get("Crafting.NeedsGold")).toBe("Needs {gold} gold.")
			expect(Text.format("Crafting.NeedsGold", { gold = 120 })).toBe("Needs 120 gold.")
			expect(Text.get("No.Such.Key")).toBe("No.Such.Key")
		end)

		it("client controllers and windows set no inline literal label text", function()
			local offenders = {}
			local patterns = {
				"%.Text%s*=%s*([\"`'])(.-)%1",
				"%.PlaceholderText%s*=%s*([\"`'])(.-)%1",
				"Ui%.label%(%s*[%w_%.]+,%s*([\"`'])(.-)%1",
				"Ui%.button%(%s*[%w_%.]+,%s*([\"`'])(.-)%1",
			}
			for _, path in files do
				if string.sub(path, 1, 11) == "src/client/" then
					local source = fs.readFile(path)
					for _, pattern in patterns do
						for _, literal in string.gmatch(source, pattern) do
							if isWords(literal) and not ALLOWLIST[`{path}|{literal}`] then
								table.insert(offenders, `{path}: {literal}`)
							end
						end
					end
				end
			end
			expect(table.concat(offenders, "\n")).toBe("")
		end)

		it("server Notify messages come from Config/Strings, never inline literals", function()
			local offenders = {}
			for _, path in files do
				if string.sub(path, 1, 11) == "src/server/" then
					local source = fs.readFile(path)
					for _, pattern in
						{
							"Notify:FireClient%(%s*[%w_]+,%s*([\"`'])(.-)%1",
							"ctx%.notify%(%s*[%w_%.]+,%s*([\"`'])(.-)%1",
						}
					do
						for _, literal in string.gmatch(source, pattern) do
							if isWords(literal) and not ALLOWLIST[`{path}|{literal}`] then
								table.insert(offenders, `{path}: {literal}`)
							end
						end
					end
				end
			end
			expect(table.concat(offenders, "\n")).toBe("")
		end)
	end)
end
