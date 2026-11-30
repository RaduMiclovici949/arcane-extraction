--!strict
-- The controls and markings on the three authored stages of each discovery.
-- Inspect/trace inputs are physical locations. Dials retain individual settings.
type Stage = {
	site: string?,
	kind: string,
	controls: { string },
	answer: { number }?,
	clue: string?,
	token: string?,
	ebb: boolean?,
}
local function stage(
	kind: string,
	controls: { string },
	answer: { number }?,
	clue: string?,
	site: string?,
	token: string?
): Stage
	return { kind = kind, controls = controls, answer = answer, clue = clue, site = site, token = token }
end
local layouts: { [string]: { Stage } } = {
	["H.X1"] = {
		stage(
			"read",
			{ "Mill flood marks" },
			nil,
			"The lowest flood mark is reed, the middle is heron, the highest is crown.",
			"H.D04"
		),
		stage("sequence", { "Heron bell", "Crown bell", "Reed bell" }, { 3, 1, 2 }),
		stage("enter", { "Chapel bell alcove" }),
	},
	["H.X2"] = {
		stage(
			"sequence",
			{ "Millrace bend", "Upstream tally post", "Sill post" },
			{ 2, 1, 3 },
			"Follow the current from the upstream post."
		),
		stage("enter", { "Dry sill" }),
		stage("dials", { "Raft counterweight" }, { 3 }, "The grain tally shows three weights."),
	},
	["H.X3"] = {
		stage(
			"read",
			{ "Scarecrow sightline" },
			nil,
			"The scarecrow points from the tall field stone to the flat one and then the split one."
		),
		stage("sequence", { "Flat stone", "Split stone", "Tall stone" }, { 3, 1, 2 }),
		stage("fit", { "Round notch", "Split notch", "Square notch" }, { 2 }, "The displaced stone has a split base."),
	},
	["H.X4"] = {
		stage("take", { "Duplicate headstone dates" }, nil, "Copy 1861 and 1864 on the rubbing.", nil, "Grave rubbing"),
		stage(
			"fit",
			{ "1851 parcel", "1861–1864 parcel", "1870 parcel" },
			{ 2 },
			"Match the copied dates in the public map.",
			"H.D02"
		),
		stage("give", { "Cemetery keeper" }, nil, nil, nil, "Grave rubbing"),
	},
	["H.X5"] = {
		stage(
			"inspect",
			{ "Soup shelf", "Fish shelf", "Pie shelf" },
			nil,
			"The manor menu lists pie, soup, then fish."
		),
		stage("sequence", { "Soup plate", "Fish plate", "Pie plate" }, { 3, 1, 2 }),
		stage("enter", { "Servant recess" }),
	},
	["S.X1"] = {
		{
			kind = "read",
			controls = { "Submerged height line" },
			clue = "At ebb the left shutter reads 2, the right reads 3.",
			ebb = true,
		},
		stage("dials", { "Left backup shutter", "Right backup shutter" }, { 2, 3 }),
		stage("enter", { "Maintenance niche" }),
	},
	["S.X2"] = {
		stage(
			"inspect",
			{ "Large assay standard", "Small assay standard" },
			nil,
			"The practice coin displaces only the small pan."
		),
		stage("fit", { "Large pan", "Small pan" }, { 2 }),
		stage("read", { "Exposed tax mark" }),
	},
	["S.X3"] = {
		stage("inspect", { "Near guide mark", "Far guide mark" }, nil, "The two sightlines meet on shutter setting 3."),
		stage("dials", { "Lamp shutter" }, { 3 }),
		stage("take", { "Guidepost log" }, nil, nil, nil, "Log leaf"),
	},
	["S.X4"] = {
		stage(
			"take",
			{ "Wharf bond list" },
			nil,
			"Hook 2 is cancelled. Its replacement ticket bears the lowwater seal.",
			"S.D03",
			"Replacement ticket"
		),
		stage("fit", { "Highwater signal", "Lowwater signal", "Flood signal" }, { 2 }),
		stage("give", { "Numbered dry hook" }, nil, nil, nil, "Replacement ticket"),
	},
	["S.X5"] = {
		stage("read", { "Ramp zero mark" }, nil, "The old paint runs ochre to white to blue."),
		stage("sequence", { "Blue paint", "Ochre paint", "White paint" }, { 2, 3, 1 }),
		stage("dials", { "Public capstan" }, { 2 }, "Two turns lift the berth register."),
	},
	["M.X1"] = {
		stage("read", { "Pre-renovation card" }, nil, "Bay nine was filed between index notches 2 and 1."),
		stage("dials", { "Left shelf index", "Right shelf index" }, { 2, 1 }),
		stage("enter", { "Old reading nook" }),
	},
	["M.X2"] = {
		stage("inspect", { "Grid origin", "Doorway measure" }, nil, "Both bench gauges need three divisions."),
		stage("dials", { "Left bench gauge", "Right bench gauge" }, { 3, 3 }),
		stage("enter", { "Redundant sample recess" }),
	},
	["M.X3"] = {
		stage(
			"inspect",
			{ "Lower lookout", "Upper lookout" },
			nil,
			"Seen from below, the star is at azimuth 3, elevation 2."
		),
		stage("dials", { "Scope azimuth", "Scope elevation" }, { 3, 2 }),
		stage("read", { "Floor sight and winter chart" }),
	},
	["M.X4"] = {
		stage(
			"inspect",
			{ "First appointment copy", "Second appointment copy" },
			nil,
			"Vale served before Fen. Reed served last.",
			"M.D06"
		),
		stage("sequence", { "Fen initial", "Reed initial", "Vale initial" }, { 3, 1, 2 }),
		stage("read", { "Witness drawer" }),
	},
	["M.X5"] = {
		stage(
			"inspect",
			{ "Ice test pot", "Frost test pot", "Thaw test pot", "Steam test pot" },
			nil,
			"The relay runs from ice through frost and thaw to steam."
		),
		stage("sequence", { "Thaw line", "Steam line", "Ice line", "Frost line" }, { 3, 4, 1, 2 }),
		stage("take", { "Cold-side witness drawer" }, nil, nil, nil, "Apprentice witness list"),
	},
	["A.X1"] = {
		stage(
			"inspect",
			{ "Gate countermark", "Wave countermark", "Star countermark", "Leaf countermark" },
			nil,
			"The minutes seat Leaf, Gate, Wave, then Star."
		),
		stage("sequence", { "Gate seat", "Leaf seat", "Star seat", "Wave seat" }, { 2, 1, 4, 3 }),
		stage("read", { "Released minutes" }),
	},
	["A.X2"] = {
		stage(
			"inspect",
			{ "North return pipe", "East return pipe", "South return pipe", "West return pipe" },
			nil,
			"Pipe marks give North 1, East 3, South 2, West 1."
		),
		stage("dials", { "North valve", "East valve", "South valve", "West valve" }, { 1, 3, 2, 1 }),
		stage("take", { "Released seed log" }, nil, nil, nil, "Seed log"),
	},
	["A.X3"] = {
		stage(
			"inspect",
			{ "Near-shore mark", "Far-shore mark" },
			nil,
			"The two reflections overlap at the wave panel."
		),
		stage("fit", { "Crown panel", "Wave panel", "Leaf panel" }, { 2 }),
		stage("enter", { "Redundant span stair" }),
	},
	["A.X4"] = {
		stage(
			"inspect",
			{ "Founders' seal", "Public index" },
			nil,
			"The register orders the witnesses Ring, Span, Crown."
		),
		stage("sequence", { "Crown seal", "Ring seal", "Span seal" }, { 2, 3, 1 }),
		stage(
			"fit",
			{ "Serial 413", "Serial 314", "Serial 431" },
			{ 2 },
			"The unsealed charter carries serial 314. Register the matching public copy.",
			"A.D02"
		),
	},
	["A.X5"] = {
		stage("inspect", { "Hawser knot", "Return knot" }, nil, "The spare tag belongs on the far bollard."),
		stage("take", { "Spare line tag" }, nil, nil, nil, "Spare line tag"),
		stage("give", { "Far bollard and handoff log" }, nil, nil, nil, "Spare line tag"),
	},
}

local Puzzles = { layouts = layouts }
-- A completed step returns its original index. Incorrect input resets only the current control bank.
function Puzzles.input(save: any, id: string, step: number, control: number, ebb: boolean): (boolean, string)
	local spec = layouts[id] and layouts[id][step]
	if not spec or step ~= (save.step or 1) then
		return false, "Follow the previous clue first."
	end
	if spec.ebb and not ebb then
		return false, "The height line is underwater. Return at ebb."
	end
	local count = #spec.controls
	if control < 1 or control > count + (if spec.kind == "dials" then 1 else 0) then
		return false, ""
	end
	local answer: { number } = spec.answer or {}
	save.inputs = save.inputs or {}
	if spec.kind == "inspect" then
		save.inputs[tostring(control)] = true
		for i = 1, count do
			if not save.inputs[tostring(i)] then
				return false, "Observation recorded."
			end
		end
	elseif spec.kind == "sequence" then
		local nextIndex = (save.sequence or 0) + 1
		if answer[nextIndex] ~= control then
			save.sequence = 0
			return false, "The sequence reset. Check the markings."
		end
		save.sequence = nextIndex
		if nextIndex < #answer then
			return false, "Mark accepted."
		end
	elseif spec.kind == "fit" then
		if control ~= answer[1] then
			return false, "The marks do not match."
		end
	elseif spec.kind == "dials" then
		if control <= count then
			local key = tostring(control)
			save.inputs[key] = ((save.inputs[key] or 0) + 1) % 4
			return false, spec.controls[control] .. " now reads " .. tostring(save.inputs[key]) .. "."
		end
		for i, value in answer do
			if save.inputs[tostring(i)] ~= value then
				return false, "The settings are out of alignment."
			end
		end
	elseif spec.kind == "take" then
		save.token = spec.token
	elseif spec.kind == "give" then
		if save.token ~= spec.token then
			return false, "Bring the marked item first."
		end
		save.token = nil
	end
	save.step, save.inputs, save.sequence = step + 1, nil, nil
	return true, spec.clue or "The next passage is open."
end
return table.freeze(Puzzles)
