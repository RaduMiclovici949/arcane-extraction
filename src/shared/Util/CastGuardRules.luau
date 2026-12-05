--!strict
-- 0.48 final acceptance (founder): clicking, selecting, inspecting or managing
-- spells in the inventory, the Spellbook or any other interface never casts.
-- Pure decision for client/Util/CastGuard (flag Ui048), called before
-- SpellController:TryCast. The server still validates every cast.
--   * a modal surface is open (the book, a station window, a sheet): no cast;
--   * the press landed on interface: a button or text box, or a solid panel
--     (background at most SolidBelow transparent) that does not cover the
--     whole screen. With the mouse locked to the centre (shift lock / first
--     person) the press is aimed at the world, so only the modal rule applies.

local CastGuardRules = {}

CastGuardRules.SolidBelow = 0.5
CastGuardRules.FullScreen = 0.9

export type Hit = {
	className: string,
	backgroundTransparency: number,
	sizeX: number,
	sizeY: number,
}

local INTERACTIVE = {
	TextButton = true,
	ImageButton = true,
	TextBox = true,
}

function CastGuardRules.isInterface(hit: Hit, viewX: number, viewY: number): boolean
	if INTERACTIVE[hit.className] then
		return true
	end
	if hit.backgroundTransparency > CastGuardRules.SolidBelow then
		return false
	end
	local full = hit.sizeX >= viewX * CastGuardRules.FullScreen and hit.sizeY >= viewY * CastGuardRules.FullScreen
	return not full
end

function CastGuardRules.blocked(
	modalOpen: boolean,
	mouseLocked: boolean,
	hits: { Hit },
	viewX: number,
	viewY: number
): boolean
	if modalOpen then
		return true
	end
	if mouseLocked then
		return false
	end
	for _, hit in hits do
		if CastGuardRules.isInterface(hit, viewX, viewY) then
			return true
		end
	end
	return false
end

return CastGuardRules
