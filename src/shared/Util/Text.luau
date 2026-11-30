--!strict
-- Localized text lookup (Update 0.3 WP8). Text.format("Contracts.Complete",
-- { gold = 50 }) -> "Contract complete: +50 gold." A missing key returns the
-- key itself (visible in testing, never a crash); a missing placeholder
-- value leaves "{name}" in place.

local Strings = require(script.Parent.Parent.Config.Strings)

local Text = {}

Text.language = "en"

function Text.get(key: string): string
	local language = (Strings :: any)[Text.language] or Strings.en
	return language[key] or Strings.en[key] or key
end

function Text.format(key: string, values: { [string]: any }?): string
	local text = Text.get(key)
	if not values then
		return text
	end
	return (
		string.gsub(text, "{(%w+)}", function(name: string)
			local value = values[name]
			return if value ~= nil then tostring(value) else `\{{name}\}`
		end)
	)
end

return Text
