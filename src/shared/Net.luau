--!strict
-- Every RemoteEvent in the game is declared here and nowhere else.
-- Server creates them, client waits for them. If a remote isn't in this
-- list, it doesn't exist. That keeps the attack surface auditable.
--
-- Naming rule:  Client -> Server remotes are REQUESTS (intent only).
--               Server -> Client remotes are FACTS (results to display).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local REMOTE_NAMES = {
	-- client -> server
	"RequestCast", -- (slot: number, aimPoint: Vector3, seq: number)  held spells (Beam) start a channel
	"RequestChannelAim", -- (aimPoint: Vector3)  while channeling a held spell: where you aim now
	"RequestChannelStop", -- ()  released a held spell
	"RequestEquip", -- (uid: string, kind: "Spell"|"Armor"|"Bag", index: number)  index only matters for Spell
	"RequestUnequip", -- (kind: "Spell"|"Armor"|"Bag", index: number)
	"RequestPack", -- (uid: string)  stash -> bag for the next run (Tavern, not in a run)
	"RequestUnpack", -- (uid: string)  bag -> stash
	"RequestJoinMap", -- (mapId: string, role: "Wizard"|"Police"?)  Tavern only; server checks gear score bracket (Wizards)
	"RequestClaim", -- (claimId: string)  Tavern only; free bound gear (Config/Player.FreeClaims)
	"RequestUseConsumable", -- (uid: string, aimPoint: Vector3?)  Map only; a consumable in your own bag (aim: spell scrolls)
	"RequestLockpickPress", -- ()  Map; press during the lockpick timing bar (server reads the cursor)
	"RequestLockpickCancel", -- ()  Map; stop lockpicking
	"RequestEquipCosmetic", -- (slot: string, cosmeticId: string)  wear an unlocked cosmetic ("" = none)
	"RequestCraft", -- (recipeId: string)  Tavern workbench / home Workshop + Cauldron; key into Config/Crafting.Recipes
	"RequestSalvage", -- (uid: string)  Tavern workbench / Wand Workshop; a valuable in your stash
	"RequestEnchant", -- (uid: string)  Enchanting Table; reroll the trait of an armor / trinket in your stash
	"RequestDemolish", -- (slot: number)  Neighborhood; index into your House.Buildings (50% refund)
	"RequestPlaceFurniture", -- (spot: string, furnitureId: string)  Neighborhood; "" = clear the spot
	"RequestPracticeLoadout", -- (spellIds: { string }?)  Neighborhood + Practice Yard; nil = back to your gear
	"RequestQuestAccept", -- (questId: string)  near its giver (anywhere in the Tavern)
	"RequestQuestSnapshot", -- () refresh authorized offers at the current intake station
	"RequestQuestAbandon", -- (questId: string)
	"RequestQuestTurnIn", -- (questId: string)  TurnIn quests: hand in from the stash at the giver
	"RequestFishReel", -- ()  reel in after the bite ("FishBiteAt" attribute)
	"RequestBuy", -- (offerId: string)  Tavern or Neighborhood; key into Config/Shops.TavernById / HomeById
	"RequestBuyBroom", -- (broomId: string)  Tavern only; key into Config/Brooms
	"RequestBroom", -- (summon: boolean)  Map only; summon or dismiss your broom
	"RequestTravel", -- (destination: "Tavern"|"Neighborhood")  from the Tavern or Neighborhood, not during a run
	"RequestHouseUpgrade", -- ()  Neighborhood; buy the house (tier 0 -> 1) or upgrade to the next tier
	"RequestRelocationOffer", -- ()  0.46 FD46-01, Neighborhood: the House Office asks for the move options
	"RequestItemMark", -- (uid: string, mark: "fav" | "lk", on: boolean)  0.46: favorite / lock a stash item
	"RequestDirectory", -- ()  0.46, Tavern / Neighborhood: the menu asks for the NPC directory
	"RequestQuestJournal", -- ()  0.46: finished authored quests (review)
	"RequestDeepExpedition", -- (action: "Continue"|"Stop"|"Status")  0.47 B01, DeepExpeditions flag; in a run -> DeepExpeditionSnapshot
	-- 0.47 G commissions (Professions047 flag; ProfessionOrderService, Map)
	"RequestProfessionOrder", -- (orderId: string)  fulfil a profession rank 3 service / rank 4 commission (Config/ProfessionOrders047) at a site service desk, or the FA-0.47-15 salvage commission at its own desk
	"EvolutionCeremony", -- (server -> everyone in the hub: { userId, lineage, rarity, color, at: Vector3, seconds })  0.47 H OB-G-63: evolution confirmed at the Tavern School Archive
	-- 0.47 G02 spell mastery choices (SpellMastery047 flag; owner ProgressExtrasService)
	"RequestMasteryChoice", -- (spellId: string, choiceId: string)  equip a mastery choice ("" = back to the base spell); safe preparation only
	"RequestMasterySnapshot", -- ()  refresh your mastery ranks, trials and equipped choices
	"MasterySnapshot", -- (server -> owner: { enabled, safe, xp = { [spellId]: xp }, trials = { [spellId]: true }, equipped = { [spellId]: choiceId } })
	-- 0.47 F professions (Professions047 / Gathering047 flags)
	"ProfessionSnapshot", -- (server -> owner: { tracks = { key, name, xp, rank, maxRank, nextAt?, rewards, nextReward? }, garden = { { slot, profile, name, left } }, greenhouse, facilityTier, now, orders = { [orderId]: true }, salvage = { [salvageId]: paidThisWeek } })  ProfessionService
	"RequestProfessionSnapshot", -- ()  refresh your profession ranks and garden
	"ServiceDeskStock", -- (server -> client: { site, name, keeper?, sinks = { { id, item, have, need, xp, done } }, restore = { { uid, item, condition, next, fee, input, inputNeed, inputHave, why? } }, profile? })  ServiceDeskService (Map) / GardenService home Workshop (Neighborhood)
	"RequestMaterialSink", -- (sinkId: string)  Map: deliver a material sink at its desk (or its NPC on duty) in reach
	-- 0.47 G04 contracts and endgame (Endgame047 flag; EndgameService, Common)
	"RequestEndgame", -- (action: "Status")  -> EndgameSnapshot
	"EndgameSnapshot", -- (server -> owner: { ladders = { { id, name, region, ascensionMin, route, stagesNeeded, modifier, modifierActive, modifierNextAt?, title, state, why? } }, veteran = { eligible, minLevel, minAscension }, shards = { balance, perContract, weekUsed, weekCap, prices }, now })
	"RequestRestore", -- (profileId: string, uid: string)  Map site bench (carried item) / Neighborhood home Workshop (stash item, FA-0.47-11)
	"RequestGarden", -- (action: "Plant"|"Harvest"|"Restore", slot: string?, profileId: string?)  Neighborhood: home Greenhouse in reach; "Restore" = the home Workshop's restoration list (FA-0.47-11)
	-- 0.47 E closure OB-E-26 boss trait telegraphs (Bosses047 flag; BossGearService -> BossTelegraphController)
	"BossTraitCue", -- (server -> clients near the proc: { trait, phase: "fire"|"prime", source, at, from?, to?, target?, radius?, duration?, count? })  facts only, drawn by the client
	-- 0.47 E closure OB-E-20 authored site counters (FieldKit047 flag, Map; SiteCounterService)
	"RequestSiteCounterBuy", -- (counterId: string, index: number)  buy one unit at an authored site counter (or its keeper on duty) in reach
	"SiteCounterStock", -- (server -> client: { counterId, site, keeper, offers = { index, name, price } })
	-- 0.47 E closure field kit (FieldKit047 flag, Map)
	"RouteMarks", -- (server -> owner only: { marks = { { id, at: Vector3, expiresAt: number? } } })  your private route marks (FieldKitService)
	-- 0.47 E03 caravans (Caravans047 flag, Map)
	"RequestCaravanBuy", -- (tripId: string, index: number)  buy one unit from a stopped caravan / its public fallback supply in reach
	"CaravanStock", -- (server -> client: { tripId, name, fallback, selling, left, mine, perPlayer, offers = { index, name, price } })
	"RequestAppraise", -- (uid: string, useLens: boolean?)  0.47 C03, RareProvenance flag, Tavern/Neighborhood: appraise a stash item for a fee (0.47 E: or with an appraisal lens, SpecialLoot047)
	-- 0.47 G03 regional collections, achievements, legendary journeys (Collections047 flag, every place)
	"RequestCollections", -- ()  -> CollectionSnapshot (RegionalCollectionService, owner only, rate limited)
	"CollectionSnapshot", -- (server -> owner: { collections = { id, recorded, live, authored, pct, paid, states }, achievements, journeys = { id, steps, rewarded } })
	"AppraisalReport", -- (server -> client: { uid, id, name, rarity, condition?, conditionMultiplier?, merchantValue?, tradable, curse?, certificate, fee, identified? })  0.47 C03
	-- 0.47 C02 gear (GearProgression flag; Tavern / Neighborhood, never in a run)
	"RequestSocket", -- (gearUid: string, runeUid: string)  RunestoneService; both in your stash
	"RequestUnsocket", -- (gearUid: string)  RunestoneService; destroys the socketed runestone
	"RequestPurify", -- (uid: string)  CursedGearService; a cursed wand / armor / trinket in your stash
	"RequestGearProject", -- (action: "Status"|"Craft"|"Attune", projectId or pieceUid: string?, baseUid: string?)  GearProjectService (Attune: 0.47 E boss Witness attunement)
	"GearProjectSnapshot", -- ({ projects = { { id, steps, base?, ready, blocked? } } })  server -> client
	"RequestCrimeConsent", -- (category: string)  0.46: confirm a first crime of this kind (map run)
	"RequestVeiledBuy", -- (window: number, index: number)  0.46 M10.19: buy one Veiled Exchange offer in reach
	"RequestSpellbook", -- ()  0.46: learned spells + replacement offers -> SpellbookSnapshot (safe hubs)
	"RequestReplacementTome", -- (spellId: string)  0.46 (A10): fixed-price replacement of a learned ordinary spell
	"RequestStudyTome", -- (uid: string)  0.47 FA-0.47-01: study (consume) a secured stash tome to learn its spell -> SpellbookSnapshot
	"RequestSchoolStarter", -- (school: string)  0.47A: one-time School Starter choice (Tavern) -> SpellbookSnapshot
	"RequestStudy", -- (action: "view" | "start" | "collect", spellId: string?)  0.47A public school study (Tavern) -> StudySnapshot
	"RequestQuestReplay", -- (questId)  0.46: replay a finished main-story scene (text, no rewards)
	"RequestRelocate", -- (neighborhoodId: string)  0.46 FD46-01: confirmed move of the whole plot up a tier
	"RequestBuild", -- (buildingId: string)  Neighborhood; key into Config/Buildings
	"RequestUpgradeBuilding", -- (slot: number)  Neighborhood; index into your House.Buildings
	"RequestCollect", -- ()  Neighborhood; collect produced gold from all buildings
	"RequestStartResearch", -- (researchId: string)  Neighborhood; key into Config/Research
	"RequestSquadInvite", -- (targetUserId: number)  Tavern; invite a player in this server
	"RequestSquadRespond", -- (fromUserId: number, accept: boolean)  Tavern; answer an invite
	"RequestSquadLeave", -- ()  Tavern; leave your squad
	"RequestChoosePath", -- (pathId: string)  0.3 WP2, Identities flag; the free first Path choice (Tavern)
	"RequestArmSigil", -- (arm: boolean)  0.3 WP3, RestorationSigils flag; outside a run
	"RequestSigilState", -- ()  0.46: Sigil credits, armed state and the gold quote for your loadout
	"RequestBuySigil", -- (quotedPrice: number)  0.46 M6.S1: buy + arm a Sigil for gold (Tavern/Neighborhood)
	"RequestSetPrivacy", -- (key: string, value: string)  0.46 FD42.55: Invites/Trades/Duels/Inspect/Emotes = Everyone|Friends|Nobody
	"RequestRecentPlayers", -- ()  0.46 QOL.50: -> RecentPlayers
	"RequestTradeOpen", -- (targetUserId: number)  0.46 GC.F.7 two-sided trade, Tavern, Market flag
	"RequestTradeRespond", -- (fromUserId: number, accept: boolean)
	"RequestTradeSet", -- (sessionId: string, uids: { string }, offerGold: number)  your side, checked against your own stash and gold; new revision
	"RequestTradeConfirm", -- (sessionId: string, rev: number)  confirm exactly this revision
	"RequestTradeClose", -- (sessionId: string)
	"RequestGift", -- (targetUserId: number, uid: string)  0.46 GC.F.8
	"RequestGiftRespond", -- (giftId: string, accept: boolean)
	"RequestPriceContext", -- (kind: string, rarity: string?)  item kind to look up (index key only)  0.46 FD42.28.d -> PriceContext
	"RequestSaveSearch", -- (query: string, rarity: string?, remove: boolean?)  0.46 QOL.40
	"RequestBuyOrder", -- (kind: string, rarity: string?, price: number)  item kind wanted; a filler's real item is checked  0.46 GC.F.5, Tavern
	"RequestCancelOrder", -- (orderId: string)
	"RequestFillOrder", -- (uid: string, minPrice: number)  sell to the oldest order at >= minPrice
	"RequestOrders", -- (kind: string?)  -> OrderBook
	"RequestPurchaseHistory", -- ()  0.46 M12.13 (mock) -> PurchaseHistory
	"RequestSetSpendLimit", -- (limit: number)  0.46 M12.13: 30-day candidate spending limit, 0 = none
	"RequestSeason", -- ()  0.46 A22 -> SeasonSnapshot
	"RequestSeasonClaim", -- (level: number, track: "Free" | "Premium")  0.46 A22
	"RequestIdentity", -- ()  0.46 -> IdentitySnapshot
	"RequestUnlockPath", -- (pathId: string)  0.46 M5.B1: a further Path for gold (hub)
	"RequestLineageRoll", -- (paid: boolean)  0.46 A07: earned ticket or mock paid roll (hub)
	"RequestRedeemLineage", -- (lineageId: string)  0.46 A09: Aether Shards for a chosen lineage (hub)
	"RequestIdentitySwitch", -- (args: { lineage: number } | { path: string })  0.46 M5.B2, for gold (hub)
	"RequestArchiveResolve", -- (index: number)  0.46 A19: pending lineage replaces slot index, 0 = discard
	"RequestContractAccept", -- (contractId: string)  0.3 WP7, Contracts flag; from this cycle's board
	"RequestContractReroll", -- (category: "Daily"|"Weekly")  0.3 WP7; first per cycle free, then gold
	"RequestSkipTutorial", -- ()  0.3 WP8, Onboarding flag; skip the first-session goals for good
	"RequestTutorial", -- (action: "Skip"|"Step"|"Decide", arg: string?)  0.46 WP16 staged tutorial (Onboarding flag): Step = "Got it" / client-seen step id, Decide = "Legal"|"Red"
	"RequestLineageEvolve", -- (targetId: string)  0.47 G01 (Identity047 flag): confirm the previewed same-family evolution (hub)
	"RequestSetSecondary", -- (archiveIndex: number?)  0.47 G-dual (DualLineage047 flag): archive entry -> dual secondary; nil / 0 = clear (hub)
	"TutorialSnapshot", -- ({ active, step, index, done, total, skipped, ackIn?, crime?, firstExpeditionSeconds?, durationSeconds?, timeline })
	"RequestSurrender", -- ()  0.3, Downed flag; Red and not hit for 5 s: go down for the Watch
	"RequestPouch", -- (uid: string, put: boolean)  0.3, ExtraStorage; in a run bag<->pouch, outside pouch->stash
	"RequestEternal", -- (uid: string, put: boolean)  0.3, ExtraStorage; outside a run stash<->Eternal Vault
	"RequestQuickSlot", -- (index: 1-4, uid: string)  0.3, ExtraStorage; bind a bag consumable ("" clears)
	"RequestPreset", -- (index, action: "Save"|"Apply"|"Quote"|"Buy"|"Name"|"ApplyLast"|"RefillQuote"|"Refill"|"Template", quoteVersion or name or kit template id?)  0.3, ExtraStorage; outside a run; 0.46 buy-missing, QOL.17 names (Config/Expedition.PresetNames) + last used
	"RequestEnhance", -- (uid: string)  0.3, Enhancement flag; Tavern; a wand / armor / trinket in your stash
	"RequestPing", -- (position: Vector3, kind: string?)  0.3, Social; shown to your squad (or Watch Radio) only, within range
	"RequestQuickMessage", -- (key: string)  0.45, SquadComms; a Config/Comms preset to your squad / Watch channel
	"RequestCommsSettings", -- ({ squadVoice?, watchVoice?, blocked?, mute?, unmute? })  0.45, SquadComms; your own voice-channel preferences
	"RequestEmote", -- (emoteId: string)  0.3, Social; Wave / Cheer / Bow / Point
	"RequestInspect", -- (userId: number)  0.3, Social; public card of a player in this server
	"RequestDuel", -- (userId: number)  0.3, Duels; challenge (or accept by challenging back)
	"RequestTeamDuel", -- (userId: number)  0.46 M11.3, Duels; squad leader challenges another leader (2v2 / 3v3)
	"RequestTournament", -- (cupId: string, userId: number)  0.47 H02, Social047 + Duels; cup challenge (accept = challenge back)
	"RequestCommunity047", -- (action: "Status")  0.47 H02, Social047; community restorations -> CommunityStatus047
	"RequestLootRequest", -- (kind: string)  0.46 FD42.54.a, Social; ask eligible teammates for a kind of loot
	"RequestTrial", -- (kind: "Course" | "SpellTrial" | "Stop")  0.46 GC.E.4, Neighborhood Practice Yard
	"RequestAscension", -- (action: "Preview"|"Confirm", token: string?)  0.3; Confirm needs the Ascension flag
	"RequestTradeOffer", -- (buyerUserId: number, uid: string, price: number)  0.3, Market flag; Tavern
	"RequestTradeAccept", -- (tradeId: string)  0.3, Market flag
	"RequestTradeCancel", -- (tradeId: string)  0.3, Market flag; before acceptance
	"RequestLoginReward", -- ()  0.3, ProgressExtras; once per day
	"RequestMarketList", -- (uid: string, price: number)  0.3, Market flag; Tavern, level 5
	"RequestMarketSearch", -- (query: string, rarity: string?)  query = the item kind to browse (index key only)  0.3, Market flag
	"RequestMarketBuy", -- (tradeId: string, listingKey: string)  the trade record decides what is bought  0.3, Market flag; any server
	"RequestAutoFill", -- (on: boolean)  0.3, AutoFill flag; Tavern, solo
	"RequestMockPurchase", -- (sku: string)  0.3 STUDIO ONLY mock shop (never live; no real money)
	"RequestHistory", -- ()  0.3, ProgressExtras; -> HistorySnapshot (journal: history, Grimoire, Atlas)
	"RequestGrimoire", -- ()  0.46 M9.7; -> GrimoireSnapshot (GrimoireService, rate limited)
	"RequestLeaderboard", -- (category: string, period: string?)  0.3/0.46 M9.20, Lifetime | Weekly | Seasonal
	"RequestBuyChest", -- (sizeIndex: 1-4)  0.3, Property; Neighborhood
	"RequestChest", -- (chestIndex: number, uid: string, put: boolean)  0.3, Property; owner only
	"RequestVisitPrivacy", -- ("Public"|"Friends"|"Private")  0.3, Property (Friends: 0.46 WP11)
	"RequestVisit", -- (ownerUserId: number)  0.3, Property; a home in this server whose visit mode lets you in
	-- 0.46 WP11 housing
	"RequestCraftClaim", -- (facility: string)  M8.22: claim a finished timed craft job into the stash
	"RequestTrackRecipe", -- (recipeId: string, on: boolean)  QOL.13: track a recipe's ingredients
	"RequestSetTheme", -- (slot: "Interior"|"Exterior", themeId: string)  M8.6: wear an owned theme ("" = free one)
	"RequestBuyDecor", -- (kind: "Theme"|"Furniture", id: string)  FDL.R7.41: buy a gold-priced theme / furniture
	"RequestPlaceDecor", -- (furnitureId: string, zone: string, x: number, z: number, rotation: number)  M8.7 plot-local, snapped + validated
	"RequestMoveDecor", -- (index: number, zone: string, x: number, z: number, rotation: number)  FD42.56.c
	"RequestRemoveDecor", -- (index: number)  put a placed piece back in storage
	"RequestUndoDecor", -- ()  FD42.56.e: undo your last placement action this session
	"RequestBusiness", -- (businessId: string)  M8.28: buy or upgrade a business (Config/Businesses)
	"RequestShowcase", -- (on: boolean)  M8.14: list your estate in the showcase / property directory
	"RequestRecommend", -- (ownerUserId: number)  M8.14: recommend a showcased estate you visited (once a day)
	"RequestVisitPreview", -- (ownerUserId: number)  QOL.62: what you may do there (owner: per mode + visitors)
	"RequestVisitorControl", -- (action: "Eject")  CAT.nb.2: send visitors on your lot back to the square
	"RequestCommunity", -- (action: "Board" | "HandIn")  CAT.nb.1 / WS.18: noticeboard, community activity
	"RequestExhibition", -- (action: "Open"|"Close"|"List"|"Visit"|"Hide"|"Report", userId: number?, reason: string?)  0.47 H02, Social047; Neighborhood
	"RequestPropertyDirectory", -- ()  FD42.40.b: showcased estates (Tavern / Neighborhood)
	-- Doors, containers, merchants and channels use ProximityPrompts (server-side
	-- Triggered events), so they need no remotes here.

	-- server -> client
	"SpellCast", -- (caster: Player, spellId: string, origin: Vector3, direction: Vector3, seq: number, target: Model?, levelAt: number?) 0.49 F5  pellets derive from seq; target = homing target
	"SpellEnded", -- (caster: Player, seq: number, endPoint: Vector3, hit: boolean, pellet: number?)
	"CastRejected", -- (seq: number, reason: string, remaining: number?) 0.49 F6
	"SpellFx", -- (spellId: string, fx: string, data: table)  visual-only facts: markers, bursts, chains, dashes (client SpellFxController)
	"FixtureClue", -- (position: Vector3, textKey: string, seconds: number, titleKey: string?)  0.47A caster-only clue glyph / rune text (Config/Strings keys)
	"ApplyImpulse", -- (velocity: Vector3)  knockback / pull on YOUR character (it's client-simulated)
	"InventorySnapshot", -- (snapshot: { stash, stashSlots, equipped, carried, bagSlots, gearScore }) sent on load and after every change
	"Notify", -- (text: string, kind: "info"|"good"|"bad"|"legendary", meta: NoticeMeta?)  toast; 0.48 C-NOTE meta = { priority?, category?, key?, ttl? } (Shared/Util/NoticeRules)
	"RunEnded", -- (summary: RunSummary)  only when no teleport happens (Studio); otherwise sent via TeleportData
	"QuestSnapshot", -- ({ active = { { id, progress, count } }, available = { questId }, max, authored?, itemQuests = { [itemId] = { { title, state } } } (0.46 FD42.28.b) })
	"HistorySnapshot", -- ({ history, reputation, mastery, grimoire, atlas, achievements })
	"GrimoireSnapshot", -- ({ entries = { [key]: false|true }, dates, paid = { [chapter]: { pct } }, mastery, lineage, level })  0.46 M9.7/M9.8
	"LeaderboardSnapshot", -- ({ category, period, top = { { userId, value } } })
	"LootRequest", -- (fromUserId: number, fromName: string, kind: string)  0.46, to eligible teammates
	"TrialState", -- ({ kind?, goal?, progress?, endsAt?, best, result?, time? })  0.46 GC.E.4
	"PropertySnapshot", -- ({ property, neighborhood, chests, spots, visits })
	"CraftJobs", -- ({ jobs = { [facility] = { recipe, endsAt } }, tracked = { recipeId }, now })  0.46 WP11
	"VisitPreview", -- ({ ownerUserId, name, preview, modes?, visitors? })  0.46 QOL.62
	"CommunitySnapshot", -- ({ neighborhood, notices, activity, progress, goal, handInsLeft, showcase })  0.46 CAT.nb.1
	"PropertyDirectory", -- ({ rows = { EstateRules.DirectoryRow }, here = JobId })  0.46 FD42.40.b
	"ExhibitionList", -- ({ rows = { ExhibitionRules.Row }, here = { [userId string] = true }, listed })  0.47 H02
	"CommunityStatus047", -- ({ regions = { { id, name, region, total?, required?, mine?, cap?, reached?, unavailable? } }, here })  0.47 H02
	"MarketResults", -- ({ { tradeId, templateId, price, seller, rarity?, expiresAt } }) cheapest first
	"MarketHistory", -- ({ templateId?, sales = { { price, rarity?, at } }, summary?, mine = { { side, templateId, rarity?, price, net, market, at } } })  0.45, Market
	"TradeOffer", -- ({ tradeId, from, item, price })  to the buyer
	"SquadPing", -- (from: Player, position: Vector3, kind: string)  0.3, squad mates (0.45: or Watch Radio) only
	"CommsMessage", -- (from: Player, key: string, channel: string)  0.45, a preset quick message on your channel
	"InspectCard", -- ({ userId, name, level, lineage?, path?, gearScore, title?, badges })
	"EmoteShown", -- (userId: number, emoteId: string)  0.46: to viewers whose Emotes privacy allows it
	"AscensionPreview", -- ({ preview = { lose, keep, nextRank, blocked? }, token })
	"StorageSnapshot", -- ({ pouch, pouchSlots, eternal, eternalSlots, quick, presets })
	"ContractSnapshot", -- ({ boards = { Daily, Weekly = { templateId } }, active = { { Id, Template, Progress, Expires } }, max })
	"HomeSnapshot", -- (snapshot: { houseTier, facilityTier, neighborhood, buildings, research, decor, businesses, estate, now })  Neighborhood state, after every change
	"RelocationOffer", -- ({ current, options = { Relocation.Option }, previews = { [id]: Relocation.Preview }, blocked? })  0.46
	"DirectorySnapshot", -- ({ rows = { DirectoryView.Row } })  0.46: NPC directory of the safe hubs
	"QuestJournal", -- ({ entries = { QuestJournal.Entry }, trails = { completed, active }? })  0.46; 0.47 B05 trail progress (TreasureTrails flag)
	"DeepExpeditionSnapshot", -- ({ active = { name, stage, stages, cleared, status, objective, district, interaction, progress, needed, carrying }? })  0.47 B01
	"CrimeWarning", -- (category, title, text)  0.46: first crime of a kind; nothing happened yet
	"VeiledStock", -- ({ window, closesAt, offers = { index, name, price, rare, left } })  0.46 Veiled Exchange
	"SigilState", -- ({ enabled, credits, armed, nextCover, appraisal, cover, price, goldPending, gold })  0.46
	"RecentPlayers", -- ({ { userId, name, at, how, here } })  0.46 QOL.50
	"TradeRequest", -- (fromUserId, fromName)  0.46
	"TradeSession", -- (view | { id, closed = true, reason })  0.46 both offers, rev, confirmations, warnings
	"GiftOffer", -- ({ giftId, from, item, value })  0.46
	"PriceContext", -- ({ templateId, shop?, merchant?, market?, listed?, cheapest? })  0.46
	"OrderBook", -- ({ mine = { orders }, open = { orders for templateId } })  0.46
	"PurchaseHistory", -- ({ rows, spent30, limit, paidGoldWeek, boostXP, boostMastery, club })  0.46 mock
	"IdentitySnapshot", -- ({ lineage, path, paths, unowned, archive, capacity, tickets, paidRolls, shards, ... })  0.46
	"PresetQuote", -- ({ index, quote = { lines, unavailable, total, version }? })  0.46 FD42.30.b buy-missing
	"SeasonSnapshot", -- ({ id, endsAt, xp, level, premium, claimed, free, premiumRewards })  0.46 A22
	"SpellbookSnapshot", -- ({ learned = { spellId }, offers = { { spellId, templateId, price, name } }, starter = school | "", studyable = { { uid, spellId, name } } })  0.46/0.47A
	"StudySnapshot", -- ({ starter, level, proven, active = { spellId, name, remaining }?, entries = { SchoolStudy.Entry } })  0.47A
	"QuestScene", -- ({ id, title, lines = { string } })  0.46: a replayed scene
	"SquadInvite", -- (fromUserId: number, fromName: string)  someone invited you
	"LootFound", -- (found: { { id, c, rarity, value } })  what you just picked up (loot reveal)

	-- 0.46 WP16 UI fork
	"RequestSetPref", -- (key: string, value)  saved setting (Config/Settings whitelist; SettingsService)
	"RequestQuestPin", -- (questId: string, on: boolean)  pin a tracked quest (FD42.21.b)
	"RequestMapMarker", -- ("Add", x, z) | ("Remove", index)  personal map marker on this map (FD42.39.a)
	"RequestUnstuck", -- ()  map run: 10 s channel to the nearest safe point (FD42.41)
	"SettingsSnapshot", -- ({ prefs, pins, markers, mapId })  resolved saved settings
	"DamageFact", -- (position: Vector3, amount: number, kind: "dealt"|"taken")  damage numbers (M5.17)

	-- 0.46 WP16 combat + law fork
	"RequestMoveMode", -- (mode: "Walk"|"Sprint"|"Crouch")  M5.5 (MovementService)
	"RequestDodge", -- (direction: Vector3)  M5.5 dodge roll, server-checked cooldown + i-frames
	"RequestWandStrike", -- (aim: Vector3)  M5.15 weak melee when out of mana (WandStrikeService)
	"RequestStatSheet", -- ()  IP.3 (StatSheetService)
	"RequestRecoveryClaim", -- (uid: string | "all")  0.46 FB.14: recovered items -> stash while there is room
	"RequestVaultExpand", -- (cost: number)  M7.13 +10 Personal Vault slots for gold; cost = the price shown (snapshot vaultExpand)
	"RequestDropItem", -- (uid: string)  M7.3 drop a bag item on the ground (CorpseService, Map)
	"StatSheet", -- (sheet: Shared/Util/StatSheet.Sheet)  IP.3
	"RequestBribeOffer", -- (officerUserId: number)  A16: offer Watch.BribeShare of your carried coins (CorruptionService)
	"RequestBribeRespond", -- (fromUserId: number, accept: boolean)  A16 officer's answer
	"BribeOffer", -- (fromUserId, fromName, amount, seconds)  A16 shown to the officer
	"RequestBountyBoard", -- ()  GC.B.18 (BountyBoardService)
	"BountyBoard", -- ({ { district, count, level } })  GC.B.18 districts only, never names
	"RequestHubBounties", -- ()  GC.B.18 hub board (HubBountyService)
	"HubBounties", -- ({ { region, district, count, level } }, crossServer: boolean)  districts only, never names
	"EnemyTelegraph", -- ({ kind, position, radius, duration, model?, hazard?, label? })  WS.53/56 attack markers, hazards, combos
	-- 0.46 WP16 inventory (BulkService / InventoryService)
	"RequestBulkQuote", -- (action: "Sell" | "Salvage" | "Move", uids: { string }, from?, to?)  quote only, changes nothing
	"RequestBulkCommit", -- (action, uids, version: string, from?, to?)  refused + re-quoted when anything changed
	"RequestStorageOverview", -- ()  M8.9 View All Storage
	"RequestUndoEquip", -- ()  QOL.18 the last equipment change, within 60 s
	"RequestEquipPreview", -- (uid: string, kind: string, index: number?)  M5.E4 stats after equipping
	"BulkQuote", -- ({ action, lines, protected, missing, total, version, blocked?, extra })
	"BulkDone", -- (action: string)
	"BulkOpen", -- (action: string)  a merchant's "Choose items" prompt opened a sale session
	"StorageOverview", -- ({ containers = { { id, label, capacity, items } } })
	"EquipPreview", -- ({ uid, kind, index?, replaces?, before, after, gearScore, plates })
	-- 0.48 (docs/audits/0.48/CONTRACTS.md). Each lane adds its remotes ONLY under its
	-- own marker, so parallel lanes never touch the same lines (a Request* remote
	-- must have its handler in the same commit: tests/Security.spec).
	-- 0.48 Prologue (WP01)
	"RequestPrologue", -- (action: "Take"|"Replay"|"Leave"|"Keepsake"|"Lessons", arg: string?)  Prologue048: take the inspected bell, replay / leave a lesson, keepsake catch-up
	"PrologueEvent", -- ({ kind: string, ... })  Prologue048 facts for the prologue HUD (stage, hint, inspect card, carried, channel, banked, pulse, trial, lessons, offer)
	-- 0.48 Guide (WP02, AdventureGuideService)
	"RequestGuide", -- (action: "View"|"Refresh"|"Pin"|"Unpin"|"Highlight"|"Dismiss"|"Track"|"Prefs"|"Catalog", arg?)  Guide048
	"GuideSnapshot", -- ({ rev, mode, status?, primary?, alternatives, all, locked, empty?, stopPoint?, ambitions, prefs })  read model, no protected metadata
	"GuideCatalog", -- ({ kind, rows = { { key, name, tier?, state } } })  aspirational previews (GuideGoals.catalog)
	-- 0.48 Discovery (WP03, DiscoveryService)
	"RequestDiscovery", -- (action: "Seen"|"Dismiss"|"Mode"|"Reset"|"View", arg: string?)  Discovery048: report a hint actually shown / dismissed, hint mode, reset hints
	"DiscoverySnapshot", -- ({ rev, mode, states, live, hint?, help? })  Discovery048 read model: states of live features only, a hint to explain now
	"RequestMapDirectory", -- ()  Discovery048 map service directory: the public service providers of this region with known hours
	"MapDirectory", -- ({ rows = { { id, name, role, site, hours, services } } })  public facts only (Util/NpcDirectory)
	-- 0.48 Targeting (FA-0.48-02)
	-- 0.48 Feedback (WP04)
	"FeedbackFact", -- (server -> client: { kind = "combo"|"evade", at: Vector3, element?: string, spellId?: string })  presentation fact (FeedbackService, Feedback048); SpellEnded also carries a 6th arg `result` with the flag on
	-- 0.48 World (WP05)
	"NpcLine", -- (server -> client: model: Model?, text: string, kind: string, speaker: string, motif: string?)  World048 NPC speech bubble / talk caption (NpcLineService); presentation only
	"WorldMoment", -- (server -> client: { kind = "Fixture"|"Discovery", fixture?, part?, id?, title?, at? })  World048 presentation fact after a valid fixture use / a new Atlas discovery (WorldMomentService)
	-- 0.48 Loot (WP06)
	"RequestFavorite", -- (key: string?, on: boolean?)  Loot048: mark / unmark an item uid held anywhere or "Feat:<id>"; nil key = re-send (FavoriteService; marks only, never loss immunity)
	"FavoriteSnapshot", -- ({ keys: { string } })  Loot048 the player's favorite marks
	-- 0.48 Recovery (WP07)
	"RequestRecovery", -- (action: "View"|"Seen"|"Readiness"|"Status"|"Claim", arg: string?, seq: number?)  Recovery048: recap, readiness preview, read-only timers, recovery-kit claim (InventoryService rules)
	"RecoveryState", -- ({ kind: "Recap"|"Readiness"|"Status"|"Ack", ... })  Recovery048 read models (RecoveryRules / Readiness048); Ack = { seq, ok, key? }
	-- 0.48 Ui (WP08)
	-- 0.48 Access (WP09)
	"RequestTouchLayout", -- (action: "Set"|"Reset", layout: { [controlId]: { X, Y, S? } }?, seq: number?)  Access048: save / reset the custom touch layout (SettingsService; SettingsRules.validateLayout); answered by SettingsSnapshot.layout + layoutAck { seq, ok }
	-- 0.48 Social (WP10)
	"RequestSquadReady", -- (action: "View"|"Ready", arg: mapId string | boolean)  Social048 squad readiness read model / your Ready mark (SquadReadinessService)
	"SquadReadiness", -- ({ mapId, mapName, maps, rows, summary, mentoring?, match, alternatives, credit, regroup, ready })  Social048 read model, owner facts only
	"RequestSquadCue", -- (key: string)  Social048 preset squad cue (Config/Social048.Cues; no user text; chat-eligible players only)
	"SquadCue", -- ({ kind = "Cue"|"Sent"|"Roster"|"Status"|"Celebrate"|"Fixture", ... })  Social048 squad facts (SquadCueService)
	"RequestMagicPlay", -- (playId: string, targetUserId: number?)  Social048 cosmetic wizard emote / harmless magic play in hubs (SocialSpaceService)
	"MagicPlay", -- ({ userId, play, target? })  Social048 to viewers whose Emotes privacy allows the actor
	"RequestSocialSafety", -- (action: "View"|"Quiet", on: boolean?)  Social048 Quiet session (asks off for now) (SocialSafetyService)
	"SocialSafety", -- ({ quiet, presetWords })  Social048 your session safety state
	"RequestStories", -- ()  Social048 your player-stories journal (PlayerStoryService)
	"StoriesSnapshot", -- ({ totals, entries = { { at, text } } })  Social048 verified facts only
	-- 0.48 Return (WP11, ReturnService)
	"RequestRecap", -- (action: "Open"|"Dismiss"|"Keepsake")  Return048: re-open / dismiss the welcome-back recap; opt-in keepsake claim (ED-0.48-05, TutorialService:ClaimKeepsake)
	"RecapSnapshot", -- ({ tier, title, sub, critical?, entries = { { id, group, text, action? } }, more, footer, empty? })  Return048 read model from owner facts only
	-- 0.48 Analytics (WP12)
	-- 0.48 Entry (founder amendment: main menu, characters, awakening, school)
	"RequestEntry", -- (action: "View" | "Awaken")  Entry048 (IdentityService): View -> EntrySnapshot; Awaken = reveal the saved free initial lineage roll in the Awakening Chamber (Tavern, stage "Awaken" only; never rolls)
	"EntrySnapshot", -- ({ stage, lineage?, awakened?, path, pathLevel, school, schoolOpen, level, gold, runs, rank, lineages, lineageSlots })  Entry048 character facts for the main menu / character selection / chamber; lineage is nil until revealed
	-- 0.48 Inventory (founder amendment: inventory, equipment, spells screens)
	-- 0.48 Home (founder reassessment: housing, crafting, research, professions, explainers)
}

local FOLDER_NAME = "Remotes"
local folder: Folder

if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for _, name in REMOTE_NAMES do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

local Net = {}

function Net.get(name: string): RemoteEvent
	local remote = folder:WaitForChild(name, 10)
	assert(remote and remote:IsA("RemoteEvent"), `Unknown remote: {name}`)
	return remote
end

return Net
