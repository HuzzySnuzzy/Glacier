-- ModuleScript: Gamemodes/Zombies/Bleep
--
-- SWEARING, BLEEPED ON REQUEST. The four's lines (Lines) are written as
-- they'd say them -- the pack is for 18+. With sv_zombies_voices_bleep on
-- (the lobby's Bleep Swearing), Voice runs every line through Bleep.Text
-- before anyone sees it, and each swear shows as #@$%.
--
-- STEMS go anywhere in a word ("fucking", "bullshit", "motherfucker" all
-- go). WORDS go only whole ("hell" goes, "hello" and "shell" stay; "ass"
-- goes, "pass" and "class" stay). Add a swear here when a line gets one;
-- tools/test_zombies_lines.lua fails on any line still showing one with
-- bleeping on. (Plain Lua, so the test can load it.)

local Bleep = {}

Bleep.MARK = "#@$%"

Bleep.STEMS = {
	"fuck", "shit", "bitch", "cunt", "bastard", "bollock", "vaffancul", "motherf",
	"scheiss", "arschloch", "godverdom", "klootzak",
}

Bleep.WORDS = {}
for _, w in ipairs({
	-- English
	"ass", "asses", "arse", "arses", "asshole", "assholes", "arsehole", "arseholes",
	"dumbass", "jackass", "badass", "smartass", "hardass", "damn", "damned", "damnit",
	"dammit", "goddamn", "goddamned", "goddamnit", "goddammit", "hell", "hellhole",
	"piss", "pissed", "pisses", "pissing", "crap", "crappy", "crapping", "dick", "dicks",
	"dickhead", "dickheads", "bugger", "buggered", "buggering", "prick", "pricks", "wank",
	"wanker", "wankers", "twat", "twats", "turd", "turds", "tit", "tits", "frickin", "friggin",
	-- German (Horst)
	"verdammt", "verdammte", "verdammter", "kacke", "arsch",
	-- Dutch (Gerrit)
	"verdomme", "kut", "lul", "zak",
	-- Norwegian and Italian, for lines of your own
	"faen", "helvete", "dritt", "cazzo", "merda", "stronzo", "stronzi", "minchia",
}) do
	Bleep.WORDS[w] = true
end

local function bad(word)
	local lw = string.lower(word)
	if Bleep.WORDS[lw] then return true end
	for _, stem in ipairs(Bleep.STEMS) do
		if string.find(lw, stem, 1, true) then return true end
	end
	return false
end

-- The line with every swear in it swapped for the mark.
function Bleep.Text(text)
	return (string.gsub(text, "%a+", function(word)
		if bad(word) then return Bleep.MARK end
		return nil
	end))
end

-- Whether a line has a swear in it at all.
function Bleep.Has(text)
	for word in string.gmatch(text, "%a+") do
		if bad(word) then return true end
	end
	return false
end

return Bleep
