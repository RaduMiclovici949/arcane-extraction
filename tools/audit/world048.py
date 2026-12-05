"""0.48 WP05 (World048) content generator.

Reads the bible candidate content (Content/NPC_dialogue_180.csv,
Content/Magical_moments_46.csv) and the runtime NPC ids (content/0.4.2 catalog
npcs.json + server Config/NpcRoster047.luau), binds every candidate set to a
real NPC id, applies the lane's rewrites, and writes:

  src/shared/Config/NpcLines048.luau       contextual line sets (data)
  src/shared/Config/WorldMoments048.luau   the 46 vignettes bound to real anchors
  src/shared/Config/Strings048/World.luau  every World048 player-visible word

Usage (from the repo root):
  python -I -X utf8 tools/audit/world048.py --bible <bible048 root> --repo .
Prints the binding report (bound / unbound / rewritten / rejected).
"""

import argparse
import csv
import json
import os
import re
import sys

# ---------------------------------------------------------------------------
# Voices: recognition / welcome-back / reaction lines shared by NPCs of one
# temperament (distinct voices, never one generic greeting for everyone).
# ---------------------------------------------------------------------------
VOICES = {
    "hearth": {
        "Returning1": "There you are. Your usual spot is still warm.",
        "Returning2": "Back again. Sit, eat, then tell me everything.",
        "Welcome1": "Back so soon? The kettle never really cooled.",
        "Welcome2": "Welcome back in. Mind the step.",
        "Quest": "You helped, and I noticed. Thank you.",
        "Extraction": "Home safe with your finds. That is the best kind of evening.",
        "Boss": "Word travels fast. You stood up to something huge and walked home. Eat first, stories after.",
    },
    "craft": {
        "Returning1": "Good to see you again. Is your gear holding up?",
        "Returning2": "Ah, the careful one. Come in, mind the sparks.",
        "Welcome1": "Back for another look? The bench is free.",
        "Welcome2": "Forgot something? Happens to the best of us.",
        "Quest": "That job came out clean. I will remember who did it.",
        "Boss": "You brought down a big one. Your gear took a beating and so did it. Good work, both of you.",
        "Extraction": "Back with the bag still full. Your straps and buckles thank you.",
    },
    "trade": {
        "Returning1": "A familiar face. Those are worth more than coin.",
        "Returning2": "You again. Good. I like customers who come back.",
        "Welcome1": "Back so soon? Prices have not changed. Much.",
        "Welcome2": "Still browsing? Take your time.",
        "Quest": "A deal is a deal, and you kept your end. Noted in my book.",
        "Extraction": "Back with your finds secured. Smart. Treasure only counts once it is home.",
        "Discovery": "Found somewhere new, did you? Places like that make the best stories.",
    },
    "scholar": {
        "Returning1": "Ah, our returning field researcher. Do sit, if you can find a chair.",
        "Returning2": "You came back. Excellent. Repeatable results are my favourite kind.",
        "Welcome1": "Back already? Mind the piles; they are organised. Mostly.",
        "Welcome2": "Another question? Good. Questions are free here.",
        "Quest": "Your help moved my work forward. That belongs in the record.",
        "Discovery": "You found a place the maps forgot. Write down what you saw before it fades.",
        "Grimoire": "Your Grimoire grows. Every entry you catalogue makes the next one easier to read.",
    },
    "watch": {
        "Returning1": "Wizard. Good to see you keeping well.",
        "Returning2": "Back on our streets. Stay safe out there.",
        "Welcome1": "Back again. Nothing to report? Good.",
        "Welcome2": "Still here? The desk is open if you need it.",
        "Quest": "Your help was noted in the duty log. Thank you.",
        "Extraction": "A clean extraction. That keeps everyone safer.",
        "Boss": "That fight is in our reports already. Well handled, and well survived.",
    },
    "solemn": {
        "Returning1": "Welcome back. Walk softly, and take your time.",
        "Returning2": "It is good to see you again. This place keeps its quiet for everyone.",
        "Welcome1": "Back again. Stay as long as you need.",
        "Welcome2": "Peace to you, returning traveller.",
        "Quest": "What you did here will be remembered kindly.",
    },
    "field": {
        "Returning1": "There you are. The path missed you.",
        "Returning2": "Back on the trail? Good weather for it, mostly.",
        "Welcome1": "Lost the way? Happens. It is this way.",
        "Welcome2": "Back again. Keep your boots dry.",
        "Quest": "You did right by us out there. Thank you.",
        "Discovery": "Found somewhere new? The best places never sit on the main road.",
        "Extraction": "Back in one piece, with your haul. That is a good day's walk.",
    },
    "civic": {
        "Returning1": "Ah, welcome back. Your name is already in my ledger, in the good column.",
        "Returning2": "A returning visitor. The district likes familiar faces.",
        "Welcome1": "Back again? The forms have not missed you.",
        "Welcome2": "Still with us? The office is open.",
        "Quest": "Your help is on record, properly filed. Thank you.",
        "Discovery": "A new discovery, properly witnessed. The records will be richer for it.",
        "Grimoire": "Your Grimoire is filling nicely. Knowledge kept is knowledge shared.",
    },
    "mentor": {
        "Returning1": "Look who is back. Ready for more?",
        "Returning2": "There you are. Shoulders loose, wand steady. Good.",
        "Welcome1": "Back for another lesson? Keep it short and sharp.",
        "Welcome2": "Again? I like that. Practice is stubbornness with a plan.",
        "Quest": "Good work on that job. You are getting the hang of this.",
        "Boss": "You faced something big and came back. Next time you will read its tells even sooner.",
        "Extraction": "Clean extraction. That is the whole lesson in one move.",
        "Grimoire": "Your Grimoire is growing. Study what you have met; it pays off out there.",
    },
}
REACTS = {  # accomplishment kinds each voice remarks on (after "quest")
    "hearth": ["extraction", "boss"],
    "craft": ["boss", "extraction"],
    "trade": ["extraction", "discovery"],
    "scholar": ["discovery", "grimoire"],
    "watch": ["extraction", "boss"],
    "solemn": [],
    "field": ["discovery", "extraction"],
    "civic": ["discovery", "grimoire"],
    "mentor": ["boss", "extraction", "grimoire"],
}

ROLE_VOICE = {
    # hearth
    "tavern keeper": "hearth", "innkeeper": "hearth", "baker": "hearth", "healer": "hearth",
    "herbalist": "hearth", "housekeeper": "hearth", "facility keeper": "hearth", "inn cook": "hearth",
    "night porter": "hearth", "bakery apprentice": "hearth", "palace attendant": "hearth",
    # craft
    "blacksmith": "craft", "wandmaker": "craft", "cooper": "craft", "wright": "craft", "glazier": "craft",
    "anchor smith": "craft", "foundry tester": "craft", "millwright": "craft", "tailor": "craft",
    "jeweler": "craft", "bookbinder": "craft", "stone restorer": "craft", "stair mason": "craft",
    "shipwright": "craft", "tool keeper": "craft", "barrel cooper": "craft", "mint engraver": "craft",
    "mirror artisan": "craft", "ceremonial tailor": "craft", "estate repairer": "craft",
    "laboratory mechanic": "craft", "ring mechanic": "craft", "garden rig technician": "craft",
    "load inspector": "craft", "threshold engineer": "craft", "vault engineer": "craft",
    "archive ward technician": "craft", "signal engineer": "craft", "line tender": "craft",
    "crane operator": "craft", "net mender": "craft", "rigger": "craft", "bridge rigger": "craft",
    "technician": "craft", "lens maker": "craft", "manuscript stitcher": "craft", "miller": "craft",
    # trade
    "merchant": "trade", "Exchange clerk": "trade", "traveling merchant": "trade",
    "criminal contact": "trade", "Black Market trader": "trade", "lumber merchant": "trade",
    "salvage broker": "trade", "assayer": "trade", "weighmaster": "trade", "auditor": "trade",
    "cargo appraiser": "trade", "bonded goods keeper": "trade", "treasury auditor": "trade",
    "recovery auditor": "trade", "weights inspector": "trade", "property agent": "trade",
    "property clerk": "trade",
    # scholar
    "researcher": "scholar", "librarian": "scholar", "astronomer": "scholar", "archivist": "scholar",
    "cataloguer": "scholar", "copyist": "scholar", "scribe": "scholar", "curator": "scholar",
    "conservator": "scholar", "alchemist": "scholar", "Watch archivist": "scholar",
    "academy examiner": "scholar", "student advocate": "scholar", "book conservator": "scholar",
    "index keeper": "scholar", "cold chamber researcher": "scholar", "observatory optician": "scholar",
    "night observer": "scholar", "scribe instructor": "scholar", "restricted archive custodian": "scholar",
    "crown archivist": "scholar", "map restorer": "scholar", "reliquary curator": "scholar",
    "relic surveyor": "scholar", "reflection tender": "scholar", "reflection cartographer": "scholar",
    "mirror surveyor": "scholar", "archaeologist": "scholar", "surveyor": "scholar", "witch": "scholar",
    "dean": "scholar", "proctor": "scholar", "registrar": "scholar",
    # watch
    "Watch commander": "watch", "investigator": "watch", "gate guard": "watch", "market patrol": "watch",
    "patrol lead": "watch", "case clerk": "watch", "Watch quartermaster": "watch", "gate examiner": "watch",
    "vault keeper": "watch", "lock keeper": "watch", "horizon lock operator": "watch",
    # solemn
    "chapel keeper": "solemn", "gravedigger": "solemn", "chapel caretaker": "solemn",
    "stone carver": "solemn", "cemetery gardener": "solemn", "epitaph reader": "solemn",
    # field
    "farmer": "field", "dockmaster": "field", "pilot": "field", "lock tender": "field",
    "tunnel guide": "field", "signal keeper": "field", "ferrier": "field", "courier": "field",
    "weather reader": "field", "trail guide": "field", "rescuer": "field", "bridge guide": "field",
    "moorings runner": "field", "gardener": "field", "seed keeper": "field", "lamplighter": "field",
    "field steward": "field", "irrigation hand": "field", "reed cutter": "field",
    "harbor signaler": "field", "woodland tracker": "field", "charcoal burner": "field",
    "canal engineer": "field", "ferry runner": "field", "bridge lamplighter": "field",
    "tunnel surveyor": "field", "pump tender": "field", "storm observer": "field",
    "breakwater repairer": "field", "mountain route guide": "field", "ruin surveyor": "field",
    "relay operator": "field", "suspended gardener": "field", "glass gardener": "field",
    "berth marshal": "field", "anchor keeper": "field", "water surveyor": "field",
    "rescue diver": "field", "relay keeper": "field", "palace courier": "field",
    "arrival steward": "field", "glass gardener ": "field",
    # civic
    "mayor": "civic", "noble": "civic", "estate steward": "civic", "petition clerk": "civic",
    "mediator": "civic", "record keeper": "civic", "permit registrar": "civic", "gate steward": "civic",
    "public advocate": "civic", "palace conservator": "civic", "estate conservator": "civic",
    # mentor (the bible's early mentors)
    "duel instructor": "mentor", "expedition coordinator": "mentor", "patrol supervisor": "mentor",
}

# Bible §15: chapel, Watch, archive and severe moments keep their dignity:
# no running jokes, mishaps or rivalries for these.
DIGNIFIED_VOICES = {"solemn", "watch"}
DIGNIFIED_IDS = {"T.N13", "M.N07", "M.N08", "A.N07", "GDE.NPC.M.D07.1", "GDE.NPC.A.D07.1"}

# Lineage-aware lines (PX03-074; founder 2026-12-05: NPC-specific). Each
# reviewed NPC speaks in its own voice about its own trade, with one line per
# context: "Family" (no Path chosen yet), "Match" (the Path's element is the
# lineage family) and "Cross" (a different Path). Placeholders: {lineage}
# (display name), {element} (World.Family.<family> word), {path} (Path id).
# No line says what a lineage's people are like, and no lineage is named.
LINEAGE_NPCS = ["T.N2", "T.N5", "T.N13", "M.N02", "M.N07", "M.N17", "A.N07", "A.N19"]
LINEAGE = {
    "T.N2": {  # Professor Elowen, researcher (bubbling experiments)
        "Family": "{lineage}, of the {element} family! Splendid. I have a cupboard of {element} notes waiting for a fresh opinion.",
        "Match": "{lineage}, and the {path} Path! Your family and your Path agree. Most of my experiments never manage that.",
        "Cross": "{lineage} by birth, {path} by choice. Mixing {element} with something new? That is how I made my best mistakes.",
    },
    "T.N5": {  # Silas Wren, wandmaker (dry)
        "Family": "{lineage}, eh? I keep a few cores that hum near {element} hands. The rest is practice, same as anyone.",
        "Match": "{lineage}, walking the {path} Path. The core will like you. Your aim is still your own problem.",
        "Cross": "{lineage}, on the {path} Path. Good. A wand learns whatever you keep asking of it.",
    },
    "T.N13": {  # Archivist Weller, Watch archivist (formal)
        "Family": "{lineage}. The Watch registers note the family and nothing more. Your record starts blank.",
        "Match": "{lineage}, entered under the {path} Path. Consistent. I appreciate a tidy line in the ledger.",
        "Cross": "{lineage}, entered under the {path} Path. The registers allow it, and so do I. Families do not choose Paths; people do.",
    },
    "M.N02": {  # Pella Page, librarian (wry)
        "Family": "{lineage}? The {element} shelves are on the left. Return the books in the order you found them, please.",
        "Match": "{lineage}, reading for the {path} Path. You will want the {element} section. Take the second copy; the first one is sulking.",
        "Cross": "{lineage}, reading for the {path} Path. Cross-shelving. My favourite kind of reader, and my least favourite to catalogue.",
    },
    "M.N07": {  # Arden Quire, archivist (dignified)
        "Family": "{lineage}. Moonspire keeps older {element} records than most. You may read them; you need not live by them.",
        "Match": "{lineage}, on the {path} Path. The old records would call that expected. I prefer to call it chosen.",
        "Cross": "{lineage}, on the {path} Path. The archive has a folder for that. It is thinner than it should be. Add to it.",
    },
    "M.N17": {  # Rhea Index, registrar (wry, verification first)
        "Family": "{lineage}, {element} family. Registered. Everything else about you is still unverified, which is the fun part.",
        "Match": "{lineage}, Path: {path}. Both fields filled, both stamped. Do try to make the rest of the form interesting.",
        "Cross": "{lineage} with the {path} Path? Some clerks raise an eyebrow. I raise a stamp. Registered.",
    },
    "A.N07": {  # Cyr Seal, record keeper (civic, dignified)
        "Family": "{lineage}. The Dominion seals record a family once. What you earn here gets its own seal.",
        "Match": "{lineage}, {path} Path. Recorded under both. The Dominion values a plain record.",
        "Cross": "{lineage}, {path} Path. Recorded. A lineage is where a record starts, not where it ends.",
    },
    "A.N19": {  # Nial Relic, registrar (generous collector)
        "Family": "{lineage}! There is an old {element} trinket on my third shelf that has been waiting for company. Ask if you would like to see it.",
        "Match": "{lineage}, on the {path} Path! Then this {element} relic will feel like home. Mind the chip on the left side.",
        "Cross": "{lineage}, and the {path} Path besides! My shelves love a visitor who does not fit one label.",
    },
}
# {element} words per lineage family (Config/Lineages family ids).
FAMILY_WORDS = {"Fire": "fire", "Frost": "frost", "Storm": "storm", "Earth": "earth",
                "Light": "light-magic", "Shadow": "shadow", "Arcane": "arcane"}

# Rewrites of weak or teasing candidate routine lines (all ages, no shaming).
ROUTINE_REWRITES = {
    "T.N1": "Boots by the fire, stories by the bar. That is the house rule.",
    "T.N6": "The law is not a riddle. The signs are posted for a reason.",
    "T.N9": "A spectacular miss still teaches something. Usually where not to stand.",
    "T.N11": "A brave face is lovely. A bandage is better.",
    "M.N01": "The chalk is not responsible for anyone's arithmetic. Least of all mine.",
    "M.N03": "That was meant to bubble, not applaud. Still, I will take applause.",
}

# The 79 0.47 roster NPCs: the candidate "routine" repeated the greeting plus
# an editorial note, so each gets a new occupational line (no spoilers).
GDE_ROUTINE = {
    "GDE.NPC.H.D01.1": "Two scales, two ledgers. If they ever agree, I will frame the day.",
    "GDE.NPC.H.D01.2": "Night bread for the night workers. Somebody has to keep the lamplighters fed.",
    "GDE.NPC.H.D02.1": "Every name stays on the register. Even the ones the flood tried to take.",
    "GDE.NPC.H.D02.2": "Rain gauges, river marks, old maps. Water always leaves a signature.",
    "GDE.NPC.H.D03.1": "These seeds came through the flood. Stubborn little things. I like them.",
    "GDE.NPC.H.D03.2": "Gate shut, channel clear. I check it twice; folk check me three times.",
    "GDE.NPC.H.D04.1": "Hear that? A missing tooth in the wheel. I count it every night.",
    "GDE.NPC.H.D04.2": "I leave this strip of reeds standing. The birds have a lease on it.",
    "GDE.NPC.H.D05.1": "Two green, one white: that is the Dawnrunner. I know every ship by her lanterns.",
    "GDE.NPC.H.D05.2": "Over, under, pull. A good knot holds longer than a promise.",
    "GDE.NPC.H.D06.1": "Soup's on. There is always one more bowl than guests. Habit.",
    "GDE.NPC.H.D06.2": "Lost something? Ask the night porter. The floorboards tell me everything.",
    "GDE.NPC.H.D07.1": "I keep the mourners' candle stubs, every one. Somebody lit them for someone.",
    "GDE.NPC.H.D07.2": "Deep letters last longest. I carve every name like it matters, because it does.",
    "GDE.NPC.H.D08.1": "Gentle hands for old stones. They have held on long enough.",
    "GDE.NPC.H.D08.2": "Faded names are still names. I just read slower.",
    "GDE.NPC.H.D09.1": "Those tracks? A fox with somewhere to be. Not every creature is a threat.",
    "GDE.NPC.H.D09.2": "The kiln burns around the old tree, never through it. We have an agreement.",
    "GDE.NPC.H.D10.1": "Silver polished, places set. I keep the staff ledger as carefully as the family one.",
    "GDE.NPC.H.D10.2": "One more board and this wing is safe. Probably. Mostly. Soon.",
    "GDE.NPC.S.D01.1": "No record, no sale. Salvage without a story is a mystery with a price tag.",
    "GDE.NPC.S.D01.2": "Lift, swing, lower. One day I will unload a crate onto my own berth.",
    "GDE.NPC.S.D02.1": "Water goes where the canal says. Usually. I am keeping notes on 'usually'.",
    "GDE.NPC.S.D02.2": "High water, low water: I know a safe route for both.",
    "GDE.NPC.S.D03.1": "Seals checked, crates counted. A missing seal means questions, not accusations.",
    "GDE.NPC.S.D03.2": "This cask will hold under pressure. Magical pressure too, if I get it right.",
    "GDE.NPC.S.D04.1": "Every rejected die stays in this drawer. Mistakes make the best evidence.",
    "GDE.NPC.S.D04.2": "An old levy, still collected. I will find where it ends, if it ends.",
    "GDE.NPC.S.D05.1": "Fifty-two lamps on this bridge. I count them every foggy night.",
    "GDE.NPC.S.D05.2": "Ropes tight, planks sound. The walkers' side gets my best work.",
    "GDE.NPC.S.D06.1": "A returned spoon, a chipped cup, one glove. Every object comes home with a story.",
    "GDE.NPC.S.D06.2": "Rescued plants, all of them. The glasshouse is full and I keep finding more.",
    "GDE.NPC.S.D07.1": "Every tunnel needs an exit you can see. That is my whole rule.",
    "GDE.NPC.S.D07.2": "Do not trust that valve's label. Trust the one I chalked.",
    "GDE.NPC.S.D08.1": "Missing kit comes back through proper reports. Paperwork keeps people safe.",
    "GDE.NPC.S.D08.2": "Down, around, back up. I map the safe ways to pull folk out of the basin.",
    "GDE.NPC.S.D09.1": "Old hull, old marks. I repair the wood and keep the history.",
    "GDE.NPC.S.D09.2": "These tools belonged to a master. I am tracing where every one has been.",
    "GDE.NPC.S.D10.1": "False warnings go in the log too. The sea deserves an honest record.",
    "GDE.NPC.S.D10.2": "Somewhere under all this is the original stone line. I will find it.",
    "GDE.NPC.M.D01.1": "Show me, do not recite it. A good demonstration beats a perfect answer.",
    "GDE.NPC.M.D01.2": "Failed an exam? Your work still counts. I will make sure of it.",
    "GDE.NPC.M.D02.1": "Margin notes are precious. Somebody argued with this book two hundred years ago.",
    "GDE.NPC.M.D02.2": "Shelf four moved again. Or someone moved it. The index will tell.",
    "GDE.NPC.M.D03.1": "Readings at minus impossible. Careful notes, careful hands, no living test subjects.",
    "GDE.NPC.M.D03.2": "Brittle valve, gentle wrench. Cold metal hates hurry.",
    "GDE.NPC.M.D04.1": "There is no shortcut I would advertise. Safe and slow gets everyone home.",
    "GDE.NPC.M.D04.2": "A missing step is a mapping job before it is a building job.",
    "GDE.NPC.M.D05.1": "Polish, check, polish again. A vanished star deserves a clear lens.",
    "GDE.NPC.M.D05.2": "A cloud shaped like a dragon. Logged under 'probably cloud'.",
    "GDE.NPC.M.D06.1": "Copying errors stay beside their corrections. Mistakes teach too.",
    "GDE.NPC.M.D06.2": "Thread from the coast, thread from the peaks. Bindings remember where they came from.",
    "GDE.NPC.M.D07.1": "Every record deserves an appeal. Even the ones kept locked away.",
    "GDE.NPC.M.D07.2": "This ward lock is tired. I am designing a kinder one.",
    "GDE.NPC.M.D08.1": "Every emergency release, documented. No one gets trapped on my watch.",
    "GDE.NPC.M.D08.2": "Provenance first, value second. Where something has been matters.",
    "GDE.NPC.M.D09.1": "Document it, sketch it, then move it. Never the other way round.",
    "GDE.NPC.M.D09.2": "One stone at a time. The arch has waited this long; it can wait for care.",
    "GDE.NPC.M.D10.1": "Message received. Message acknowledged. Acknowledged again, to be sure.",
    "GDE.NPC.M.D10.2": "There is an echo on the line older than the relay. I will find its source.",
    "GDE.NPC.A.D01.1": "Lost your bearings? Take a route marker. I keep spares for everyone.",
    "GDE.NPC.A.D01.2": "Latch checked, latch double-checked. Gravity gets no second chances up here.",
    "GDE.NPC.A.D02.1": "Every plea, in order, with a date. Being heard starts with being filed.",
    "GDE.NPC.A.D02.2": "Names first. A petitioner is a person, not a case number.",
    "GDE.NPC.A.D03.1": "These seeds are for planting, not for picking pretty. Please.",
    "GDE.NPC.A.D03.2": "Anchor lines checked. Root ties checked. Please do not bounce on the walkway.",
    "GDE.NPC.A.D04.1": "This reflection disagrees with the road. I am mapping which one is honest.",
    "GDE.NPC.A.D04.2": "Repair the crack, keep the maker's mark. A mirror should remember who made it.",
    "GDE.NPC.A.D05.1": "The old stress marks on these tools remember every hard day they have had.",
    "GDE.NPC.A.D05.2": "Spare capacity is not waste. It keeps a bridge standing on a bad day.",
    "GDE.NPC.A.D06.1": "Royal owners on the left, the people who made it on the right. Both get recorded.",
    "GDE.NPC.A.D06.2": "This robe has a history older than the palace. I am tracing every stitch.",
    "GDE.NPC.A.D07.1": "Maps belong in the public catalogue. I am bringing them back one by one.",
    "GDE.NPC.A.D07.2": "Fragment twelve fits fragment forty. Slowly, the border comes back.",
    "GDE.NPC.A.D08.1": "An abort is a success if everyone walks away safe. I log every one.",
    "GDE.NPC.A.D08.2": "The reserve dips, then refills. I would like to know who is paying it back.",
    "GDE.NPC.A.D09.1": "A replica is labelled as a replica. Honesty is part of the display.",
    "GDE.NPC.A.D09.2": "Provenance chains, link by link. The oldest ones take the longest.",
    "GDE.NPC.A.D10.1": "One berth stays open. Always. Someone may need it coming home.",
}

JOKES = {  # PX03-077: limited, three steps, one step per session at most
    "T.N1": [
        "Wipe your boots. No, the other boots.",
        "I have started a collection of the mud folk bring in. It has its own shelf now.",
        "The mud shelf is full. I am naming the next one after you.",
    ],
    "T.N3": [
        "Still got all ten fingers? Good. Keep counting.",
        "Nine apprentices counted their fingers today. Ten each. A record.",
        "I am thinking of a sign: 'Fingers are not tongs.' Too subtle?",
    ],
    "T.N12": [
        "Did I tell you about the time I sold a hat to a ghost? It paid in fog.",
        "The ghost came back. It wants a matching scarf.",
        "Business is booming with the ghost market. Very quiet customers.",
    ],
    "M.N12": [
        "I catalogued the catalogue. Then I catalogued that.",
        "There is now an index of my indexes. It is very slim.",
        "Someone asked where the index of indexes is filed. Under I, obviously.",
    ],
    "S.N17": [
        "Fastest courier in Silverport. Second fastest is my shadow.",
        "My shadow arrived first today. I am filing a complaint.",
        "My shadow and I agreed on a tie. It still will not carry anything.",
    ],
    "GDE.NPC.H.D01.2": [
        "The oven hummed this morning. I did not hum back. Progress.",
        "It hummed a whole verse today. I bit my lip the entire time.",
        "Fine. I hummed. The bread came out wonderful. Do not tell anyone.",
    ],
}

MISHAPS = {  # PX03-078: harmless, cosmetic puff at the NPC (no damage, no effect)
    "T.N2": ("Oh! That was not supposed to fizz. Note it down: it fizzes.", "Bubbles"),
    "M.N03": ("Steady, steady... and it has made a small cloud. A friendly cloud.", "Puff"),
    "M.N13": ("Goggles on. Good. Because that vial just sneezed.", "Puff"),
    "S.N09": ("Who left a spring loose? Oh. Me. Never mind.", "Chips"),
    "A.N15": ("Test seventeen: the hammer bounced. Test eighteen: I duck first.", "Sparkle"),
    "M.N20": ("Every line tingles on Tuesdays. My eyebrows know it.", "Sparkle"),
    "GDE.NPC.M.D03.2": ("The valve whistled at me. I whistled back. It stopped. Science.", "Puff"),
}

RIVALRIES = [  # PX03-076: professional disagreements between NPCs who work side by side
    ("T.N2", "T.N3", "Garrick, my new display lens is perfectly stable.",
     "Perfectly stable until someone breathes near it. Let me check the casing."),
    ("T.N4", "T.N12", "Felix, you cannot price a teapot by how good its story is.",
     "Tilda, a teapot with a story is a teapot that sells."),
    ("T.N9", "T.N11", "Nessa, my students learn faster with a few bumps.",
     "Your students learn faster, Rowan. My bandages run out faster."),
    ("H.N05", "H.N02", "Marta, your herbs keep wandering into my dough.",
     "And your crumbs keep wandering into my tea. Call it a fair trade."),
    ("S.N11", "S.N01", "Ada, cargo gets weighed before it sails. Every crate.",
     "Brin, the tide does not wait for your scales."),
    ("M.N05", "M.N15", "Cato, your lens shows seven stars where I counted six.",
     "Then count again, Neri. The lens is ground true. The sky is the one changing."),
    ("A.N03", "A.N13", "Fara, a garden is for blooming, not for keeping seeds in jars.",
     "Pavo, every bloom you love started in one of my jars."),
]

AMBIENT = {  # PX03-079 / PX05-34: regional ordinary life, weather and events
    "T": {
        "Calm1": "Have you tried the stew? Nobody knows what is in it, which is half the charm.",
        "Calm2": "The map board gets busier every evening. Everyone wants the next adventure.",
        "Night": "Late crowd tonight. The fire is doing most of the talking.",
        "Event": "Travellers say something is stirring out in the regions. The map board will know.",
    },
    "H": {
        "Calm1": "Market day again. The bread smells better than the gossip.",
        "Calm2": "Hollowmere is small, but it never runs out of stories.",
        "Night": "Lanterns are going up along the lanes. Hollowmere looks kinder at night.",
        "Rain": "Rain on the barley. The farmers will be smiling, quietly.",
        "Fog": "Fog off the river. Keep to the lanterns and you will be fine.",
        "Thunderstorm": "Storm over the mill. The old wheel loves this weather.",
        "Aurora": "Look up. The sky is doing that ribbon thing again.",
        "Event": "Something is going on across town. Folk are heading that way to help.",
    },
    "S": {
        "Calm1": "Ships in, ships out. Silverport never sleeps; it only dozes.",
        "Calm2": "Count your coins twice on the quay. Everyone else does.",
        "Night": "The bridge lamps are lit. Silverport by night is worth the walk.",
        "Rain": "Rain on the canals. Nobody minds; it was all water already.",
        "Fog": "Harbour fog. Listen for the bells and keep to the rails.",
        "Thunderstorm": "Storm on the breakwater. The signal keepers will be busy tonight.",
        "Aurora": "Even the gulls stopped to look at that sky.",
        "Event": "There is a stir on the docks. Folk say there is work for willing hands.",
    },
    "M": {
        "Calm1": "Quiet, please. Moonspire thinks better in silence.",
        "Calm2": "Students, scholars, snow. Moonspire's three seasons.",
        "Night": "Night already? The observatory crowd will be cheerful.",
        "Rain": "Sleet on the stairs. Hold the rail and take it slow.",
        "Fog": "Cloud on the peaks. Even the stairs look thoughtful today.",
        "Thunderstorm": "The relay lines are humming with the storm.",
        "Aurora": "An aurora! Somewhere an astronomer is very happy.",
        "Event": "Something has the whole academy talking. Follow the crowd, carefully.",
    },
    "A": {
        "Calm1": "Up here the horizon feels close enough to touch.",
        "Calm2": "The Dominion runs on ceremony and very tall staircases.",
        "Night": "The stars come so near at night. Mind you do not walk into one.",
        "Rain": "Rain falls sideways up here sometimes. Just a little. Do not stare.",
        "Fog": "Mist on the causeway. The mirrors look even stranger in it.",
        "Thunderstorm": "Storm over the anchors. They hold. They always hold.",
        "Aurora": "The sky is showing off again. The palace pretends not to notice.",
        "Event": "The court is buzzing. Something out there needs attention.",
    },
}

# ---------------------------------------------------------------------------
# The 46 vignettes (Magical_moments_46.csv): runtime binding, greybox prop,
# motion, motif and optional reaction. anchor = a real catalog anchor id.
# ---------------------------------------------------------------------------
# id: (anchor, shape, size, rgb, motion, motif, react|None, night)
MOMENTS = {
    "PX-MOM-001": ("H.D01.public-intake", "Block", (2, 0.4, 1.4), (170, 120, 70), "Slide", "Dust", None, False),
    "PX-MOM-002": ("H.D02.public-intake", "Block", (0.2, 1.5, 2), (190, 60, 50), "Sway", "Leaves", None, False),
    "PX-MOM-003": ("H.D03.public-intake", "Block", (4, 0.6, 4), (220, 190, 100), "Sway", "Pollen", None, False),
    "PX-MOM-004": ("H.D04.public-intake", "Ball", (1, 1, 1), (200, 190, 160), "Spin", "Dust", None, False),
    "PX-MOM-005": ("H.D05.public-intake", "Cylinder", (0.6, 2, 2), (170, 140, 90), "Spin", "Motes", None, False),
    "PX-MOM-006": ("H.D06.public-intake", "Ball", (1, 1, 1), (255, 200, 120), "Glow", "Lantern", "Ignite", False),
    "PX-MOM-007": ("H.D07.public-intake", "Block", (1, 1.5, 0.3), (160, 155, 145), "Glow", "Calm", None, False),
    "PX-MOM-008": ("H.D08.public-intake", "Block", (1, 1.2, 0.6), (140, 140, 135), "Glow", "Motes", None, True),
    "PX-MOM-009": ("H.D09.public-intake", "Ball", (0.4, 0.4, 0.4), (170, 230, 140), "Bob", "Motes", None, False),
    "PX-MOM-010": ("H.D10.public-intake", "Block", (2, 0.1, 1.2), (130, 90, 70), "Shake", "Dust", "Clean", False),
    "PX-MOM-011": ("S.D01.public-intake", "Block", (0.2, 0.2, 1.2), (240, 235, 220), "Bob", "Sparkle", None, False),
    "PX-MOM-012": ("S.D02.public-intake", "Block", (3, 0.1, 1), (110, 160, 210), "Glow", "Wisp", "Freeze", False),
    "PX-MOM-013": ("S.D03.public-intake", "Cylinder", (2, 1.6, 1.6), (150, 105, 65), "Spin", "Chips", None, False),
    "PX-MOM-014": ("S.D04.public-intake", "Block", (1.6, 0.2, 0.6), (220, 190, 90), "Sway", "Coins", None, False),
    "PX-MOM-015": ("S.D05.public-intake", "Ball", (0.8, 0.8, 0.8), (255, 210, 140), "Glow", "Lantern", "Ignite", True),
    "PX-MOM-016": ("S.D06.public-intake", "Ball", (1.4, 1.4, 1.4), (90, 150, 80), "Sway", "Leaves", None, False),
    "PX-MOM-017": ("S.D07.public-intake", "Block", (2, 2, 0.2), (90, 110, 120), "Glow", "Glow", "Illuminate", False),
    "PX-MOM-018": ("S.D08.public-intake", "Block", (0.2, 1.2, 1.8), (70, 100, 170), "Sway", "Pulse", None, False),
    "PX-MOM-019": ("S.D09.public-intake", "Block", (0.3, 0.3, 1.4), (160, 160, 170), "Bob", "Sparkle", "Levitate", False),
    "PX-MOM-020": ("S.D10.public-intake", "Block", (0.2, 2, 0.2), (120, 120, 130), "Glow", "Wisp", "Spark", False),
    "PX-MOM-021": ("M.D01.public-intake", "Block", (0.2, 0.2, 0.6), (245, 245, 240), "Bob", "Dust", None, False),
    "PX-MOM-022": ("M.D02.public-intake", "Block", (0.6, 0.9, 0.2), (120, 70, 60), "Slide", "Pages", "Levitate", False),
    "PX-MOM-023": ("M.D03.public-intake", "Cylinder", (0.4, 1, 0.4), (170, 220, 230), "Glow", "Bubbles", None, False),
    "PX-MOM-024": ("M.D04.public-intake", "Block", (2, 0.2, 1), (235, 240, 250), "Glow", "Haze", "Freeze", False),
    "PX-MOM-025": ("M.D05.public-intake", "Ball", (0.6, 0.6, 0.6), (200, 210, 255), "Glow", "Stars", "Illuminate", True),
    "PX-MOM-026": ("M.D06.public-intake", "Block", (0.1, 0.8, 0.2), (180, 40, 50), "Slide", "Pages", None, False),
    "PX-MOM-027": ("M.D07.public-intake", "Block", (1, 2, 0.2), (60, 55, 70), "Glow", "Seal", None, False),
    "PX-MOM-028": ("M.D08.public-intake", "Block", (1.6, 1.6, 0.2), (200, 225, 240), "Glow", "Frost", "Freeze", False),
    "PX-MOM-029": ("M.D09.public-intake", "Block", (1.2, 1.6, 0.2), (190, 225, 240), "Glow", "Crystal", None, False),
    "PX-MOM-030": ("M.D10.public-intake", "Block", (0.4, 3, 0.4), (140, 140, 150), "Glow", "Crackle", "Spark", False),
    "PX-MOM-031": ("A.D01.public-intake", "Cylinder", (0.3, 4, 4), (220, 200, 150), "Spin", "Links", None, False),
    "PX-MOM-032": ("A.D02.public-intake", "Block", (0.8, 0.1, 1), (240, 230, 200), "Bob", "Pages", "Levitate", False),
    "PX-MOM-033": ("A.D03.public-intake", "Ball", (0.8, 0.8, 0.8), (240, 160, 200), "Glow", "Bloom", None, False),
    "PX-MOM-034": ("A.D04.public-intake", "Block", (0.6, 0.6, 0.6), (220, 240, 255), "Spin", "Ray", "Illuminate", False),
    "PX-MOM-035": ("A.D05.public-intake", "Block", (1, 0.8, 0.6), (80, 80, 90), "Glow", "Sparks", "Ignite", False),
    "PX-MOM-036": ("A.D06.public-intake", "Ball", (0.8, 0.8, 0.8), (255, 220, 150), "Glow", "Lantern", "Ignite", True),
    "PX-MOM-037": ("A.D07.public-intake", "Block", (1.2, 1.2, 0.2), (150, 130, 90), "Glow", "Seal", None, False),
    "PX-MOM-038": ("A.D08.public-intake", "Block", (0.3, 4, 0.3), (200, 190, 230), "Glow", "Runes", None, False),
    "PX-MOM-039": ("A.D09.public-intake", "Block", (1, 1.2, 1), (180, 170, 150), "Glow", "Glow", "Illuminate", False),
    "PX-MOM-040": ("A.D10.public-intake", "Ball", (0.5, 0.5, 0.5), (240, 240, 255), "Glow", "Stars", None, True),
    "PX-MOM-041": ("T.N1.work", "Block", (0.5, 0.7, 0.5), (150, 110, 70), "Slide", "Dust", "Animate", False),
    "PX-MOM-042": ("T.N2.work", "Cylinder", (0.4, 1, 0.4), (170, 230, 200), "Glow", "Bubbles", None, False),
    "PX-MOM-043": ("H.HOME.public-intake", "Ball", (0.5, 0.5, 0.5), (255, 220, 150), "Glow", "Motes", None, False),
    "PX-MOM-044": ("S.HOME.public-intake", "Ball", (0.6, 0.6, 0.6), (220, 240, 255), "Glow", "Ray", "Ignite", False),
    "PX-MOM-045": ("M.HOME.public-intake", "Block", (1.2, 1.2, 0.1), (220, 235, 250), "Glow", "Frost", "Freeze", False),
    "PX-MOM-046": ("A.HOME.public-intake", "Ball", (0.4, 0.4, 0.4), (235, 225, 255), "Glow", "Stars", None, True),
}

WORLD_TEXT = {  # world presentation copy (Strings048/World)
    "World.Door.Greet1": "The door hums a quiet welcome.",
    "World.Door.Greet2": "The latch gives a friendly little click.",
    "World.Viewpoint.BellTower": "Bell Tower: all of Hollowmere spread out below.",
    "World.Viewpoint.InnTerrace": "Inn terrace: chimneys, lanterns and the square below.",
    "World.Viewpoint.WatchtowerHill": "Watchtower Hill: the road runs north to the cliffs.",
    "World.Underground.Crypt": "Cool stone and candle wax. The crypt keeps its quiet.",
    "World.Underground.MillBasement": "Flour dust and old timber under the mill.",
    "World.Underground.Sewer": "Dripping water and echoes in the sewers.",
    "World.Weather.Clear": "The clouds part. Light spills across the rooftops.",
    "World.Weather.Rain": "Rain sweeps in, soft and steady.",
    "World.Weather.Fog": "Fog rolls in and softens every edge.",
    "World.Weather.Thunderstorm": "Thunder rumbles somewhere far off.",
    "World.Weather.Aurora": "Ribbons of light ripple across the sky.",
    "World.Phenomenon.T": "Sparks dance up from the hearth.",
    "World.Phenomenon.H": "Seed-lights drift across Hollowmere.",
    "World.Phenomenon.S": "Sea-spray ribbons curl over Silverport.",
    "World.Phenomenon.M": "Frost glints hang in the Moonspire air.",
    "World.Phenomenon.A": "Star motes drift past the Dominion's edges.",
    "World.Phenomenon.H.HOME": "Warm motes drift between the Willowbrook windows.",
    "World.Phenomenon.S.HOME": "Glass lanterns throw rainbows across Silvergrove.",
    "World.Phenomenon.M.HOME": "Frost patterns bloom on Mooncrest panes.",
    "World.Phenomenon.A.HOME": "A slow star reflection crosses Aetherhaven.",
    "World.Rare.Starfall": "A soft starfall drifts down.",
    "World.Rare.Comet": "A comet slides quietly across the sky.",
    "World.Rare.Lanternmoths": "Lantern moths rise from the grass.",
    "World.Fixture.Illuminate": "The lantern catches and glows.",
    "World.Fixture.Levitate": "The weight lifts on a ribbon of light.",
    "World.Fixture.Detect": "A resonance ripples outward.",
    "World.Fixture.Restore": "Cracks knit together with a soft shimmer.",
    "World.Fixture.RuneRead": "The rune glows as its words surface.",
    "World.Fixture.Ground": "The charge runs harmlessly into the ground.",
    "World.Reveal.Solved": "Something hidden settles into view.",
    "World.Reveal.Repaired": "The way is whole again.",
    "World.Reveal.Grounded": "The crackling barrier fades.",
    "Ui.WorldAmbienceController.Discovered": "Discovered",
    "Ui.WorldAmbienceController.Close": "Close",
    "Ui.WorldAmbienceController.Moment": "{title}",
    "Ui.NpcLineController.Speaker": "{name}: {text}",
}

REGION_OF_SITE = {"TAVERN": "T"}


def key_id(npc_id):
    # Strings keys accept letters, digits and dots only.
    return re.sub(r"[^A-Za-z0-9.]", "", npc_id)


def lua_str(s):
    return json.dumps(s, ensure_ascii=False)


def roster_ids(repo):
    text = open(os.path.join(repo, "src/server/Config/NpcRoster047.luau"), encoding="utf-8").read()
    out = {}
    for m in re.finditer(r'id = "(GDE\.NPC\.[^"]+)",\s*name = "([^"]+)",\s*role = "([^"]+)",\s*region = "([A-Z])"', text):
        out[m.group(1)] = {"name": m.group(2), "role": m.group(3), "region": m.group(4)}
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bible", required=True)
    ap.add_argument("--repo", default=".")
    args = ap.parse_args()
    repo = args.repo
    rows = list(csv.DictReader(open(os.path.join(args.bible, "Content/NPC_dialogue_180.csv"), encoding="utf-8")))
    moments = list(csv.DictReader(open(os.path.join(args.bible, "Content/Magical_moments_46.csv"), encoding="utf-8")))
    catalog = {n["id"]: n for n in json.load(open(os.path.join(repo, "content/0.4.2/catalog/npcs.json"), encoding="utf-8"))}
    anchors = {a["id"]: a for a in json.load(open(os.path.join(repo, "content/0.4.2/catalog/anchors.json"), encoding="utf-8"))}
    roster = roster_ids(repo)

    strings = {}
    sets = []
    unbound, rewritten, rejected = [], [], []
    for row in rows:
        nid = row["npc_id"]
        if nid in catalog:
            role, region = catalog[nid]["role"], nid.split(".")[0]
        elif nid in roster:
            role, region = roster[nid]["role"], roster[nid]["region"]
        else:
            unbound.append((nid, row["name"], "no runtime NPC with this id"))
            continue
        voice = ROLE_VOICE.get(role.strip())
        if voice is None:
            sys.exit(f"no voice for role {role!r} ({nid})")
        k = key_id(nid)
        if nid in GDE_ROUTINE:
            routine = GDE_ROUTINE[nid]
            rejected.append((nid, "routine", "repeats the greeting plus an editorial note; new occupational line"))
            rejected.append((nid, "verified_success", "district mystery solution, already NpcRoster.<id>.Success after discovery (0.47)"))
            success = None
        else:
            routine = ROUTINE_REWRITES.get(nid, row["routine"])
            if nid in ROUTINE_REWRITES:
                rewritten.append((nid, row["routine"], routine))
            success = row["verified_success"]
        strings[f"World.Npc.{k}.Routine"] = routine
        if success:
            strings[f"World.Npc.{k}.Success"] = success
        dignified = voice in DIGNIFIED_VOICES or nid in DIGNIFIED_IDS
        if dignified and (nid in JOKES or nid in MISHAPS):
            sys.exit(f"dignified NPC {nid} has a joke / mishap")
        sets.append({
            "id": nid, "key": k, "voice": voice,
            "region": "T" if nid.startswith("T.") else region,
            "reacts": ["quest"] + REACTS[voice],
            "success": success is not None, "dignified": dignified,
            "lineage": nid in LINEAGE_NPCS, "joke": nid in JOKES, "mishap": MISHAPS.get(nid, (None, None))[1],
        })
    ids = {s["id"] for s in sets}
    for nid in list(JOKES) + list(MISHAPS) + LINEAGE_NPCS:
        assert nid in ids, nid
    for a, b, _, _ in RIVALRIES:
        assert a in ids and b in ids, (a, b)
        for n in (a, b):
            s = next(x for x in sets if x["id"] == n)
            assert not s["dignified"], n

    for voice, lines in VOICES.items():
        for name, text in lines.items():
            strings[f"World.Voice.{voice}.{name}"] = text
    for nid, steps in JOKES.items():
        for i, text in enumerate(steps, 1):
            strings[f"World.Joke.{key_id(nid)}.{i}"] = text
    for nid, (text, _) in MISHAPS.items():
        strings[f"World.Mishap.{key_id(nid)}"] = text
    for i, (a, b, la, lb) in enumerate(RIVALRIES, 1):
        strings[f"World.Rivalry.{i}.A"] = la
        strings[f"World.Rivalry.{i}.B"] = lb
    for region, lines in AMBIENT.items():
        for name, text in lines.items():
            strings[f"World.Ambient.{region}.{name}"] = text
    for nid, contexts in LINEAGE.items():
        for ctx, text in contexts.items():
            strings[f"World.Lineage.{key_id(nid)}.{ctx}"] = text
    for family, word in FAMILY_WORDS.items():
        strings[f"World.Family.{family}"] = word

    # moments
    moment_rows = []
    for m in moments:
        mid = m["id"]
        anchor, shape, size, color, motion, motif, react, night = MOMENTS[mid]
        if anchor not in anchors:
            sys.exit(f"moment {mid}: anchor {anchor} is not a catalog anchor")
        site = anchors[anchor]["site"]
        n = int(mid.split("-")[-1])
        strings[f"World.Moment.{n}"] = m["title"].strip()
        moment_rows.append((mid, n, site, anchor, shape, size, color, motion, motif, react, night))
    strings.update(WORLD_TEXT)

    # ---- write NpcLines048.luau
    out = []
    w = out.append
    w("--!strict")
    w("-- GENERATED by tools/audit/world048.py (edit the generator, then re-run it):")
    w("-- 0.48 WP05 contextual NPC line sets (World048; docs/audits/0.48/WORLD.md).")
    w("-- One set per real runtime NPC id: the 101 catalog NPCs (content/0.4.2")
    w("-- npcs.json) and the 79 0.47 roster NPCs (server Config/NpcRoster047). Text")
    w("-- lives in Config/Strings048/World (keys World.Npc.<id>.*, World.Voice.*,")
    w("-- World.Joke.*, World.Mishap.*, World.Rivalry.*, World.Ambient.*,")
    w("-- World.Lineage.*). Lines are presentation only: they never grant a reward,")
    w("-- open a door, change a permission or move an NPC (Shared/Util/NpcLineRules,")
    w("-- NpcLineService). Greetings, quest hints, danger and rumors stay with")
    w("-- NpcService (Util/NpcDialogue, Util/NpcRapport); these sets add recognition,")
    w("-- verified-accomplishment reactions, occupational ambience, rivalries, running")
    w("-- jokes, harmless mishaps, lineage-aware lines and regional conversations.")
    w("")
    w("export type Set = {")
    w("\tvoice: string, -- Voices key")
    w('\tregion: string, -- "T" (Tavern) | "H" | "S" | "M" | "A": ambient conversations')
    w('\treacts: { string }, -- verified accomplishments it remarks on: "quest" (its own quests) | "boss" | "discovery" | "extraction" | "grimoire"')
    w("\troutine: string, -- Strings key: occupational ambience")
    w("\tsuccess: string?, -- Strings key: its own finished quest")
    w("\tdignified: boolean, -- chapel / Watch / archive: no jokes, mishaps or rivalries")
    w("\tlineage: boolean, -- may remark on the player's lineage (Lineage[id] lines)")
    w("\tjoke: boolean, -- has a running joke (Jokes)")
    w("\tmishap: string?, -- Config/Feedback.Motifs of its harmless mishap (Mishaps)")
    w("}")
    w("")
    w("local sets: { [string]: Set } = {")
    for s in sets:
        k = s["key"]
        reacts = ", ".join(lua_str(r) for r in s["reacts"])
        parts = [
            f'voice = {lua_str(s["voice"])}',
            f'region = {lua_str(s["region"])}',
            f"reacts = {{ {reacts} }}",
            f'routine = {lua_str("World.Npc." + k + ".Routine")}',
        ]
        if s["success"]:
            parts.append(f'success = {lua_str("World.Npc." + k + ".Success")}')
        parts.append(f'dignified = {str(s["dignified"]).lower()}')
        parts.append(f'lineage = {str(s["lineage"]).lower()}')
        parts.append(f'joke = {str(s["joke"]).lower()}')
        if s["mishap"]:
            parts.append(f'mishap = {lua_str(s["mishap"])}')
        w(f'\t[{lua_str(s["id"])}] = {{')
        for p in parts:
            w(f"\t\t{p},")
        w("\t},")
    w("}")
    w("")
    w("local voices: { [string]: { [string]: string } } = {")
    for voice, lines in VOICES.items():
        w(f"\t{voice} = {{")
        for name in lines:
            w(f'\t\t{name} = {lua_str("World.Voice." + voice + "." + name)},')
        w("\t},")
    w("}")
    w("")
    w("local jokes: { [string]: { string } } = {")
    for nid, steps in JOKES.items():
        keys = ", ".join(lua_str(f"World.Joke.{key_id(nid)}.{i}") for i in range(1, len(steps) + 1))
        w(f"\t[{lua_str(nid)}] = {{ {keys} }},")
    w("}")
    w("")
    w("local mishaps: { [string]: string } = {")
    for nid in MISHAPS:
        w(f'\t[{lua_str(nid)}] = {lua_str("World.Mishap." + key_id(nid))},')
    w("}")
    w("")
    w("export type Rivalry = { a: string, b: string, lines: { string } }")
    w("local rivalries: { Rivalry } = {")
    for i, (a, b, _, _) in enumerate(RIVALRIES, 1):
        w(f'\t{{ a = {lua_str(a)}, b = {lua_str(b)}, lines = {{ "World.Rivalry.{i}.A", "World.Rivalry.{i}.B" }} }},')
    w("}")
    w("")
    w("local ambient: { [string]: { [string]: string } } = {")
    for region, lines in AMBIENT.items():
        w(f"\t{region} = {{")
        for name in lines:
            w(f'\t\t{name} = {lua_str("World.Ambient." + region + "." + name)},')
        w("\t},")
    w("}")
    w("")
    w("-- lineage lines per reviewed NPC: Family (no Path yet) / Match / Cross")
    w("local lineage: { [string]: { Family: string, Match: string, Cross: string } } = {")
    for nid in LINEAGE_NPCS:
        k = key_id(nid)
        w(f'\t["{nid}"] = table.freeze({{')
        for ctx in ("Family", "Match", "Cross"):
            w(f'\t\t{ctx} = "World.Lineage.{k}.{ctx}",')
        w("\t}),")
    w("}")
    w("")
    w("for _, set in sets do")
    w("\ttable.freeze(set.reacts)")
    w("\ttable.freeze(set)")
    w("end")
    w("for _, group in { voices, ambient } do")
    w("\tfor _, lines in group do")
    w("\t\ttable.freeze(lines)")
    w("\tend")
    w("end")
    w("for _, steps in jokes do")
    w("\ttable.freeze(steps)")
    w("end")
    w("for _, rivalry in rivalries do")
    w("\ttable.freeze(rivalry.lines)")
    w("\ttable.freeze(rivalry)")
    w("end")
    w("")
    w("return table.freeze({")
    w("\tVersion = 1,")
    w("\tSets = table.freeze(sets),")
    w("\tVoices = table.freeze(voices),")
    w("\tJokes = table.freeze(jokes),")
    w("\tMishaps = table.freeze(mishaps),")
    w("\tRivalries = table.freeze(rivalries),")
    w("\tAmbient = table.freeze(ambient),")
    w("\tLineage = table.freeze(lineage),")
    w("})")
    open(os.path.join(repo, "src/shared/Config/NpcLines048.luau"), "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")

    # ---- write WorldMoments048.luau
    out = []
    w = out.append
    w("--!strict")
    w("-- GENERATED by tools/audit/world048.py (edit the generator, then re-run it):")
    w("-- 0.48 WP05 the 46 magical vignettes (bible Content/Magical_moments_46.csv;")
    w("-- World048). Each is bound to a real catalog anchor of its site (a public")
    w("-- staffed desk `<site>.public-intake`, or the Tavern staff work anchor) and")
    w("-- gets a small non-colliding greybox prop beside it (WorldMomentService).")
    w("-- The client (WorldAmbienceController) plays the vignette on a local visit:")
    w("-- once on arrival, then at most every Config/World048.Caps.MomentCooldown,")
    w("-- one ambient beat at a time, never in combat, suppressed by Reduced motion /")
    w("-- Minimal effects. `react`: the prop is also a Config/World048.Reactions")
    w("-- decoration. `night`: plays only at night (dusk vignettes). Final art 0.5.")
    w("")
    w("export type Moment = {")
    w("\tid: string, -- bible id")
    w("\tsite: string, -- catalog site (district, TAVERN or neighborhood)")
    w("\tanchor: string, -- catalog anchor id the prop stands beside")
    w("\ttitle: string, -- Strings key")
    w('\tshape: string, -- "Block" | "Ball" | "Cylinder"')
    w("\tsize: Vector3,")
    w("\tcolor: Color3,")
    w('\tmotion: string, -- "Slide" | "Sway" | "Spin" | "Bob" | "Glow" | "Shake"')
    w("\tmotif: string, -- Config/Feedback.Motifs")
    w("\treact: string?,")
    w("\tnight: boolean,")
    w("}")
    w("")
    w("local V = Vector3.new")
    w("local list: { Moment } = {")
    for (mid, n, site, anchor, shape, size, color, motion, motif, react, night) in moment_rows:
        sx, sy, sz = size
        r, g, b = color
        react_s = f", react = {lua_str(react)}" if react else ""
        w(f"\t{{ id = {lua_str(mid)}, site = {lua_str(site)}, anchor = {lua_str(anchor)}, title = \"World.Moment.{n}\", shape = {lua_str(shape)}, size = V({sx}, {sy}, {sz}), color = Color3.fromRGB({r}, {g}, {b}), motion = {lua_str(motion)}, motif = {lua_str(motif)}{react_s}, night = {str(night).lower()} }},")
    w("}")
    w("")
    w("local byAnchor: { [string]: Moment } = {}")
    w("local byId: { [string]: Moment } = {}")
    w("for _, moment in list do")
    w("\tassert(byAnchor[moment.anchor] == nil, `Duplicate moment anchor {moment.anchor}`)")
    w("\tbyAnchor[moment.anchor] = table.freeze(moment)")
    w("\tbyId[moment.id] = byAnchor[moment.anchor]")
    w("end")
    w("")
    w("return table.freeze({ List = table.freeze(list), ByAnchor = table.freeze(byAnchor), ById = table.freeze(byId) })")
    open(os.path.join(repo, "src/shared/Config/WorldMoments048.luau"), "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")

    # ---- write Strings048/World.luau
    out = []
    w = out.append
    w("--!strict")
    w("-- GENERATED by tools/audit/world048.py (edit the generator, then re-run it).")
    w("-- 0.48 World lane text (merged into Config/Strings; read through Shared/Util/Text).")
    w("-- Same key rules as Config/Strings: stable, namespaced, English, {name} placeholders.")
    w("")
    w("return {")
    for key in strings:
        w(f"\t[{lua_str(key)}] = {lua_str(strings[key])},")
    w("} :: { [string]: string }")
    open(os.path.join(repo, "src/shared/Config/Strings048/World.luau"), "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")

    print(f"sets {len(sets)} bound / {len(rows)} candidates; unbound {len(unbound)}; strings {len(strings)}; moments {len(moment_rows)}")
    for u in unbound:
        print("UNBOUND", *u)
    for r in rewritten:
        print("REWRITTEN", r[0], "|", r[1], "->", r[2])
    print(f"REJECTED {len(rejected)} candidate lines (GDE routine duplicates + spoiler success lines)")
    voices = {}
    for s in sets:
        voices[s["voice"]] = voices.get(s["voice"], 0) + 1
    print("voices", voices)


if __name__ == "__main__":
    main()
