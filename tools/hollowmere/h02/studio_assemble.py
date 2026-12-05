"""Generate the Studio assembly Luau for the H02 cottage from the export layout JSON.

python -X utf8 tools/hollowmere/h02/studio_assemble.py art/export/H02_Cottage_v005.layout.json > <out>.luau
Run the output with execute_luau (Edit) after ServerStorage.Cottage holds the scaled, re-pivoted MeshParts
(import 1 glTF unit = 1 stud, turned 180 deg about Y; scale 1/0.28; pivot = floor centre, door +Z).
"""
import json
import sys

d = json.load(open(sys.argv[1], encoding="utf-8"))


def v(a):
    return f"Vector3.new({a[0]:.3f}, {a[1]:.3f}, {a[2]:.3f})"


out = ["local m = game:GetService(\"ServerStorage\").Cottage", "local P = m:GetPivot()", "local made = {}"]
out.append("""for _, p in m:GetChildren() do
\tif p:IsA("MeshPart") then
\t\tp.Anchored = true
\t\tp.CanCollide = false
\t\tp.CanTouch = false
\t\tp.CanQuery = false
\t\tp.CollisionFidelity = Enum.CollisionFidelity.Box
\t\tp.CastShadow = true
\tend
end
-- the art door: a solid, queryable leaf that swings on its left hinge; its fittings ride along
local door = m.Door
door.CanCollide = true
door.CanQuery = true
m.DoorIron.Parent = door
door:SetAttribute("SwingDegrees", 95)
door:SetAttribute("HingeOffset", door.CFrame:PointToObjectSpace(P:PointToWorldSpace(Vector3.new(-2.95, 4.475, 10.3))))
local function part(name, c, size, rx)
\tlocal q = Instance.new("Part")
\tq.Name = name
\tq.Anchored = true
\tq.Size = size
\tq.CFrame = P * CFrame.new(c) * CFrame.Angles(rx or 0, 0, 0)
\tq.TopSurface = Enum.SurfaceType.Smooth
\tq.BottomSurface = Enum.SurfaceType.Smooth
\tq.Parent = m
\treturn q
end""")
def r3(a):
    return "{" + ",".join(f"{x:.3f}" for x in a) + "}"


out.append("local GLASS = {" + ",".join(
    f"{{'{'Window' if g['kind'] == 'Window' else 'Glass'}',{r3(g['c'])},{r3(g['size'])},{r3(g['right'])},{r3(g['up'])},{r3(g['back'])}}}"
    for g in d["glass"]) + "}")
out.append("local COLS = {" + ",".join(f"{{'{c['name']}',{r3(c['c'])},{r3(c['size'])},{c['rx']}}}" for c in d["colliders"]) + "}")
# Studio light levels: Blender values over-warm the room under the Hollowmere region grade (sat +0.12, warm tint);
# tuned in the H02 Studio review
STUDIO_LIGHT = {"HearthFire": (1.3, 20), "TableCandle": (0.5, 11), "ChamberCandle": (0.5, 11), "DoorLantern": (0.9, 16)}
for l in d["lights"]:
    if l["name"] in STUDIO_LIGHT:
        l["brightness"], l["range"] = STUDIO_LIGHT[l["name"]]
out.append("local LIGHTS = {" + ",".join(
    f"{{'{l['name']}',{r3(l['c'])},{r3(l['color'])},{l['brightness']},{l['range']},{'true' if l['flicker'] else 'false'}}}"
    for l in d["lights"]) + "}")
out.append("""local function V(t) return Vector3.new(t[1], t[2], t[3]) end
for _, g in GLASS do
	local q = part(g[1], V(g[2]), V(g[3]))
	q.CFrame = P * CFrame.fromMatrix(V(g[2]), V(g[4]), V(g[5]), V(g[6]))
	q.Material = Enum.Material.Glass
	q.Color = Color3.fromRGB(176, 204, 214)
	q.Transparency = 0.6
	q.CanCollide = g[1] == "Window" -- the climbable pane closes its gap in the wall colliders
	q.CanTouch = false
	q.CastShadow = false
end
for _, c in COLS do
	local q = part("Collider_" .. c[1], V(c[2]), V(c[3]), c[4])
	q.Transparency = 1
	q.CanTouch = false
	q.CastShadow = false
end
for _, l in LIGHTS do
	local q = part("Light_" .. l[1], V(l[2]), Vector3.new(0.4, 0.4, 0.4))
	q.Transparency = 1
	q.CanCollide = false
	q.CanTouch = false
	q.CanQuery = false
	q.CastShadow = false
	local L = Instance.new("PointLight")
	L.Color = Color3.fromRGB(l[3][1], l[3][2], l[3][3])
	L.Brightness = l[4]
	L.Range = l[5]
	L.Shadows = l[6]
	L.Parent = q
	if l[6] then
		local f = Instance.new("Fire")
		f.Size = 2.6
		f.Heat = 4
		f.Color = Color3.fromRGB(255, 150, 60)
		f.SecondaryColor = Color3.fromRGB(255, 80, 20)
		f.Parent = q
	end
end""")
out.append(f"""m:SetAttribute("ArtContainers", true)
m:SetAttribute("ArtSource", "{d['version']} tools/hollowmere/h02 (asset 82746184324906)")
local n = 0
for _ in m:GetDescendants() do n += 1 end
return "assembled descendants=" .. n""")
print("\n".join(out))
