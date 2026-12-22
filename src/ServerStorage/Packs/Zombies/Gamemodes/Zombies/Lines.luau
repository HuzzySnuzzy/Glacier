-- ModuleScript: Gamemodes/Zombies/Lines
--
-- WHAT THE FOUR SAY (Cast: who they are; Voice: when, and how often). For
-- now each line is shown as a subtitle. A line can carry its recording once
-- there is one:
--
--     "Down you go.",                                      -- text only
--     { text = "Down you go.", sound = 1234567890 },       -- with its audio
--
-- {name} in a line is the other one's name (who went down, who got you up).
--
-- Every country's cliches played for laughs, and no swearing: each one
-- curses the clean way where they're from (Maude's flamin' and crikey,
-- Einar's dagnabbit, Horst's Mist and Donnerwetter, Gerrit's potverdorie).
-- tools/test_zombies_lines.lua fails on any swear (Bleep's list), and Voice
-- bleeps one that slips in all the same (#@$%).
--
-- Lines are dealt like cards: every line of a moment is said once, in a
-- shuffled order, before any is said again. More lines = less repeating.
--
-- Moments (what sets each off is in Voice):
--   intro, round_start, round_end, special.<id>, kill, headshot, melee_kill,
--   multikill, crawler, last_zombie, hurt_low, downed, teammate_down,
--   revived, reviving, perk.<id> and perk.any (drinking one), box_good,
--   box_bad, box_special, box_move, upgrade, wallbuy, door, power,
--   powerup.<id>, trap, teleport, egg, idle, gameover, deny_points
-- banter: little exchanges between two of them, when they're close.

local L = {}

--=====================================================================
-- EINAR GRIMSTAD: American, from the Minnesota north woods (his grandpa
-- came over from Norway). Hunting guide. Few words, all dry. Guns,
-- football, hotdish, freedom, coffee, and no idea what a metre is.
--=====================================================================
L.einar = {
	intro = {
		{ text = "Huh. Thought I'd seen it all in deer season.", sound = 113348525054077 },
		{ text = "Alright. Boots laced, coffee drunk, safety off. Let 'em come.", sound = 126877212962965 },
		{ text = "Uff da. This is worse than the Fourth of July at my in-laws'.", sound = 92533137997076 },
	},
	round_start = {
		"Here they come.",
		"More of 'em. Course.",
		"Uff da. Again.",
		"Steady. Let 'em come to us.",
		"Another wave. I've seen worse blizzards.",
		"Opening day. Except this time we're the deer.",
	},
	round_end = {
		"Quiet. Good.",
		"That's that, for now.",
		"Time for coffee. There's never time for coffee.",
		"Huh. Not bad.",
		"Breathe while you can.",
	},
	special = {
		ice = {
			"Ice? Heck, that's just January in Duluth.",
			"Frozen ones. Back home we'd drill a hole and fish through 'em.",
			"Mind your step. They'll crack like the lake in March.",
		},
	},
	kill = {
		{ text = "Down.", sound = 102983348391271 },
		{ text = "Rest now.", sound = 133747472692513 },
		{ text = "One less.", sound = 94332859493545 },
		{ text = "That's that.", sound = 137357663295081 },
		{ text = "Back to sleep.", sound = 130150331010858 },
		{ text = "Huh.", sound = 81447319471549 },
		{ text = "Bagged one.", sound = 94063835779056 },
		{ text = "Clean kill. Grandpa'd be proud.", sound = 102591999525655 },
	},
	headshot = {
		"Clean.",
		"Between the eyes.",
		"Good shot. I'll say it once.",
		"Like a buck at two hundred yards.",
		"Steady hand. Forty years of deer camp.",
	},
	melee_kill = {
		"Up close. The old way.",
		"Field dressed.",
		"Like splitting firewood.",
		"Personal.",
	},
	multikill = {
		{ text = "Whole herd of 'em.", sound = 111842110069818 },
		{ text = "Huh. Several.", sound = 105979952958346 },
		{ text = "That's a good haul.", sound = 126055921531449 },
		{ text = "Bag limit's one? Nobody told me.", sound = 84797806405083 },
	},
	crawler = {
		"No legs. Still coming. I respect that.",
		"Crawling like a snapping turtle.",
		"Lost his legs. Not his appetite.",
	},
	last_zombie = {
		"One left. Don't get greedy.",
		"Last one. Take your time with it.",
		"That one's alone. Lone wolf. Shoot the wolf.",
	},
	hurt_low = {
		"Son of a gun, that stings.",
		"Bleeding a little. A lot. A little.",
		"Ope. I'm hit.",
		"Not dead. Just leaking.",
	},
	downed = {
		"Dagnabbit! I'm down!",
		"Man down! That's me!",
		"Down. Somebody throw a rope.",
		"Jeez Louise... help me up.",
	},
	teammate_down = {
		"{name}'s down! Move!",
		"{name} went down! Go!",
		"Get to {name}. Now.",
	},
	revived = {
		"Thank you, {name}. I owe you a coffee.",
		"Appreciate it, {name}. Don't make it a habit.",
		"Good hands, {name}.",
	},
	reviving = {
		"Up, {name}. Plenty of work left.",
		"On your feet, {name}. Lean on me.",
		"Up you come, {name}. Easy.",
	},
	perk = {
		any = {
			"Huh. Tastes like old rope.",
			"*burp* Ope. 'Scuse me.",
			"Bitter. Like church basement coffee. Good.",
			"Well. That's different.",
		},
		ironhide = {
			"Tastes like rust and courage. Hrrgh!",
			"Like chewing a tow chain. I feel solid.",
		},
		quickhands = {
			"*burp* Quick hands. Slow stomach.",
			"Fizzy. My fingers are tingling.",
		},
		rapidround = {
			"Ugh. Like licking a battery.",
			"Too sweet. My trigger finger likes it.",
		},
		fleetfoot = {
			"Light. Like snowshoes on fresh powder.",
			"Tastes like root beer. Run, old man.",
		},
		thirdhand = {
			"Another gun to carry. That's the American way.",
			"Tastes like lutefisk. Grandpa'd have loved it.",
		},
		secondwind = {
			"Huh. Salty. Like beef jerky.",
			"In case I die. Practical.",
		},
	},
	box_good = {
		"Now that is a proper tool.",
		"Huh. Lucky.",
		"I'll take that.",
		"Good. Real good.",
	},
	box_bad = {
		"Aw, heck. What is this?",
		"Junk. Like a foreign car.",
		"This box has a sense of humor. I don't.",
		"Huh. Useless.",
	},
	box_special = {
		"I don't know what this is. I'll shoot it anyway.",
		"That's not a gun. That's a tornado in a box.",
		"Strange thing. Strange box. Strange day.",
	},
	box_move = {
		"It's leaving. Typical.",
		"The box is gone. Like my ex-wife.",
		"Off it goes. Huh.",
		"Moved. Who moves a box?",
	},
	upgrade = {
		"It's heavier now. Better.",
		"That machine knows its trade.",
		"Huh. Purple. Fine.",
	},
	wallbuy = {
		"Off the wall. Like a gun rack.",
		"This'll do.",
		"Plain tool. Honest work.",
		"Paid for. Mine now.",
	},
	door = {
		"Open.",
		"Another room. More of 'em, I expect.",
		"Mind the draft.",
		"Through we go.",
	},
	power = {
		"Power. Like the cabin generator.",
		"Lights again. Missed 'em.",
		"There. Now we can see what's killing us.",
	},
	powerup = {
		fullreload = { "Ammo. Good.", "Full again. Like opening day." },
		onehit = { "One hit each. Make 'em count.", "They'll drop like flies." },
		doublepay = { "Double pay. First time in my life.", "Money. Don't spend it on light beer." },
		blast = { "Boom. Like lightning on the silo.", "That cleared the field." },
		boardsup = { "Boards up. Storm's coming.", "Shutters up. Good." },
		bargain = { "Cheap. I like cheap.", "A sale. Finally, some sense." },
	},
	trap = {
		"There. Let 'em walk into that.",
		"Like a beaver trap.",
	},
	teleport = {
		"I don't like this.",
		"Ope. My stomach's still back there.",
	},
	egg = {
		"Did that just glow? Huh.",
		"Something's happening. Don't touch anything else. Too late.",
	},
	idle = {
		"Quiet. I miss quiet.",
		"My cabin's got a woodstove. And nobody else.",
		"There's no bad weather. Only bad clothes. And zombies.",
		"Grandpa came over from Norway with a fiddle and a rifle. Sold the fiddle.",
		"Vikings lost again, probably. Football team. Never mind.",
	},
	gameover = {
		"Well. That's the end of the season.",
		"Lights out. Uff da.",
	},
	deny_points = {
		"Can't afford it. Like health care.",
		"No money. Huh.",
		"Too steep.",
	},
	craft_part = {
		"Huh. That's a piece of something.",
		"Grabbed it. Looks like it goes on a thing.",
		"Scrap metal. Like Dad's garage.",
	},
	craft_built = {
		"Built it. Like a deer stand, only uglier.",
		"There. Good as anything from the hardware store.",
	},
	shield_take = {
		"A door you carry. Smart.",
		"Snow shovel for zombies. I like it.",
	},
	shield_broke = {
		"Shield's done for. Ope.",
		"There goes the shield.",
	},
}


--=====================================================================
-- MAUDE "MAD MAUDE" RAFFERTY: Australian stunt pilot. Loud, cocky, a
-- flamin' this and a crikey that. Drop bears, spiders, beer, a barbie.
-- Calls the others Yank (or Cowboy), Big Fella and Clogs.
--=====================================================================
L.maude = {
	intro = {
		{ text = "Right, ya bunch of drongos! Who wants to see some real flying?", sound = 98156825087611 },
		"Fair dinkum, where the heck are we? Smells like a servo dunny.",
		{ text = "Back home the spiders are bigger than these blokes. Let's go!", sound = 86574821230170 },
	},
	round_start = {
		"Here they come! Line 'em up!",
		"Come on then, ya ugly mongrels!",
		"Another round! Shout's on me!",
		"Strewth, more of 'em!",
		"Let's go, ya beauty!",
		"Righto, who's first?",
	},
	round_end = {
		"Too easy!",
		"That all you got?",
		"Somebody crack me a cold one.",
		"Ha! Easy as!",
		"Phew. Struth, that was close.",
	},
	special = {
		ice = {
			"Ice?! I'm from Queensland, ya galahs, I've never seen snow!",
			"Flamin' icy poles! Smash 'em!",
			"Colder than a frozen meat pie! Crack 'em!",
		},
	},
	kill = {
		{ text = "Got one!", sound = 73181842311064 },
		{ text = "Too easy!", sound = 113993456642347 },
		{ text = "Another one for the scoreboard!", sound = 125109672326924 },
		"Cop that!",
		{ text = "See ya!", sound = 137629419270481 },
		{ text = "Ha! Gotcha!", sound = 120022538164488 },
		{ text = "Down ya go, ya mug!", sound = 102773415873213 },
		{ text = "That's how we do it in Queensland!", sound = 137135782457922 },
	},
	headshot = {
		"Right in the noggin!",
		"Headshot! Did ya see that?!",
		"Bang! Bullseye!",
		"Pop goes the melon!",
		"Too right, what a shot!",
	},
	melee_kill = {
		"Up close and personal!",
		"Get stuffed!",
		"That's a Queensland handshake!",
		"Knife's quicker than a croc!",
	},
	multikill = {
		{ text = "Three! Count 'em, three!", sound = 95807470811394 },
		{ text = "Woo! Look at 'em drop!", sound = 121731239782813 },
		"Flamin' ripper! Did ya see that?!",
		{ text = "Like bowling! Strike!", sound = 103583235256975 },
	},
	crawler = {
		"Legless! Like me on a Saturday!",
		"Crawling like a flamin' goanna!",
		"Ha! He's lost his legs, mate!",
	},
	last_zombie = {
		"Last one! Who wants him?!",
		"Just you and me, sunshine!",
		"One left! Don't stuff it up!",
	},
	hurt_low = {
		"Ow! Stone the flamin' crows, that hurt!",
		"Crikey, I'm bleeding like a stuck pig!",
		"Rack off, ya mongrel!",
		"I need a medic! Or a beer! Both!",
	},
	downed = {
		"Crikey! I'm down!",
		"Mayday! Mayday!",
		"Oh, for crying out loud! Help!",
		"I'm hit! Somebody get me up!",
	},
	teammate_down = {
		"{name}'s down! Crikey!",
		"Oi! {name} needs help!",
		"Somebody get {name} up! Now!",
	},
	revived = {
		"Ta, {name}! Owe ya a beer!",
		"Cheers, {name}! You're a legend!",
		"Thanks, {name}! Ya beauty!",
	},
	reviving = {
		"Up ya get, {name}!",
		"On ya feet, {name}! No naps!",
		"Come on, {name}, she'll be right!",
	},
	perk = {
		any = {
			"*BUUURP!* 'Scuse me!",
			"Ugh! Who brews this muck?",
			"Mmm! Tastes like victory!",
			"Gross! ...Gimme another.",
		},
		ironhide = {
			"RAAAGH! I could punch a croc!",
			"Tastes like pennies! I love it!",
		},
		quickhands = {
			"Fast hands! Like nicking the last snag off the barbie!",
			"Woo! My fingers are buzzing!",
		},
		rapidround = {
			"Bang bang bang! Let's go!",
			"Tastes like a lolly! A loaded lolly!",
		},
		fleetfoot = {
			"Zoom! Catch me if ya can!",
			"Faster than a roo on the highway!",
		},
		thirdhand = {
			"Three guns? Mate, I love it.",
			"More guns! Too right!",
		},
		secondwind = {
			"Tastes like Vegemite gone off.",
			"Insurance! Smart!",
		},
	},
	box_good = {
		"Oh, ya beauty!",
		"Now THAT'S a gun!",
		"Come to mama!",
		"Fair dinkum, look at this!",
	},
	box_bad = {
		"Oh, come on! What is this rubbish?!",
		"Really? REALLY?!",
		"This box hates me.",
		"Strewth, it's a pea shooter!",
	},
	box_special = {
		"What in the flamin' heck is this?!",
		"Ooh, shiny! What's it do?",
		"This looks like trouble. I love trouble!",
	},
	box_move = {
		"Oi! Where ya going?!",
		"Flamin' box nicked off!",
		"Rack off, then!",
		"The box is running away! Coward!",
	},
	upgrade = {
		"It's purple! I love it!",
		"Oh, she's a beauty now!",
		"Strewth, look at her glow!",
	},
	wallbuy = {
		"Off the wall! Like a souvenir!",
		"I'll take that one!",
		"Pew pew!",
		"This'll do, mate.",
	},
	door = {
		"Door's open! Let's go!",
		"Righto, through we go!",
		"Open sesame!",
		"Hope there's a pub through here.",
	},
	power = {
		"Lights! Finally!",
		"Power's on! She's alive!",
		"Ha! Let there be light!",
	},
	powerup = {
		fullreload = { "Ammo! Ya beauty!", "Locked and loaded!" },
		onehit = { "One hit! Let's flamin' go!", "Everything dies! Even more than usual!" },
		doublepay = { "Double money! Drinks are on me!", "Ka-ching!" },
		blast = { "KABOOM!", "Boom! Ha ha!" },
		boardsup = { "Boards up! Too easy!", "Who needs a hammer?" },
		bargain = { "Bargain! Like Boxing Day!", "Cheap as chips!" },
	},
	trap = {
		"Fry, ya mongrels!",
		"That'll learn 'em!",
	},
	teleport = {
		"Woo! Better than a barrel roll!",
		"Ugh. Left my stomach back there.",
	},
	egg = {
		"Something's glowing. Probably fine.",
		"Did I do that? Ha!",
	},
	idle = {
		"What I'd give for a cold beer and a barbie.",
		"Back home the spiders are the size of your hand. These blokes are nothing.",
		"Ever seen a drop bear? Nah? Lucky.",
		"I could fly us out of here. If I had a plane. And a runway. And a beer.",
		"Flamin' hot in here. Like Brisbane in January.",
	},
	gameover = {
		"Ah, crikey. That's a crash landing.",
		"Well. That went pear-shaped.",
	},
	deny_points = {
		"Skint! Typical!",
		"Can't afford it. Flamin' rip-off!",
		"Nah, I'm broke, mate.",
	},
	craft_part = {
		"Ooh, a bit of something! Mine!",
		"Found a piece! Treasure!",
		"Another bit for the pile!",
	},
	craft_built = {
		"Built it! Who's a clever girl?",
		"Look at that! Fair dinkum craftsmanship!",
	},
	shield_take = {
		"A shield! Come at me!",
		"Right, who wants a whack?",
	},
	shield_broke = {
		"Me shield's gone to pieces!",
		"Well, that's cactus.",
	},
}


--=====================================================================
-- HORST "DER BÄR" PFEFFERKORN: German circus strongman from Bavaria.
-- Gentle giant: polite even to zombies, always hungry, a stickler for
-- order and being on time, announces his jokes. Beer, sausage, proper
-- bread; quotes Mutti and Oma. Curses (cleanly) in German. Calls Einar Herr
-- Grimstad, Maude Fräulein, Gerrit Herr Ingenieur.
--=====================================================================
L.horst = {
	intro = {
		{ text = "Ach du lieber. This is not the circus.", sound = 130438185474989 },
		{ text = "Okay. Horst is scared. But Horst is also very strong.", sound = 85370831775122 },
		{ text = "Oma always said, never trust a man who does not eat. These men do not eat. Only bite.", sound = 109734558428092 },
	},
	round_start = {
		"Here they come! Achtung!",
		"Okay, okay! I am ready! I think!",
		"Los geht's!",
		"More of them? Ach, nein!",
		"Form an orderly queue, bitte!",
		"Right on time. At least they are punctual.",
	},
	round_end = {
		"It is over? Gott sei Dank.",
		"It is quiet. Now we eat, ja?",
		"Wunderbar! We are alive!",
		"Phew. Horst is sweating like a Weisswurst.",
		"Feierabend! Enough for today!",
	},
	special = {
		ice = {
			"Ice zombies? Like the Zugspitze in January!",
			"So cold! My moustache is frozen!",
			"They crunch like a pretzel! A horrible pretzel!",
		},
	},
	kill = {
		{ text = "Entschuldigung!", sound = 84791846095836 },
		{ text = "Sorry, sorry!", sound = 93947890063659 },
		{ text = "Auf Wiedersehen!", sound = 72049784944312 },
		{ text = "Tschüss!", sound = 131637571584223 },
		{ text = "Rest in peace, mein Herr.", sound = 130596997137856 },
		{ text = "Horst did that!", sound = 83741933318010 },
		{ text = "Forgive me!", sound = 119559340485118 },
		{ text = "So. Done.", sound = 101768761167925 },
	},
	headshot = {
		"Right in the head! Sorry!",
		"Bang! Like a ripe melon!",
		"Perfekt!",
		"Precise! German engineering!",
		"In the head, like Oma's wooden spoon!",
	},
	melee_kill = {
		"Strong like a bear! Der Bär!",
		"Sorry! Horst does not know his strength!",
		"Like kneading the pretzel dough!",
		"Pow! Like at the circus!",
	},
	multikill = {
		{ text = "Three! Like three sausages!", sound = 96120302061698 },
		{ text = "Mutti, look! So many!", sound = 78468333723711 },
		{ text = "Wunderbar!", sound = 121685360945169 },
		{ text = "Horst is a machine! A German machine!", sound = 90936479586781 },
	},
	crawler = {
		"Oh no, his legs! Der Arme!",
		"He crawls like my cousin after Oktoberfest.",
		"Mein Herr, your legs! I am so sorry!",
	},
	last_zombie = {
		"Only one left! Be careful!",
		"Last one! Come, come, I will be quick!",
		"One more, then we eat.",
	},
	hurt_low = {
		"Aua! It is bleeding!",
		"Mutti! I am hurt!",
		"Autsch, that hurts!",
		"Help! Horst is leaking!",
	},
	downed = {
		"Hilfe! Help me!",
		"Ach du meine Güte, I am down!",
		"Himmel! I fall!",
		"Donnerwetter! I cannot get up!",
	},
	teammate_down = {
		"{name} is down! Oh no, oh no!",
		"Help {name}! Schnell, schnell!",
		"{name}! I am coming!",
	},
	revived = {
		"Danke, {name}! I make you Schnitzel!",
		"Thank you, {name}! You are family now!",
		"{name}, you saved Horst! Come here, a hug!",
	},
	reviving = {
		"Up you go, {name}! Like a feather!",
		"Horst has you, {name}!",
		"Come, {name}, Horst will carry you!",
	},
	perk = {
		any = {
			"*BUUUUURP* ...Entschuldigung! Mutti would be so mad!",
			"Igitt! Tastes like feet!",
			"Mmm! Tastes like cherry! I think!",
			"Is this soda? In Germany we drink beer. By the litre.",
		},
		ironhide = {
			"GRRRAAAH! I am a mountain!",
			"Tastes like iron! Strong iron!",
		},
		quickhands = {
			"Fast hands! Like Oma rolling dumplings!",
			"Ooh, my hands are fizzy!",
		},
		rapidround = {
			"Bitter like Oma's coffee! But no cake!",
			"Fast! Like the Autobahn!",
		},
		fleetfoot = {
			"Light like a ballerina! Big ballerina!",
			"Horst can run! Who knew?",
		},
		thirdhand = {
			"Three guns! Horst can carry ten!",
			"More guns! Like more sausage! Always good!",
		},
		secondwind = {
			"Tastes like Oma's medicine. Disgusting. It works.",
			"For when I die? Ach, don't say that!",
		},
	},
	box_good = {
		"Wunderbar!",
		"Is beautiful! I will name him Dieter!",
		"Oh! Danke, box!",
		"Prima! Very good!",
	},
	box_bad = {
		"Was soll das? What is this?",
		"This is garbage! Like ketchup on a Weisswurst!",
		"So ein Mist! Useless!",
		"Box, why you do this to Horst?",
	},
	box_special = {
		"What is this? Is it dangerous? Is very dangerous.",
		"Himmel, it is humming!",
		"I do not understand it, but I love it!",
	},
	box_move = {
		"The box! It runs away!",
		"Tschüss, box! Come back soon!",
		"Ach, the box is leaving!",
		"Box! Where you go?! This is not on the schedule!",
	},
	upgrade = {
		"It came back purple! Like a plum!",
		"Is stronger! Like Horst!",
		"Sehr gut!",
	},
	wallbuy = {
		"I will call him Klaus.",
		"From the wall! Like a sausage at the butcher!",
		"Good gun, good price.",
		"This one I like.",
	},
	door = {
		"Open! Excuse me!",
		"Hallo? Anybody? Please no.",
		"After you! No, after me, I am bigger!",
		"Through the door! Los!",
	},
	power = {
		"Lights! Like the Christmas market!",
		"Power! Now we can cook something!",
		"Aha! Electricity! Very efficient!",
	},
	powerup = {
		fullreload = { "More bullets! Like more sausages!", "Full! Danke!" },
		onehit = { "One punch! Like Der Bär!", "Everyone dies in one! Sorry, everyone!" },
		doublepay = { "Double money! I buy a brewery!", "Ooh, rich! Like a banker in Frankfurt!" },
		blast = { "BOOM! Like New Year's Eve!", "Himmel! Big boom!" },
		boardsup = { "Boards are up! Who did that?", "Is like magic! Very orderly magic!" },
		bargain = { "Cheap! Like the supermarket on Saturday!", "A bargain! Oma would be proud!" },
	},
	trap = {
		"Sorry, meine Herren! Is a trap!",
		"Zap zap! Sorry!",
	},
	teleport = {
		"Ach du lieber, my stomach!",
		"Horst is in pieces! No, I am fine!",
	},
	egg = {
		"Did I break something? Mutti will kill me.",
		"Ooh, it glows! Is good or bad?",
	},
	idle = {
		"I am so hungry. I would eat a horse. I would eat that zombie. No. No, I would not.",
		"Mutti makes the best Schweinshaxe in Bavaria. You will come, ja? After this?",
		"I miss the circus. I lift the elephant, everybody claps.",
		"Somebody put ketchup on a Weisswurst once. In front of me. I still think about it.",
		"I am making a joke now. ...You may laugh now. ...Okay.",
	},
	gameover = {
		"Mutti... I am sorry...",
		"Auf Wiedersehen, everybody...",
	},
	deny_points = {
		"No money. Like after Oktoberfest.",
		"I cannot pay! Ach du lieber!",
		"Too expensive! Is this Munich?",
	},
	craft_part = {
		"A part! Very good quality!",
		"This piece, I keep. For later.",
		"Ja, this fits somewhere!",
	},
	craft_built = {
		"Built! Good engineering, ja?",
		"Finished! Ordnung muss sein!",
	},
	shield_take = {
		"A shield! Now I am a tank!",
		"Come, little zombies. Knock on my door!",
	},
	shield_broke = {
		"My shield is kaputt!",
		"Ach! The shield is finished!",
	},
}


--=====================================================================
-- GERRIT HOOGENDIJK: Dutch optics engineer from Eindhoven, builds the
-- machines that print computer chips at Helderlicht (a made-up firm
-- nobody outside the trade has heard of, which offends him). Tall,
-- blunt, precise to the nanometre, careful with money. Bikes, cheese,
-- liquorice, one sandwich for lunch, rain. Curses (cleanly) in Dutch. Calls Einar
-- cowboy; Maude calls him Clogs.
--=====================================================================
L.gerrit = {
	intro = {
		{ text = "Gerrit Hoogendijk, optical engineering. I have measured worse things than this. Not many.", sound = 113257570972180 },
		{ text = "Statistically, we are all dead in eleven minutes. Let's improve the numbers.", sound = 116204791539488 },
		{ text = "I left a machine calibrated to half a nanometre for this. Unacceptable.", sound = 80047313217077 },
	},
	round_start = {
		"Incoming. Lots of them.",
		"Here they come. Same pattern as last time. Predictable.",
		"Right. Let's be efficient about this.",
		"Another wave. The spawn rate is going up. I told you.",
		"They're back. Of course they're back.",
		"Okay, everybody. No panicking. Panicking is inefficient.",
	},
	round_end = {
		"That's it? Hm. Within tolerance.",
		"Quiet. Good. I need to recalculate.",
		"Phew. Somebody make coffee. Not too much, it's expensive.",
		"Okay. Regroup. Eat a sandwich. One sandwich.",
		"Lekker! We did it!",
	},
	special = {
		ice = {
			"Ice. Interesting. Their water content must be enormous.",
			"Frozen? Then they're brittle. Basic material science. Hit them.",
			"Ah, finally. Weather I'm used to. Grey and miserable.",
		},
	},
	kill = {
		{ text = "Got one.", sound = 109195399015184 },
		{ text = "Target down.", sound = 116843276480931 },
		{ text = "That one's in the spreadsheet.", sound = 73978678933709 },
		{ text = "Hop! Gone.", sound = 131255729400742 },
		{ text = "Efficient.", sound = 137381978463870 },
		{ text = "Down. As calculated.", sound = 134143436562366 },
		{ text = "Confirmed.", sound = 80848823485757 },
		{ text = "Doei!", sound = 101964737185631 },
	},
	headshot = {
		"Headshot. Textbook.",
		"Right in the cranium.",
		"Dead centre. Within a millimetre.",
		"Precision. That's what they pay me for. Not enough, by the way.",
		"Tjonge, what a shot!",
	},
	melee_kill = {
		"Up close. Not my preferred method.",
		"That's how we do it in Brabant!",
		"Close quarters. Like the manual says. I wrote the manual.",
		"Gotcha, sukkel!",
	},
	multikill = {
		{ text = "Three at once. Like dominoes. Very satisfying.", sound = 96213402638718 },
		{ text = "Multiple targets down. Efficient.", sound = 124765906582004 },
		{ text = "Three for the price of one! Now that's a deal!", sound = 138982714329025 },
		{ text = "Did you see that? Nobody saw that. Typical.", sound = 111027050775642 },
	},
	crawler = {
		"It's still crawling. Remarkable motor function, honestly.",
		"No legs. Lower centre of gravity. Smart, actually.",
		"Crawler! Watch your ankles!",
	},
	last_zombie = {
		"Last one. Could be a trap.",
		"One left. I'd like to study it. No, kill it.",
		"One left. Don't waste bullets on it. Bullets cost money.",
	},
	hurt_low = {
		"I'm bleeding! On my good shirt!",
		"Medic! Anybody!",
		"That's going to need stitches. Is that covered by my insurance?",
		"Au! Verdorie, that hurts!",
	},
	downed = {
		"I'm down! I'm down!",
		"Mayday! Gerrit down! Repeat, Gerrit down!",
		"Jeetje! Help!",
		"Somebody help! I'm too valuable to lose!",
	},
	teammate_down = {
		"{name} is down! Go, go, go!",
		"Man down! It's {name}!",
		"{name}! Hold on! I'm coming!",
	},
	revived = {
		"Thanks, {name}! I'll mention you in my report!",
		"{name}, I owe you one. Don't remind me.",
		"Okay, {name}. Back in action.",
	},
	reviving = {
		"Up you get, {name}! Come on!",
		"I've got you, {name}! Nobody gets left behind!",
		"Come on, {name}. Up. You're blocking the corridor.",
	},
	perk = {
		any = {
			"*BURP* Sorry. That's the carbonation. Pure chemistry.",
			"Tastes like chemicals. Interesting chemicals.",
			"Ugh! Like salty liquorice! I love it, actually.",
			"Mmm, actually? Pretty good. Was it expensive? It was expensive.",
		},
		ironhide = {
			"I feel like a dike! Nothing gets through!",
			"Tastes like iron filings. Good for the blood, scientifically.",
		},
		quickhands = {
			"My hands are faster! That's not natural!",
			"Fizzy! Probably phosphoric acid.",
		},
		rapidround = {
			"Whoa! My trigger finger is twitching!",
			"Tastes like cola and caffeine. A lot of caffeine.",
		},
		fleetfoot = {
			"I can run! Faster than on my bike, even!",
			"Light! Like cycling with the wind behind you. Which never happens.",
		},
		thirdhand = {
			"Three guns. More capacity. I approve.",
			"More guns. Better ratio.",
		},
		secondwind = {
			"A backup system. Every good machine needs one.",
			"Ugh. Tastes like a hospital.",
		},
	},
	box_good = {
		"Oh, yes! Lekker!",
		"Now that's quality engineering!",
		"Ooh! I'm keeping this one!",
		"Nice. Very nice. Worth every point.",
	},
	box_bad = {
		"What is this rubbish?!",
		"This is rigged! The box is rigged!",
		"All those points for this?! I want a refund!",
		"Seriously? Potverdorie!",
	},
	box_special = {
		"That's not standard issue. That's... I don't know what that is. I need to take it apart.",
		"I've never seen this design. Who builds this? I want to see their tolerances.",
		"Whoa. This is decades ahead of anything we make.",
	},
	box_move = {
		"It's moving! Where's it going?!",
		"The box is relocating! Inefficient!",
		"Hey! I paid for that!",
		"That's not normal. Boxes don't do that!",
	},
	upgrade = {
		"Upgraded! Look at those tolerances!",
		"They've improved it! How?! Tell me how!",
		"Oh, that's purple. That's definitely radioactive.",
	},
	wallbuy = {
		"Bought and paid for. Too much, by the way.",
		"Off the wall. Fair price. Almost.",
		"I'll take it.",
		"That's an investment.",
	},
	door = {
		"Door open! Clear!",
		"Moving in!",
		"Room's open! Watch the corners!",
		"Through we go! Stay sharp!",
	},
	power = {
		"Power's on! Now I can work!",
		"Electricity! Finally, civilisation.",
		"Lights! Now they can see us too.",
	},
	powerup = {
		fullreload = { "Ammo resupply!", "Full magazines! Free! The best price!" },
		onehit = { "One shot each! Make it count!", "One-hit kills! Fascinating!" },
		doublepay = { "Double the money! Straight into savings!", "Ka-ching! I'm not spending it." },
		blast = { "BOOM! Potverdikkie!", "That was a big one! Badly calibrated, but big!" },
		boardsup = { "Boards are up! Who did that?!", "Barricades restored. Like a dike. Good." },
		bargain = { "A discount! Finally!", "Half price! Best day of my life!" },
	},
	trap = {
		"Fry, sukkels!",
		"Trap's live! Stand clear!",
	},
	teleport = {
		"Teleportation! Impossible! Do it again!",
		"My atoms! Are all my atoms here?!",
	},
	egg = {
		"It's glowing! That's a reaction! Of what?!",
		"Did you see that? Somebody write it down! I'll write it down.",
	},
	idle = {
		"If I had my machine here, I could print a better gun. On a chip. Very small.",
		"Nobody has heard of my company. We make the machines that make the chips in everything. Everything!",
		"In Holland we'd pump the water out and build a dike. These people have no planning.",
		"I'd kill for a cheese sandwich. One. With butter. Not too much butter.",
		"Back home it's raining. It's always raining. I miss it.",
	},
	gameover = {
		"It's over. Statistically, it was always going to be...",
		"Gerrit Hoogendijk... signing off... the calibration was wrong...",
	},
	deny_points = {
		"Can't afford it. And I wouldn't pay that anyway.",
		"No money. And that price is a scam.",
		"Verdorie, I'm broke!",
	},
	craft_part = {
		"A component! Tolerances are terrible, but fine.",
		"Found a part. Logging it.",
		"Spare part. Excellent.",
	},
	craft_built = {
		"Assembled. Within spec. Mostly.",
		"Built! Someone write down the procedure.",
	},
	shield_take = {
		"A shield. Efficient. Very sensible.",
		"Portable barrier acquired.",
	},
	shield_broke = {
		"Structural failure! The shield is gone!",
		"The shield failed. Should have used a better alloy.",
	},
}


--=====================================================================
-- BANTER: two of them, close together, nothing at them. Each is one
-- exchange, line by line: { who, what }. Each pair has its own.
--=====================================================================
L.banter = {
	-- Einar and Maude
	{ { "maude", "Oi, Yank, how many'd you get?" }, { "einar", "Enough." }, { "maude", "That's not a number!" } },
	{ { "maude", "Is it true you Yanks put cheese in a can?" }, { "einar", "Spray cheese. It's good." }, { "maude", "That's the most American thing I've ever heard." } },
	{ { "einar", "Do you ever stop talking?" }, { "maude", "Nope! Do you ever start?" }, { "einar", "No." } },
	{ { "maude", "Cowboy, it's freezing in here!" }, { "einar", "This? This is May in Minnesota." }, { "maude", "You people are flamin' mad." } },

	-- Einar and Horst
	{ { "horst", "Herr Grimstad, you want some sausage? I keep some in my sock." }, { "einar", "...No." }, { "horst", "Is a clean sock!" } },
	{ { "einar", "Horst. Why are you crying?" }, { "horst", "That zombie, he looked like my uncle Dieter." }, { "einar", "Huh. Did you shoot him?" }, { "horst", "Of course! He owed me money!" } },
	{ { "horst", "In America, what do you eat?" }, { "einar", "Hotdish." }, { "horst", "What is in a hotdish?" }, { "einar", "Everything. And tater tots." }, { "horst", "...Wunderbar." } },
	{ { "einar", "You lift a lot, Horst." }, { "horst", "At the circus I lift a horse!" }, { "einar", "Huh. Lift that door, then." }, { "horst", "...Is heavier than a horse." } },

	-- Einar and Gerrit
	{ { "gerrit", "Einar, how far away is that one, would you say?" }, { "einar", "Two hundred yards." }, { "gerrit", "In metres, please." }, { "einar", "No." } },
	{ { "gerrit", "In Holland we cycle everywhere, you know." }, { "einar", "In Minnesota we drive to the mailbox." }, { "gerrit", "That is genuinely upsetting." } },
	{ { "einar", "What's in the notebook, Professor?" }, { "gerrit", "Calculations." }, { "einar", "Of what?" }, { "gerrit", "How long until you run out of ammo. Not long." } },
	{ { "gerrit", "Your coffee is weak, cowboy. Like water." }, { "einar", "It's Lutheran coffee. It's supposed to be." }, { "gerrit", "I don't know what that means and I'm scared." } },

	-- Maude and Horst
	{ { "maude", "Big Fella, you ever wrestle a croc?" }, { "horst", "No! You?" }, { "maude", "Twice. Lost once. Ate the other." } },
	{ { "horst", "Fräulein Maude, what is a 'drongo'?" }, { "maude", "You are, Big Fella." }, { "horst", "...Danke?" } },
	{ { "maude", "What's the worst thing you've ever eaten?" }, { "horst", "Ketchup on a Weisswurst." }, { "maude", "That's it?!" }, { "horst", "You don't understand. I was there." } },
	{ { "horst", "When this is over, I cook for you. Real food. And beer." }, { "maude", "Now you're talking, Big Fella!" }, { "horst", "But we drink it at the correct temperature." }, { "maude", "...Cold?" }, { "horst", "Cool. Not cold. Cool." } },

	-- Maude and Gerrit
	{ { "gerrit", "Australia, technically, is mostly empty." }, { "maude", "Rack off, it's full of stuff that wants to kill ya!" }, { "gerrit", "That's not a population. That's a risk assessment." } },
	{ { "maude", "Oi, Clogs, how tall are you anyway?" }, { "gerrit", "One metre ninety-four. Average, at home." }, { "maude", "Average?! What do they feed you?" }, { "gerrit", "Milk. And cheese. And more milk." } },
	{ { "gerrit", "Did you hear that? A resonance. Under the moaning." }, { "maude", "That's my stomach, ya galah." } },
	{ { "maude", "When we're out, shout's on me, Clogs! Beers for everyone!" }, { "gerrit", "Everyone pays for their own, surely." }, { "maude", "Flamin' Dutch." } },

	-- Horst and Gerrit
	{ { "gerrit", "Horst, your lifting technique is inefficient. You use your back." }, { "horst", "My back is very strong!" }, { "gerrit", "For now." } },
	{ { "horst", "Herr Ingenieur, you are hungry? I have sausage." }, { "gerrit", "Where did you get sausage?" }, { "horst", "Horst always has sausage." } },
	{ { "gerrit", "We're neighbours, you know. Germany and Holland." }, { "horst", "Ja! We share a border!" }, { "gerrit", "And every summer you drive through our country towing a caravan." }, { "horst", "...Ja. Sorry." } },
	{ { "horst", "In Holland, the bread, it is good?" }, { "gerrit", "We put sprinkles on it. Chocolate sprinkles." }, { "horst", "...On bread? For breakfast? Ach, I need to sit down." } },
}

return L
