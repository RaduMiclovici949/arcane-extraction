--!strict
-- 0.48 founder amendment (Home lane): the last home facts the station
-- windows already receive, shared with the book's Home page so it never adds
-- a second listener on the same remotes (HomeController owns HomeSnapshot,
-- CraftingWindow owns CraftJobs). Display only.
--   HomeState.setHome(snapshot)   HomeController, on HomeSnapshot
--   HomeState.setJobs(snapshot)   CraftingWindow, on CraftJobs
--   HomeState.home() / jobs() / homeAge()   readers
--   HomeState.onChanged(fn)       the Home page redraws

local HomeState = {}

local home: any = nil
local homeAt = 0
local jobs: any = nil
local jobsAt = 0
local listeners: { () -> () } = {}

local function changed()
	for _, fn in listeners do
		task.spawn(fn)
	end
end

function HomeState.setHome(snapshot: any)
	home = snapshot
	homeAt = os.clock()
	changed()
end

function HomeState.setJobs(snapshot: any)
	jobs = snapshot
	jobsAt = os.clock()
	changed()
end

function HomeState.home(): any
	return home
end

-- Server time now, estimated from the home snapshot's `now`.
function HomeState.homeNow(): number
	if not home or type(home.now) ~= "number" then
		return 0
	end
	return home.now + (os.clock() - homeAt)
end

function HomeState.jobs(): any
	return jobs
end

function HomeState.jobsNow(): number
	if not jobs or type(jobs.now) ~= "number" then
		return 0
	end
	return jobs.now + (os.clock() - jobsAt)
end

function HomeState.onChanged(fn: () -> ())
	table.insert(listeners, fn)
end

return HomeState
