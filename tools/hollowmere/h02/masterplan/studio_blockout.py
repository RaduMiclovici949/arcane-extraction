"""Masterplan review in Studio: emit Luau that builds the plan massing (parts + wedge gables) on the H01v2 preview
during a playtest. Review only: run in the Server datamodel of a play session; nothing is saved to the place.

python -I -X utf8 tools/hollowmere/h02/masterplan/studio_blockout.py <plan.json> > blockout.luau
"""
import json
import math
import sys

plan = json.load(open(sys.argv[1], encoding="utf-8"))
P = []  # ("b", x, y, z, w, h, d, yaw, rgb, mat) | ("r", x, y, z, along, across, rise, yaw, along_front, rgb)
STOREY = 9.0
PLASTER, STONE, SLATE, TIMBER, TILE, THATCH, BRICK, HEDGE = ((222, 212, 190), "SmoothPlastic"), ((150, 146, 138), "Slate"), \
    ((78, 84, 98), "Slate"), ((92, 72, 56), "Wood"), ((150, 84, 64), "Slate"), ((176, 150, 96), "Grass"), \
    ((156, 92, 72), "Brick"), ((70, 98, 58), "Grass")


def loc(c, yaw, u, n):
    return (c[0] + math.cos(yaw) * u - math.sin(yaw) * n, c[1] + math.sin(yaw) * u + math.cos(yaw) * n)


def box(c, y0, w, h, d, yaw, m):
    P.append(("b", c[0], y0 + h / 2, c[1], w, h, d, yaw, m[0], m[1]))


def roof(c, y0, w, d, yaw, pitch, m, along_front=True, over=1.2):
    a, b = (w + 2 * over, d + 2 * over) if along_front else (d + 2 * over, w + 2 * over)
    P.append(("r", c[0], y0, c[1], a, b, (b / 2) * math.tan(math.radians(pitch)), yaw, along_front, m[0]))


for p in plan["plots"]:
    c, yaw, w, d, y0, pid = p["centre"], p["yaw"], p["w"], p["d"], p["floor_y"], p["id"]
    box(c, y0 - 2 - p["fill_studs"], w + 0.6, 2 + p["fill_studs"], d + 0.6, yaw, STONE)
    if pid == "P01":  # island hall: arcade on all four sides, core, vault slab, hall above, hipped roof, balcony
        for sn in (-1, 1):
            for k in range(5):
                box(loc(c, yaw, -w / 2 + 1 + k * (w - 2) / 4, sn * (d / 2 - 0.7)), y0, 1.4, 8, 1.4, yaw, STONE)
        for su in (-1, 1):
            for k in range(1, 6):
                box(loc(c, yaw, su * (w / 2 - 0.7), -d / 2 + 0.7 + k * (d - 1.4) / 6), y0, 1.4, 8, 1.4, yaw, STONE)
        box(c, y0, w - 8, 8, d - 10, yaw, STONE)
        box(c, y0 + 7.4, w, 1.2, d, yaw, STONE)
        box(c, y0 + 8.6, w - 1, 8, d - 1, yaw, PLASTER)
        roof(c, y0 + 16.6, w - 1, d - 1, yaw, 48, SLATE, along_front=False)
        box(loc(c, yaw, 0, -d / 2 - 1.2), y0 + 9, 8, 0.6, 2.4, yaw, TIMBER)
    elif pid == "P02":
        box(c, y0, w, 18, d, yaw, STONE)
        roof(c, y0 + 18, w, d, yaw, 40, SLATE)
        for u in (-w / 2 + 2.5, w / 2 - 2.5):
            box(loc(c, yaw, u, -2), y0 + 18, 2, 9, 2, yaw, STONE)
        for (u, n, ww, dd) in ((0, -d / 2 - 9, w + 2, 0.8), (-w / 2 - 1, -d / 2 - 4.5, 0.8, 9), (w / 2 + 1, -d / 2 - 4.5, 0.8, 9)):
            box(loc(c, yaw, u, n), y0 - 1.5, ww, 3, dd, yaw, STONE)
    elif pid == "P03":
        box(c, y0, w, 8, d, yaw, STONE)
        roof(c, y0 + 8, w, d, yaw, 30, SLATE)
    elif pid == "P04":
        box(c, y0, w, STOREY, d, yaw, PLASTER)
        box(loc(c, yaw, 0, 1.0), y0 + STOREY, w + 0.6, STOREY - 1, d + 1.5, yaw + 0.03, PLASTER)
        roof(loc(c, yaw, 0, 1.0), y0 + 2 * STOREY - 1, w + 0.6, d + 1.5, yaw + 0.03, 55, TILE, along_front=False)
        box(loc(c, yaw, -2, -d / 2 - 4), y0, 8, 6, 7, yaw, BRICK)
        box(loc(c, yaw, -2, -d / 2 - 5), y0 + 6, 2, 14, 2, yaw, BRICK)
    elif pid == "P05":
        box(c, y0, w, STOREY, d, yaw, STONE)
        box(c, y0 + STOREY, w, 2 * STOREY, d, yaw, PLASTER)
        roof(c, y0 + 3 * STOREY, w, d, yaw, 58, SLATE, along_front=False)
        box(loc(c, yaw, w / 2 + 1.2, 1), y0, 2.4, STOREY, 7, yaw, TIMBER)
        box(loc(c, yaw, 0, d / 2 + 0.8), y0 + STOREY + 1, w - 3, 5, 1.8, yaw, TIMBER)
    elif pid == "P06":
        box(c, y0, w, 16, d, yaw, PLASTER)
        roof(c, y0 + 16, w, d, yaw, 48, THATCH)
        for (u, n, ww, dd) in ((0, -d / 2 - 10, w, 0.8), (-w / 2, -d / 2 - 5, 0.8, 10), (w / 2, -d / 2 - 5, 0.8, 10)):
            box(loc(c, yaw, u, n), y0 - 0.5, ww, 3.5, dd, yaw, STONE)
        box(loc(c, yaw, -1, -d / 2 - 5), y0, w - 5, 1.2, 6, yaw, HEDGE)
    elif pid == "P07":
        box(c, y0, w, 8, d, yaw, STONE)
        roof(c, y0 + 8, w, d, yaw, 35, SLATE)
        box(loc(c, yaw, -w / 2 + 2, -2), y0 + 8, 3, 14, 3, yaw, STONE)
        box(loc(c, yaw, -w / 2 - 4, 0), y0 + 7, 7, 0.6, d - 2, yaw, SLATE)
    elif pid == "P08":
        box(c, y0, w, STOREY, d, yaw, STONE)
        box(loc(c, yaw, 0, 0.8), y0 + STOREY, w, 2 * STOREY - 2, d + 1.6, yaw, PLASTER)
        roof(loc(c, yaw, 0, 0.8), y0 + 3 * STOREY - 2, w, d + 1.6, yaw, 55, SLATE, along_front=False)
    elif pid == "P09":
        box(c, y0, w, 9, d, yaw, PLASTER)
        roof(c, y0 + 9, w, d, yaw, 50, SLATE)
        box(loc(c, yaw, -w / 2 - 1, 0), y0, 2.6, 22, 5, yaw, STONE)
    elif pid in ("P11", "P12"):
        box(c, y0, w, STOREY, d, yaw, STONE)
        box(loc(c, yaw, 0, 0.6), y0 + STOREY, w, STOREY - 1, d + 1.2, yaw, PLASTER)
        roof(loc(c, yaw, 0, 0.6), y0 + 2 * STOREY - 1, w, d + 1.2, yaw, 52, SLATE if pid == "P12" else TILE,
             along_front=pid == "P12")
        box(loc(c, yaw, w / 2 - 1.5, -d / 4), y0, 2, 22, 2, yaw, STONE)
    elif pid == "P13":
        box(c, y0, w, 2 * STOREY - 2, d, yaw, STONE)
        roof(c, y0 + 2 * STOREY - 2, w, d, yaw, 56, TILE, along_front=False)
    elif pid == "P10":
        box(c, y0, w, 18, d, yaw, STONE)
        roof(c, y0 + 18, w, d, yaw, 45, SLATE)
        t = loc(c, yaw, 0, d / 2 - 3)
        box(t, y0, 6, 34, 6, yaw, STONE)
        roof(t, y0 + 34, 6, 6, yaw, 68, SLATE, over=0.4)
    if p.get("base") == "undercroft":
        box(loc(c, yaw, 0, -d / 4), y0 - STOREY, w, STOREY, d / 2, yaw, STONE)
    if p.get("base") == "podium":
        box(c, y0 - 2 - p["fill_studs"], w + 8, 2 + p["fill_studs"], d + 8, yaw, STONE)
        box(loc(c, yaw, 0, d / 2 + 6), y0 - 1.2, w - 6, 1.2, 4, yaw, STONE)
for mk in plan["marks"]:
    x, z = mk["at"]
    if mk["label"] == "well":
        P.append(("b", x, 34.7, z, 3.4, 2.4, 3.4, 0.0, (150, 146, 138), "Slate"))
        P.append(("b", x, 39.3, z, 4.4, 0.6, 4.4, 0.4, (78, 84, 98), "Slate"))
        for dx in (-1.4, 1.4):
            P.append(("b", x + dx, 37.5, z, 0.4, 3.2, 0.4, 0.0, (92, 72, 56), "Wood"))
    elif mk["label"] == "market stalls":
        for r, dz in enumerate((-7, 0, 7)):
            for k in range(3):  # between the Weighhouse arcade (x 128) and the Town Hall steps (x 148)
                sx, sz = x - 5 + k * 5.5 + (r % 2) * 1.5, z + dz + (k - 1) * 0.6
                P.append(("b", sx, 40.5 + 4.2, sz, 4.4, 0.4, 3.2, 0.08 * (k - r), (150, 84, 64) if (r + k) % 2 else (222, 212, 190), "Fabric"))
                P.append(("b", sx, 40.5 + 0.5, sz, 3.8, 1.0, 1.4, 0.08 * (k - r), (92, 72, 56), "Wood"))

out = ["local items = {"]
for e in P:
    if e[0] == "b":
        _, x, y, z, w, h, d, yaw, rgb, m = e
        out.append(f'\t{{"b",{x:.2f},{y:.2f},{z:.2f},{w:.2f},{h:.2f},{d:.2f},{yaw:.4f},{rgb[0]},{rgb[1]},{rgb[2]},"{m}"}},')
    else:
        _, x, y, z, a, b, rise, yaw, af, rgb = e
        out.append(f'\t{{"r",{x:.2f},{y:.2f},{z:.2f},{a:.2f},{b:.2f},{rise:.2f},{yaw:.4f},{"true" if af else "false"},{rgb[0]},{rgb[1]},{rgb[2]}}},')
out.append("}")
out.append('''local root = workspace:FindFirstChild("Hollowmere Landscape Preview")
local old = workspace:FindFirstChild("Masterplan Blockout (review)")
if old then old:Destroy() end
local f = Instance.new("Folder")
f.Name = "Masterplan Blockout (review)"
local Y = Vector3.yAxis
local function basis(yaw)
	local u = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
	return u, u:Cross(Y) -- vZ = out of the door
end
for _, e in items do
	if e[1] == "b" then
		local p = Instance.new("Part")
		p.Anchored = true
		p.Size = Vector3.new(e[5], e[6], e[7])
		local u = basis(e[8])
		p.CFrame = CFrame.fromMatrix(Vector3.new(e[2], e[3], e[4]), u, Y)
		p.Color = Color3.fromRGB(e[9], e[10], e[11])
		p.Material = Enum.Material[e[12]]
		p.TopSurface = Enum.SurfaceType.Smooth
		p.Parent = f
	else
		local u, n = basis(e[8])
		local a = if e[9] then u else n
		local across = a:Cross(Y)
		for _, sgn in { 1, -1 } do
			local w = Instance.new("WedgePart")
			w.Anchored = true
			w.Size = Vector3.new(e[5], e[7], e[6] / 2)
			local c = Vector3.new(e[2], e[3] + e[7] / 2, e[4]) + across * sgn * e[6] / 4
			w.CFrame = CFrame.fromMatrix(c, a * sgn, Y)
			w.Color = Color3.fromRGB(e[10], e[11], e[12])
			w.Material = Enum.Material.Slate
			w.Parent = f
		end
	end
end
f.Parent = workspace
-- review only: hide the H01v2 placeholder massing inside the plan window and park the preview cottage
local hidden = 0
if root then
	local m = root:FindFirstChild("H01Massing")
	if m then
		for _, b in m:GetDescendants() do
			if b:IsA("BasePart") then
				local q = b.Position
				if q.X > 20 and q.X < 185 and q.Z > -275 and q.Z < -150 then
					b.Transparency = 1
					b.CanCollide = false
					hidden += 1
				end
			end
		end
	end
	local cot = root:FindFirstChild("Cottage H02 (preview)")
	if cot then cot:PivotTo(cot:GetPivot() + Vector3.new(0, -400, 0)) end
end
return `blockout parts {#f:GetChildren()}, massing hidden {hidden}`''')
sys.stdout.write("\n".join(out) + "\n")
