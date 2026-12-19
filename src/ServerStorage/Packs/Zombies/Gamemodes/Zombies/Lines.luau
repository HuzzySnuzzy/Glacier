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
-- The pack is 18+: lines are written the way they'd say them, swearing and
-- all, every country's cliches played for laughs (no slurs: Roblox bars
-- them at any age). With the lobby's Bleep Swearing (sv_zombies_voices_bleep)
-- Bleep swaps each swear for #@$% -- give Bleep any new swear you write.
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
-- EINAR GRIMSTAD: Norwegian lighthouse keeper. Few words, all dry.
-- Coffee, dried fish, the cold he doesn't feel, Swedes he can't stand.
--=====================================================================
L.einar = {
	intro = {
		"Fog's rolling in. Smells like home, if home were dead.",
		"Forty years alone on a rock. I wanted quiet company. This is not that.",
		"Right. Boots laced, coffee drunk. Let them come.",
	},
	round_start = {
		"Here comes the tide.",
		"More of them. Of course.",
		"Uff da. Again.",
		"Steady. Let them come to us.",
		"Another wave. I've seen worse in February.",
		"They walk like Swedes. Slow, and pleased with themselves.",
	},
	round_end = {
		"Quiet. Good.",
		"That's the tide out. For now.",
		"Time for coffee. There is never time for coffee.",
		"Hm. Not bad.",
		"Breathe while you can.",
	},
	special = {
		ice = {
			"Ice? Ha. Finally, something from home.",
			"Frozen ones. In Norway we call that Tuesday.",
			"Mind your step. They break like the harbour in March.",
		},
	},
	kill = {
		"Down.",
		"Rest now.",
		"One less.",
		"That's that.",
		"Back to sleep.",
		"Hm.",
		"Gone.",
		"Like gutting cod.",
	},
	headshot = {
		"Clean.",
		"Between the eyes.",
		"Good shot. I'll say it once.",
		"Right in the lamp.",
		"Steady hand. Forty years of trimming wicks.",
	},
	melee_kill = {
		"Up close. The old way.",
		"My grandfather did it with an axe. This will do.",
		"Like splitting firewood.",
		"Personal.",
	},
	multikill = {
		"A whole net of them.",
		"Hm. Several.",
		"That's a good haul.",
		"A Viking would be proud. I'm only satisfied.",
	},
	crawler = {
		"No legs. Still coming. I respect that.",
		"Crawling like a crab at low tide.",
		"Lost his legs. Not his appetite.",
	},
	last_zombie = {
		"One left. Don't get greedy.",
		"Last one. Take your time with it.",
		"That one's alone. Like me, for forty years.",
	},
	hurt_low = {
		"Faen. That stings.",
		"Bleeding a little. A lot. A little.",
		"I'm holed below the waterline.",
		"Not dead. Just leaking.",
	},
	downed = {
		"Faen! I'm down!",
		"Man overboard! That's me!",
		"Down. Somebody throw a line.",
		"Helvete... help me up.",
	},
	teammate_down = {
		"{name}'s down! Move!",
		"{name} has gone over the side!",
		"Get to {name}. Now.",
	},
	revived = {
		"Thank you, {name}. I owe you a coffee.",
		"Takk, {name}. Don't make it a habit.",
		"Good hands, {name}.",
	},
	reviving = {
		"Up, {name}. Plenty of work left.",
		"On your feet, {name}. Lean on me.",
		"Up you come, {name}. Easy.",
	},
	perk = {
		any = {
			"Hm. Tastes like old rope.",
			"*burp* Unnskyld.",
			"Bitter. Like the coffee on night watch. Good.",
			"Not bad. Not good either. Very Norwegian.",
		},
		ironhide = {
			"Tastes like rust and courage. Hrrgh!",
			"Like chewing an anchor chain. I feel solid.",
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
			"Light. Like skis on fresh snow.",
			"Tastes like cloudberries. Run, old man.",
		},
		thirdhand = {
			"Another gun to carry. Fine.",
			"Tastes like lutefisk. That's a compliment.",
		},
		secondwind = {
			"Hm. Salty. Like the sea.",
			"In case I die. Practical.",
		},
	},
	box_good = {
		"Now that is a proper tool.",
		"Hm. Lucky.",
		"I'll take that. Takk.",
		"Good. Very good.",
	},
	box_bad = {
		"Faen. What is this?",
		"Rubbish. Like Swedish furniture.",
		"This box has a sense of humour. I don't.",
		"Hm. Useless.",
	},
	box_special = {
		"I don't know what this is. I'll shoot it anyway.",
		"That's not a gun. That's a storm in a box.",
		"Strange thing. Strange box. Strange day.",
	},
	box_move = {
		"It's leaving. Typical.",
		"The box is gone. Like a Swede when the bill comes.",
		"Off it goes. Hm.",
		"Moved. Who moves a box?",
	},
	upgrade = {
		"It's heavier now. Better.",
		"That machine knows its trade.",
		"Hm. Purple. Fine.",
	},
	wallbuy = {
		"Off the wall. Like a coat hook.",
		"This will do.",
		"Plain tool. Honest work.",
		"Paid for. Mine now.",
	},
	door = {
		"Open.",
		"Another room. More of them, I expect.",
		"Mind the draught.",
		"Through we go.",
	},
	power = {
		"Power. Like lighting the lamp.",
		"Light again. I've missed it.",
		"There. Now we can see what's killing us.",
	},
	powerup = {
		fullreload = { "Ammo. Good.", "Full again. Like a herring net." },
		onehit = { "One hit each. Make them count.", "They'll fall like dominoes." },
		doublepay = { "Double pay. First time in forty years.", "Money. Don't spend it on Swedish beer." },
		blast = { "Boom. Like lightning on the tower.", "That cleared the deck." },
		boardsup = { "Shutters up. Storm's coming.", "Boards up. Good." },
		bargain = { "Cheap. I like cheap.", "A sale. Finally, a civilised country." },
	},
	trap = {
		"There. Let them walk into that.",
		"Fish in a trap.",
	},
	teleport = {
		"I don't like this.",
		"Faen. My stomach's still back there.",
	},
	egg = {
		"Did that just glow? Hm.",
		"Something's happening. Don't touch anything else. Too late.",
	},
	idle = {
		"Quiet. I miss quiet.",
		"My lighthouse had a stove. And no one else.",
		"There is no bad weather. Only bad clothes. And zombies.",
		"I'd kill for a coffee. I have been killing. All day. No coffee.",
		"My father fished cod for fifty years. He'd have liked this. No. He'd have hated it.",
	},
	gameover = {
		"Well. That's the end of the watch.",
		"Faen... lights out.",
	},
	deny_points = {
		"Can't afford it. Like Oslo.",
		"No money. Hm.",
		"Too dear.",
	},
}

--=====================================================================
-- MAUDE "MAD MAUDE" RAFFERTY: Australian stunt pilot. Loud, cocky, swears every other
-- word. Drop bears, spiders, beer, a barbie. Calls the others Gramps
-- (or Viking), Big Fella and Yank.
--=====================================================================
L.maude = {
	intro = {
		"Right, ya bunch of drongos! Who wants to see some real flying?",
		"Fair dinkum, where the fuck are we? Smells like a servo dunny.",
		"Back home the spiders are bigger than these blokes. Let's go!",
	},
	round_start = {
		"Here they come! Line 'em up!",
		"Come on then, ya ugly bastards!",
		"Another round! Shout's on me!",
		"Strewth, more of 'em!",
		"Let's fuckin' go!",
		"Righto, who's first?",
	},
	round_end = {
		"Too easy!",
		"That all you got?",
		"Somebody crack me a cold one.",
		"Ha! Easy as!",
		"Phew. Bloody hell.",
	},
	special = {
		ice = {
			"Ice?! I'm from Queensland, ya bastards, I've never seen snow!",
			"Bloody icy poles! Smash 'em!",
			"Cold as a witch's tit in here! Crack 'em!",
		},
	},
	kill = {
		"Got one!",
		"Too easy!",
		"Another one for the scoreboard!",
		"Get fucked!",
		"See ya!",
		"Ha! Gotcha!",
		"Down ya go, ya mug!",
		"That's how we do it in Queensland!",
	},
	headshot = {
		"Right in the noggin!",
		"Headshot! Did ya see that?!",
		"Bang! Bullseye!",
		"Pop goes the melon!",
		"Fuckin' oath, what a shot!",
	},
	melee_kill = {
		"Up close and personal!",
		"Get stuffed!",
		"That's a Queensland handshake!",
		"Knife's quicker than a croc!",
	},
	multikill = {
		"Three! Count 'em, three!",
		"Woo! Look at 'em drop!",
		"Sick cunt! Did ya see that?!",
		"Like bowling! Strike!",
	},
	crawler = {
		"Legless! Like me on a Saturday!",
		"Crawling like a bloody goanna!",
		"Ha! He's lost his legs, mate!",
	},
	last_zombie = {
		"Last one! Who wants him?!",
		"Just you and me, sunshine!",
		"One left! Don't bugger it up!",
	},
	hurt_low = {
		"Ow! Fuck me, that hurt!",
		"Shit, I'm bleeding like a stuck pig!",
		"Bloody hell, back off!",
		"I need a medic! Or a beer! Both!",
	},
	downed = {
		"Fuck! I'm down!",
		"Mayday! Mayday!",
		"Shit, shit, shit! Help!",
		"I'm hit! Somebody get me up!",
	},
	teammate_down = {
		"{name}'s down! Shit!",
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
			"Ugh! Who brews this piss?",
			"Mmm! Tastes like victory!",
			"Gross! ...Gimme another.",
		},
		ironhide = {
			"RAAAGH! I could punch a croc!",
			"Tastes like pennies! I love it!",
		},
		quickhands = {
			"Fast hands! Ask any bloke at the pub!",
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
			"More guns! Fuck yeah!",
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
		"Fuck yeah, look at this!",
	},
	box_bad = {
		"Oh, come on! What is this shit?!",
		"Really? REALLY?!",
		"This box hates me.",
		"Bloody hell, it's a pea shooter!",
	},
	box_special = {
		"What the fuck is this?!",
		"Ooh, shiny! What's it do?",
		"This looks like trouble. I love trouble!",
	},
	box_move = {
		"Oi! Where ya going?!",
		"Bloody box nicked off!",
		"Rack off, then!",
		"The box is running away! Coward!",
	},
	upgrade = {
		"It's purple! I love it!",
		"Oh, she's a beauty now!",
		"Fuckin' oath, look at her glow!",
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
		onehit = { "One hit! Let's fuckin' go!", "Everything dies! Even more than usual!" },
		doublepay = { "Double money! Drinks are on me!", "Ka-ching!" },
		blast = { "KABOOM!", "Boom! Ha ha!" },
		boardsup = { "Boards up! Too easy!", "Who needs a hammer?" },
		bargain = { "Bargain! Like Boxing Day!", "Cheap as chips!" },
	},
	trap = {
		"Fry, ya bastards!",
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
		"Bloody hot in here. Like Brisbane in January.",
	},
	gameover = {
		"Ah, fuck. That's a crash landing.",
		"Well. That went tits up.",
	},
	deny_points = {
		"Skint! Typical!",
		"Can't afford it. Bloody rip-off!",
		"Nah, I'm broke, mate.",
	},
}

--=====================================================================
-- GENNARO "IL TORO" ESPOSITO: Italian circus strongman from Naples. Gentle
-- giant: polite even to zombies, always hungry, cries at opera, quotes
-- Mamma and Nonna. Swears in Italian. Calls Einar Nonno; Maude and Dottie
-- signorina.
--=====================================================================
L.gennaro = {
	intro = {
		"Mamma mia. This is not the circus.",
		"Okay. Gennaro is scared. But Gennaro is also very strong.",
		"Nonna always said, never trust a man who does not eat. These men do not eat. Only bite.",
	},
	round_start = {
		"Here they come! Madonna!",
		"Okay, okay! I am ready! I think!",
		"Andiamo! Let's go!",
		"More of them? Porca miseria!",
		"I will be brave. Like Mamma in the kitchen.",
		"Scusi, we are closed!",
	},
	round_end = {
		"Is over? Grazie a Dio.",
		"Is quiet. Now we eat, si?",
		"Bellissimo! We are alive!",
		"Phew. Gennaro is sweating like a meatball.",
		"Basta! Enough for now!",
	},
	special = {
		ice = {
			"Ice zombies? Like gelato! Horrible gelato!",
			"Che freddo! My moustache is frozen!",
			"Mamma mia, they are like granita! Crunchy!",
		},
	},
	kill = {
		"Scusi!",
		"Sorry, sorry!",
		"Arrivederci!",
		"Ciao, bello!",
		"Rest in peace, signore.",
		"Gennaro did that!",
		"Forgive me!",
		"Ecco! Done!",
	},
	headshot = {
		"Right in the head! Sorry!",
		"Bang! Like a ripe melon!",
		"Perfetto!",
		"Ooh, mi dispiace! But good shot!",
		"In the head, like Nonna's wooden spoon!",
	},
	melee_kill = {
		"Strong like a bull! Il Toro!",
		"Sorry! Gennaro does not know his strength!",
		"Like kneading the dough!",
		"Pow! Like at the circus!",
	},
	multikill = {
		"Three! Like three meatballs!",
		"Mamma, look! So many!",
		"Magnifico!",
		"Gennaro is a machine!",
	},
	crawler = {
		"Oh no, his legs! Poverino!",
		"He crawls like my cousin after the wedding.",
		"Signore, your legs! I am so sorry!",
	},
	last_zombie = {
		"Only one left! Be careful!",
		"Last one! Come, come, I will be quick!",
		"One more, then we eat.",
	},
	hurt_low = {
		"Ahia! Is bleeding!",
		"Mamma! I am hurt!",
		"Cazzo, that hurts!",
		"Help! Gennaro is leaking!",
	},
	downed = {
		"Aiuto! Help me!",
		"Mamma mia, I am down!",
		"Madonna santa! I fall!",
		"Vaffanculo! I can't get up!",
	},
	teammate_down = {
		"{name} is down! Oh no, oh no!",
		"Help {name}! Quick, quick!",
		"{name}! I am coming!",
	},
	revived = {
		"Grazie, {name}! I make you lasagna!",
		"Thank you, {name}! You are family now!",
		"{name}, you saved Gennaro! Come here, a hug!",
	},
	reviving = {
		"Up you go, {name}! Like a feather!",
		"Gennaro has you, {name}!",
		"Come, {name}, Gennaro will carry you!",
	},
	perk = {
		any = {
			"*BUUUUURP* ...Scusi! Mamma would be so mad!",
			"Che schifo! Tastes like feet!",
			"Mmm! Tastes like cherry! I think!",
			"Is this soda? In Italy we drink wine.",
		},
		ironhide = {
			"GRRRAAAH! I am a mountain!",
			"Tastes like iron! Strong iron!",
		},
		quickhands = {
			"Fast hands! Like Nonna rolling gnocchi!",
			"Ooh, my hands are fizzy!",
		},
		rapidround = {
			"Bitter like espresso! But no sugar!",
			"Fast! Like a Vespa!",
		},
		fleetfoot = {
			"Light like a ballerina! Big ballerina!",
			"Gennaro can run! Who knew?",
		},
		thirdhand = {
			"Three guns! Gennaro can carry ten!",
			"More guns! Like more pasta! Always good!",
		},
		secondwind = {
			"Tastes like Nonna's medicine. Disgusting. It works.",
			"For when I die? Mamma mia, don't say that!",
		},
	},
	box_good = {
		"Bellissimo!",
		"Is beautiful! I will name him Giuseppe!",
		"Oh! Grazie, box!",
		"Magnifico! *kisses fingers*",
	},
	box_bad = {
		"Che cazzo is this?",
		"This is garbage! Like pineapple on pizza!",
		"Mannaggia! Useless!",
		"Box, why you do this to Gennaro?",
	},
	box_special = {
		"What is this? Is it dangerous? Is very dangerous.",
		"Madonna, it is humming!",
		"I don't understand it, but I love it!",
	},
	box_move = {
		"The box! It runs away!",
		"Ciao, box! Come back soon!",
		"Mamma mia, the box is leaving!",
		"Box! Where you go?!",
	},
	upgrade = {
		"It came back purple! Like a grape!",
		"Is stronger! Like Gennaro!",
		"Molto bene!",
	},
	wallbuy = {
		"I will call him Luigi.",
		"From the wall! Like salami from the ceiling!",
		"Good gun, good price.",
		"This one I like.",
	},
	door = {
		"Open! Permesso!",
		"Hello? Anybody? Please no.",
		"After you! No, after me, I am bigger!",
		"Through the door! Andiamo!",
	},
	power = {
		"Lights! Like Christmas in Napoli!",
		"Power! Now we can cook something!",
		"Aha! Electricity!",
	},
	powerup = {
		fullreload = { "More bullets! Like more meatballs!", "Full! Grazie!" },
		onehit = { "One punch! Like Il Toro!", "Everyone dies in one! Sorry, everyone!" },
		doublepay = { "Double money! I buy a restaurant!", "Ooh, rich! Like a banker!" },
		blast = { "BOOM! Like Vesuvius!", "Madonna! Big boom!" },
		boardsup = { "Boards are up! Who did that?", "Is like magic! Very good magic!" },
		bargain = { "Cheap! Like the market on Sunday!", "Is a bargain! Nonna would be proud!" },
	},
	trap = {
		"Sorry, signori! Is a trap!",
		"Zap zap! Sorry!",
	},
	teleport = {
		"Mamma mia, my stomach!",
		"Gennaro is in pieces! No, I am fine!",
	},
	egg = {
		"Did I break something? Mamma will kill me.",
		"Ooh, is glowing! Is good or bad?",
	},
	idle = {
		"I am so hungry. I would eat a horse. I would eat that zombie. No. No, I would not.",
		"Mamma makes the best lasagna in Napoli. You will come, si? After this?",
		"I miss the circus. I lift the elephant, everybody claps.",
		"Somebody put pineapple on a pizza once. In front of me. I still think about it.",
		"*sings* Vincero! Vincero! ...Sorry. Is good for courage.",
	},
	gameover = {
		"Mamma... I am sorry...",
		"Arrivederci, everybody...",
	},
	deny_points = {
		"No money. Like after the casino.",
		"I cannot pay! Mamma mia!",
		"Too expensive! I am not from Milano!",
	},
}

--=====================================================================
-- DOROTHY "DOTTIE" McCREADY: American radio operator from New Mexico. Everything is a
-- cover-up -- the Feds, the Russians, the water. Freedom, guns, coffee by
-- the pot, portions the size of a hubcap. Thinks Einar is a spy.
--=====================================================================
L.dottie = {
	intro = {
		"This is Dottie McCready, broadcasting from... wherever the hell this is. Over.",
		"I knew the government was hiding something. I just figured it'd be aliens.",
		"Okay. Stay calm. I've got a notebook, a gun, and the God-given right to use both.",
	},
	round_start = {
		"Incoming! Lots of them!",
		"Here they come! Somebody write that down! No, I'll do it!",
		"Lock and load, people!",
		"Another wave. They're coordinating. I knew it.",
		"They're back! Of course they're back!",
		"Freedom isn't free! Shoot something!",
	},
	round_end = {
		"That's it? Suspicious.",
		"Quiet. Too quiet. Classic ambush.",
		"Phew. Somebody put on a pot of coffee.",
		"Okay. Regroup. Hydrate. Not the tap water.",
		"Hell yeah! We did it!",
	},
	special = {
		ice = {
			"Ice? That's weather control. The Feds have had it since the forties.",
			"Frozen? That's cryogenics! Military grade!",
			"Cold snap my ass! Somebody's doing this!",
		},
	},
	kill = {
		"Got one!",
		"Hostile down!",
		"That one's going in the notebook.",
		"Take that, comrade!",
		"Eat lead!",
		"Down for good!",
		"Confirmed kill!",
		"God bless America!",
	},
	headshot = {
		"Headshot! Textbook!",
		"Right in the cranium!",
		"Dead center!",
		"Bullseye! Write that down!",
		"Holy shit, what a shot!",
	},
	melee_kill = {
		"Hand to hand! Hoo-ah!",
		"That's how we do it in New Mexico!",
		"Close quarters! Like the manual says!",
		"Gotcha, you son of a bitch!",
	},
	multikill = {
		"Three at once! Like a turkey shoot!",
		"Multiple hostiles down!",
		"Woo! That's an American-sized portion!",
		"Did you see that?! Nobody saw that.",
	},
	crawler = {
		"It's still crawling! Nothing stops them!",
		"No legs? That's a design feature.",
		"Crawler! Watch your ankles!",
	},
	last_zombie = {
		"Last one! Could be a trap!",
		"Last hostile! Take it alive! For science! No, kill it.",
		"One left! Don't let it radio for backup!",
	},
	hurt_low = {
		"I'm bleeding! Holy shit, I'm bleeding!",
		"Medic! Somebody!",
		"That's going to need stitches. And a lawyer.",
		"Goddammit, that hurt!",
	},
	downed = {
		"I'm down! I'm down!",
		"Mayday! Dottie down! Repeat, Dottie down!",
		"Son of a bitch! Help!",
		"Somebody help! I have rights!",
	},
	teammate_down = {
		"{name} is down! Move, move, move!",
		"Man down! It's {name}!",
		"{name}! Hang on! I'm coming!",
	},
	revived = {
		"Thanks, {name}! You're going in my memoirs!",
		"{name}, I owe you one. Don't tell anyone.",
		"Copy that, {name}. Back in action.",
	},
	reviving = {
		"Up you get, {name}! On your feet, soldier!",
		"I've got you, {name}! Nobody gets left behind!",
		"Come on, {name}! This is America! Well, it's not. Get up anyway!",
	},
	perk = {
		any = {
			"*BURP* Pardon! The fizz is a cover for the additives.",
			"Tastes like chemicals. Interesting chemicals.",
			"Ugh! Bitter! Definitely experimental.",
			"Mmm, actually? Pretty good. I hate that it's good.",
		},
		ironhide = {
			"I feel like a tank! An American tank!",
			"Tastes like nails! Government-issue nails!",
		},
		quickhands = {
			"My hands are faster! That's not natural!",
			"Fizzy! Probably fluoride.",
		},
		rapidround = {
			"Whoa! My trigger finger is twitching!",
			"Tastes like cola and paranoia!",
		},
		fleetfoot = {
			"I can run! I could outrun the Feds!",
			"Tastes like lemon and lies.",
		},
		thirdhand = {
			"Three guns! The Founding Fathers would be proud!",
			"More guns. That's the American way.",
		},
		secondwind = {
			"A second chance. That's what they always say. They lie.",
			"Ugh. Tastes like a hospital.",
		},
	},
	box_good = {
		"Oh, hell yes!",
		"Now that's freedom!",
		"Ooh! I'm keeping this one!",
		"Nice! This is going in the notebook!",
	},
	box_bad = {
		"What is this crap?!",
		"This is rigged! The box is rigged!",
		"Sabotage! Somebody switched it!",
		"Seriously? Goddammit!",
	},
	box_special = {
		"That's not standard issue. That's classified!",
		"I knew they had these! I KNEW it!",
		"Whoa. That's Area Fifty-something tech!",
	},
	box_move = {
		"It's moving! Where's it going?!",
		"The box is relocating! They know we're onto them!",
		"Hey! Come back here!",
		"That's not normal. Boxes don't do that!",
	},
	upgrade = {
		"Upgraded! Military grade!",
		"They've enhanced it! Like the experiments!",
		"Oh, that's purple. That's definitely radioactive.",
	},
	wallbuy = {
		"Bought and paid for!",
		"Off the wall. Thank you, capitalism.",
		"I'll take it!",
		"Second Amendment, baby!",
	},
	door = {
		"Door open! Clear!",
		"Moving in!",
		"Room's open! Watch the corners!",
		"Through we go! Stay frosty!",
	},
	power = {
		"Power's on! Now I can triangulate!",
		"Electricity! The radio works!",
		"Lights! Now they can see us too.",
	},
	powerup = {
		fullreload = { "Ammo resupply!", "Full mags! Thank you, Uncle Sam!" },
		onehit = { "One shot each! Make it count!", "One hit kills! They're juicing the bullets!" },
		doublepay = { "Double the money! Put it in war bonds!", "Ka-ching! Capitalism!" },
		blast = { "BOOM! Holy shit!", "That's a nuke! A small one! Probably!" },
		boardsup = { "Boards are up! Who did that?!", "Barricades restored! Somebody's watching us." },
		bargain = { "A discount! Suspicious, but I'll take it!", "Half price! It's a fire sale!" },
	},
	trap = {
		"Fry, you bastards!",
		"Trap's live! Stand clear!",
	},
	teleport = {
		"Teleportation! I KNEW it! Tesla was right!",
		"My atoms! Are all my atoms here?!",
	},
	egg = {
		"It's glowing! That's a signal!",
		"Did you see that? Write it down! Somebody write it down!",
	},
	idle = {
		"There's a signal under all this. I can hear it. Nobody else can hear it.",
		"Back home in Roswell we saw something in '47. Nobody believes me.",
		"You know what I'd kill for? A diner breakfast. Pancakes the size of a hubcap.",
		"The water's been off since we got here. That's not an accident.",
		"If we get out, I'm writing a book. Nobody'll read it. They'll make sure of that.",
	},
	gameover = {
		"It's over. Tell them... tell them the truth...",
		"Dot dot dot, dash dash dash... Dottie McCready, signing off...",
	},
	deny_points = {
		"Can't afford it. Inflation!",
		"No money. Typical economy.",
		"Damn it, I'm broke!",
	},
}

--=====================================================================
-- BANTER: two of them, close together, nothing at them. Each is one
-- exchange, line by line: { who, what }. Each pair has its own.
--=====================================================================
L.banter = {
	-- Einar and Maude
	{ { "maude", "Oi, Gramps, how many'd you get?" }, { "einar", "Enough." }, { "maude", "That's not a number!" } },
	{ { "maude", "Is it true Vikings drank out of skulls?" }, { "einar", "Only on weekends." }, { "maude", "Fuckin' legend." } },
	{ { "einar", "Do you ever stop talking?" }, { "maude", "Nope! Do you ever start?" }, { "einar", "No." } },
	{ { "maude", "Gramps, it's freezing in here!" }, { "einar", "This? This is summer." }, { "maude", "You people are fucking mad." } },

	-- Einar and Gennaro
	{ { "gennaro", "Nonno, you want some salami? I keep some in my sock." }, { "einar", "...No." }, { "gennaro", "Is a clean sock!" } },
	{ { "einar", "Gennaro. Why are you crying?" }, { "gennaro", "That zombie, he looked like my uncle Sal." }, { "einar", "Hm. Did you shoot him?" }, { "gennaro", "Of course! He owed me money!" } },
	{ { "gennaro", "In Norway, what do you eat?" }, { "einar", "Fish. Dried fish. Fish soaked in lye." }, { "gennaro", "Madonna. I am so sorry for you." } },
	{ { "einar", "You lift a lot, Gennaro." }, { "gennaro", "At the circus I lift a horse!" }, { "einar", "Hm. Lift that door, then." }, { "gennaro", "...Is heavier than a horse." } },

	-- Einar and Dottie
	{ { "dottie", "Norway. That's right next to Russia, isn't it?" }, { "einar", "Ja." }, { "dottie", "Interesting. VERY interesting." } },
	{ { "dottie", "Einar, who do you really work for?" }, { "einar", "A lighthouse." }, { "dottie", "That's exactly what a spy would say." } },
	{ { "einar", "What's in the notebook?" }, { "dottie", "Evidence." }, { "einar", "Of what?" }, { "dottie", "That's classified." } },
	{ { "dottie", "Coffee's the only thing keeping me going." }, { "einar", "Finally. An American who makes sense." }, { "dottie", "Don't get used to it." } },

	-- Maude and Gennaro
	{ { "maude", "Big Fella, you ever wrestle a croc?" }, { "gennaro", "No! You?" }, { "maude", "Twice. Lost once. Ate the other." } },
	{ { "gennaro", "Signorina Maude, you swear so much!" }, { "maude", "Fuckin' oath I do." }, { "gennaro", "Mamma would wash your mouth with soap!" } },
	{ { "maude", "What's the worst thing you've ever eaten?" }, { "gennaro", "Pineapple on pizza." }, { "maude", "That's it?!" }, { "gennaro", "You don't understand. I was there." } },
	{ { "gennaro", "When this is over, I cook for you. Real food." }, { "maude", "Can I bring the beer?" }, { "gennaro", "Si! But no pineapple!" } },

	-- Maude and Dottie
	{ { "dottie", "Australia's not even a real place." }, { "maude", "Fuck off, it is!" }, { "dottie", "That's what they told you." } },
	{ { "maude", "Oi, Yank, you ever shoot a kangaroo?" }, { "dottie", "No. Have you?" }, { "maude", "Nah, they shoot back." }, { "dottie", "...I'm writing that down." } },
	{ { "dottie", "Did you hear that? A frequency. Under the moaning." }, { "maude", "That's my stomach, ya galah." } },
	{ { "maude", "How many guns do you Yanks own, anyway?" }, { "dottie", "Not enough." }, { "maude", "Yeah, fair." } },

	-- Gennaro and Dottie
	{ { "dottie", "Gennaro, is your family... connected?" }, { "gennaro", "Connected? Si, we have a telephone!" }, { "dottie", "That's not what I... never mind." } },
	{ { "gennaro", "Signorina Dottie, you are hungry? I have meatballs." }, { "dottie", "Where did you get meatballs?" }, { "gennaro", "Gennaro always has meatballs." } },
	{ { "dottie", "These things are government experiments." }, { "gennaro", "My cousin Enzo works for the government." }, { "dottie", "Then Enzo has a LOT to answer for." } },
	{ { "gennaro", "In America, the pizza, is it good?" }, { "dottie", "It's huge. You fold it." }, { "gennaro", "...Fold it? Madonna, I need to sit down." } },
}

return L
