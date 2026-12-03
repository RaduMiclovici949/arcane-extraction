--!strict
-- Sound captions (0.46 WP16, QOL.45). Every client sound cue calls
-- Captions.cue(text) next to its :Play(); CaptionController shows the text
-- when the "Sound captions" setting is on. No game logic.

local Captions = {}

local listeners: { (string) -> () } = {}

function Captions.cue(text: string)
	for _, listener in listeners do
		task.spawn(listener, text)
	end
end

function Captions.listen(listener: (string) -> ())
	table.insert(listeners, listener)
end

return Captions
