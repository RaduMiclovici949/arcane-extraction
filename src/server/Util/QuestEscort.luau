--!strict
local Body = require(script.Parent.Parent.Enemies.Body)
local MovementGuard = require(script.Parent.MovementGuard)
local Escorts = {}
local running: { [string]: Model } = {}

function Escorts.start(
	player: Player,
	instanceId: string,
	req: any,
	origin: BasePart,
	arrival: BasePart,
	stillActive: () -> boolean,
	onArrival: () -> ()
)
	if running[instanceId] or (origin.Position - arrival.Position).Magnitude < 12 then
		return
	end
	local model, humanoid, root = Body.build(
		{ name = req.label, color = Color3.fromRGB(105, 144, 133), health = 120, walkSpeed = 11 },
		origin.Position
	)
	model:SetAttribute("QuestActor", req.route.actor)
	model.Parent = workspace
	root:SetNetworkOwner(nil)
	running[instanceId] = model
	task.spawn(function()
		local started = os.clock()
		while model.Parent and humanoid.Health > 0 and stillActive() and os.clock() - started < 180 do
			local character = player.Character
			local guide = character and character:FindFirstChild("HumanoidRootPart")
			local health = character and character:FindFirstChildOfClass("Humanoid")
			if not guide or not guide:IsA("BasePart") or not health or health.Health <= 0 then
				break
			end
			if MovementGuard.withinRange(player, root.Position, 24) then
				if MovementGuard.withinRange(player, arrival.Position, 9) then
					humanoid:MoveTo(arrival.Position)
					if (root.Position - arrival.Position).Magnitude < 6 then
						onArrival()
						break
					end
				elseif (root.Position - guide.Position).Magnitude > 5 then
					humanoid:MoveTo(guide.Position)
				end
			else
				humanoid:MoveTo(root.Position)
			end
			task.wait(0.35)
		end
		running[instanceId] = nil
		model:Destroy()
	end)
end
return table.freeze(Escorts)
