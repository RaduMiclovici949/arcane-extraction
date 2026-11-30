--!strict
-- Run in an isolated committed snapshot with content tooling copied in.
local Runtime = require("../../tests/lib/Runtime")
Runtime.init("sourcemap.json")
local server = "ServerScriptService/Server/Util/"
local shared = "ReplicatedStorage/Shared/Util/"
local Items = Runtime.require(server .. "ItemLedger")
local Contribution = Runtime.require(server .. "Contribution")
local Ascension = Runtime.require(server .. "Ascension")
local Economy = Runtime.require(server .. "EconomyRules")
local Levels = Runtime.require(shared .. "Levels")
local Schedule = Runtime.require(shared .. "Schedule")

local noviceLevel, noviceXP = Levels.add(1, 0, Levels.xpToNext(1))
assert(noviceLevel == 2 and noviceXP == 0)
local item = { uid = "fixture-wand", id = "Wand", condition = 1 }
local from, to = { item }, {}
Items.moveAll(from, to)
assert(#from == 0 and #to == 1 and to[1].uid == "fixture-wand")
local job = Economy.newJob(10, 5)
assert(not Economy.claimJob(job, 14) and Economy.claimJob(job, 15) and not Economy.claimJob(job, 16))
assert(not Economy.propertyAllows("Visitor", "Store"))

local contribution = Contribution.new("fixture-encounter")
assert(Contribution.record(contribution, 42, 1))
assert(#Contribution.eligible(contribution, true) == 0)
Contribution.close(contribution, false)
assert(#Contribution.eligible(contribution, true) == 0)
assert(#Contribution.eligible(contribution, false) == 1)
assert(not Contribution.record(contribution, 43, 1))

local Saves = require("../../tests/fixtures/Saves")
local data = Saves.ByVersion[14]()
data.Level, data.XP, data.Gold = 100, 500, 100
data.Stash = { item }
data.Settlements = {}
data.Identity.Lineage = "Ashborn"
data.Quests.Done.Tutorial = 1
assert(Ascension.blocked(data, 1) ~= nil and Ascension.blocked(data, 0) == nil)
assert(Ascension.preview(data).lose.StashItems == 1)
Ascension.apply(data, 50)
assert(data.Level == 1 and data.Gold == 0 and #data.Stash == 0)
assert(data.Identity.Lineage == "Ashborn" and data.Quests.Done.Tutorial)
local rows = {
	{ at = "07:00", activity = "work", anchor = "fixture.desk" },
	{ at = "22:00", activity = "rest", anchor = "fixture.home" },
}
assert(Schedule.at(rows, "00:00") == rows[2] and Schedule.at(rows, "07:00") == rows[1])
print("Committed rule fixtures passed: progression, UID movement, facility claim, contribution, Ascension and schedule")
