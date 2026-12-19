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
-- A bad word is bleeped in the line itself: #@$% -- never spelled out.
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
-- ROOK HALVORSEN: old lighthouse keeper. Few words, all of them dry.
--=====================================================================
L.rook = {
	intro = {
		"Fog's rolling in. Always does before the worst of it.",
		"Right. Keep your powder dry and your boots laced.",
		"Forty years tending a light. Never once thought I'd miss the gulls.",
	},
	round_start = {
		"Here comes the tide.",
		"More of them. Course there are.",
		"Steady now. Let them come to us.",
		"Batten down.",
		"Another wave. I've counted worse.",
		"They're rattling the shutters again.",
	},
	round_end = {
		"Calm water. Won't last.",
		"Catch your breath. Next squall's not far.",
		"Quiet. I don't trust quiet.",
		"That's that, then. For now.",
		"Reload while the sea's flat.",
	},
	special = {
		ice = {
			"Cold snap. Feel it in my knees.",
			"Ice on the rigging. Mind your footing.",
			"These ones are brittle. Strike hard, they'll break like a frozen rope.",
		},
	},
	kill = {
		"Down you go.",
		"Stay down.",
		"That's one less.",
		"Back to the deep with you.",
		"Hm.",
		"Nothing personal.",
		"Seen tougher barnacles.",
		"Rest easy.",
	},
	headshot = {
		"Clean.",
		"Right between the lamps.",
		"Didn't need that head anyway.",
		"Steady hand. Old habit.",
		"Hm. Good shot, if I say so myself.",
	},
	melee_kill = {
		"Up close and honest.",
		"Like splitting kindling.",
		"The old-fashioned way.",
		"Mind your manners.",
	},
	multikill = {
		"Swept the deck.",
		"Several at once. Efficient.",
		"That's a whole crew gone overboard.",
		"Thinned them out nicely.",
	},
	crawler = {
		"Lost his legs. Still coming. Almost admire that.",
		"Crawling like a crab. Ugly business.",
		"No legs, and no sense to stop.",
	},
	last_zombie = {
		"One straggler left.",
		"Just the one. Take your time.",
		"Last of the lot. Make it count.",
	},
	hurt_low = {
		"Taking on water here.",
		"I'm not as young as I was.",
		"Bit of a leak in the hull.",
		"That stung. Back off.",
	},
	downed = {
		"Man overboard!",
		"I'm down! Someone throw me a line!",
		"Hull's breached... need a hand!",
		"Can't get up. Help an old man!",
	},
	teammate_down = {
		"{name}'s down! Hold on!",
		"Hang on, {name}, I'm coming!",
		"{name}! Stay with me!",
	},
	revived = {
		"Thank you, {name}. I owe you a pint.",
		"Back on my feet. Obliged, {name}.",
		"Good hands, {name}.",
	},
	reviving = {
		"Up you get, {name}.",
		"On your feet. Plenty of work left.",
		"Easy now, {name}. Lean on me.",
	},
	perk = {
		any = {
			"Hm. Tastes like old rope.",
			"*burp* Pardon me.",
			"Bitter. Like the coffee on the night watch.",
			"Not bad. Not good, either.",
		},
		ironhide = {
			"Tastes like rust and courage. Hrrrgh!",
			"Like chewing an anchor chain. I feel solid.",
		},
		quickhands = {
			"Fizzy. My fingers are twitching.",
			"*burp* Quick hands. Slow stomach.",
		},
		rapidround = {
			"Burns going down. Good burn.",
		},
		fleetfoot = {
			"My knees haven't felt this young since I was a deckhand.",
		},
		thirdhand = {
			"Room for one more. Hm. Strange feeling.",
		},
		secondwind = {
			"Tastes like... another chance. And licorice.",
		},
	},
	box_good = {
		"Now that's a proper piece.",
		"Fine work, whoever packs this crate.",
		"I'll take it. Gratefully.",
		"Well. Somebody up there likes me.",
	},
	box_bad = {
		"Hm. I've seen better boat hooks.",
		"Not much, but it shoots.",
		"Who stocks this thing? A child?",
		"Disappointing.",
	},
	box_special = {
		"What in the blazes is this contraption?",
		"Doesn't look like any gun I know. I'll learn.",
		"It's humming. Guns shouldn't hum.",
	},
	box_move = {
		"The crate's drifting off. Like flotsam.",
		"Gone again. Odd box.",
		"Off it floats. Won't ask how.",
		"Wonder who's carrying it.",
	},
	upgrade = {
		"It came back meaner. I like that.",
		"Whatever that machine is, it knows its trade.",
		"Heavier. Angrier. Good.",
	},
	wallbuy = {
		"That'll do nicely.",
		"Bought and paid for.",
		"Off the wall and into the fight.",
		"Fair price. Fair enough.",
	},
	door = {
		"Open up. Let's see what's behind it.",
		"Mind the drafts.",
		"Every door's another way in for them, too.",
		"Right. Through we go.",
	},
	power = {
		"Power's on. Lights don't scare them, but they cheer me.",
		"There's the current. Feels like home.",
		"Lit up like a harbour.",
	},
	powerup = {
		fullreload = { "Ammunition. Bless.", "Full stores. Good.", "Restocked. Now we can argue properly." },
		onehit = { "Everything's glass for a bit. Hit hard.", "They'll fold like wet paper now." },
		doublepay = { "Double wages. First raise in forty years.", "Pay's doubled. Don't spend it all at once." },
		blast = { "Well. That cleared the deck.", "All of them? At once? Hm." },
		boardsup = { "Shutters are back up. Someone's been busy.", "Windows sealed. Like a good storm house." },
		bargain = { "Cheap prices. Buy while it lasts.", "Bargain bin's open." },
	},
	trap = {
		"Let the machine do the work for once.",
		"Hope that thing's got a guard on it.",
	},
	teleport = {
		"Hold on to your hat.",
		"Felt like falling down the lighthouse stairs.",
	},
	egg = {
		"Something's moving behind the scenes. I can feel it.",
		"Hm. That wasn't there before.",
	},
	idle = {
		"Kept a light burning forty years. Never kept anything this busy.",
		"Wife used to say I talked too little. Should see me now.",
		"Sea air was better than this.",
		"Mind the windows. Always mind the windows.",
		"I'd trade it all for a pot of tea and a quiet storm.",
	},
	gameover = {
		"That's the last of the light.",
		"Tide's taken us. Fair fight.",
	},
	deny_points = {
		"Pockets are empty.",
		"Can't afford it. Not yet.",
		"Haven't the coin.",
	},
}

--=====================================================================
-- VIVIAN "VIV" SHARPE: stunt pilot. Loud, cocky, bleeped.
--=====================================================================
L.viv = {
	intro = {
		"Ladies and gentlemen, the main event! And I'm the headliner.",
		"Alright, freaks! Viv Sharpe, flying circus, no refunds!",
		"Somebody tell me there's a bar here. No? #@$%.",
	},
	round_start = {
		"Here they come! Showtime!",
		"Oh good, I was getting bored.",
		"Line up, uglies! One at a time... or all at once, I don't care!",
		"Round and round we go!",
		"Fasten your seatbelts, boys!",
		"Another wave? Bring it!",
	},
	round_end = {
		"Applause, please. No? Tough crowd.",
		"Too easy! Who's next?",
		"And the crowd goes wild!",
		"Somebody count my kills. Actually, I did. It's a lot.",
		"Breather. Don't get comfy.",
	},
	special = {
		ice = {
			"Ice cubes! Somebody grab me a glass!",
			"Brr! Who left the freezer open?",
			"Frozen dead guys. Now I've seen everything.",
		},
	},
	kill = {
		"Scratch one!",
		"Too slow!",
		"Wham!",
		"Bye-bye!",
		"Next!",
		"And stay down, #@$%!",
		"That's how a pro does it.",
		"Ha! Loop-de-loop!",
	},
	headshot = {
		"Bullseye!",
		"Right in the noggin!",
		"Pop goes the weasel!",
		"Did you see that? Tell me you saw that!",
		"Headshot! Somebody write it down!",
	},
	melee_kill = {
		"Knuckle sandwich!",
		"Up close and personal, baby!",
		"Smack!",
		"Should've kept your distance!",
	},
	multikill = {
		"Strike!",
		"Combo! Look at that combo!",
		"Barrel roll! Ha ha!",
		"That's a highlight reel!",
	},
	crawler = {
		"Ha! He's doing the worm!",
		"No legs? No problem! Still ugly.",
		"Look at him crawl. Pathetic. Kinda cute.",
	},
	last_zombie = {
		"One left! Save him for me!",
		"Last call, ugly!",
		"Just you and me, sweetheart.",
	},
	hurt_low = {
		"#@$%, that hurt!",
		"Okay, okay, I'm bleeding! Back off!",
		"I'm leaking here!",
		"Ow! My good side!",
	},
	downed = {
		"I'm down! Somebody get your #@$% over here!",
		"Mayday! Mayday!",
		"Crashed and burned! Help!",
		"Hey! A little help?!",
	},
	teammate_down = {
		"{name}'s down! Hang tight!",
		"{name}! Don't you dare die on me!",
		"Hold on, {name}, cavalry's coming!",
	},
	revived = {
		"Thanks, {name}. Don't make it weird.",
		"Back in the air! Thanks, {name}!",
		"I had it handled. ...Thanks, {name}.",
	},
	reviving = {
		"Up you go, {name}! Show's not over!",
		"Rise and shine, {name}!",
		"You owe me a drink, {name}.",
	},
	perk = {
		any = {
			"*BUUURP!* Excuse me!",
			"Ugh! Who makes this stuff?!",
			"Mmm! Tastes like victory!",
			"Gross! ...Gimme another.",
		},
		ironhide = {
			"RAAAGH! I feel like I could punch a truck!",
			"Tastes like pennies! I LOVE IT!",
		},
		quickhands = {
			"Ooh, tingly fingers!",
		},
		rapidround = {
			"Spicy! Like jet fuel!",
		},
		fleetfoot = {
			"Woo! Zoom zoom!",
		},
		thirdhand = {
			"More guns? Don't mind if I do!",
		},
		secondwind = {
			"Tastes like a near-death experience. My favourite.",
		},
	},
	box_good = {
		"Oh, baby! Come to mama!",
		"Now we're talking!",
		"Jackpot!",
		"Yes! Yes! YES!",
	},
	box_bad = {
		"Oh, come on! What is this junk?!",
		"Really? REALLY?!",
		"This box hates me.",
		"#@$%! I want a refund!",
	},
	box_special = {
		"What the #@$% is this thing? I love it!",
		"It's got lights on it! Ha!",
		"Whatever it is, it's mine now.",
	},
	box_move = {
		"Hey! Where are you going?! Come back here!",
		"Typical. The good stuff always leaves.",
		"Bye, box! I'll find you!",
		"Oh sure, just float away. Real classy.",
	},
	upgrade = {
		"Ooh! It came out shinier!",
		"That machine is my new best friend.",
		"Now THIS is a gun!",
	},
	wallbuy = {
		"Off the rack!",
		"Cash and carry!",
		"Mine now!",
		"Ka-ching!",
	},
	door = {
		"Knock knock!",
		"Open sesame!",
		"Let's see what's behind door number one!",
		"Ooh, new room. Fancy.",
	},
	power = {
		"Lights, camera, action!",
		"Let there be light! And zombies. Mostly zombies.",
		"Power's on! Who wants a soda?",
	},
	powerup = {
		fullreload = { "Ammo! Merry Christmas to me!", "Locked and loaded!", "Full tank, baby!" },
		onehit = { "One punch! Let's go!", "Everybody's made of paper!" },
		doublepay = { "Double the dough!", "Payday! Twice!" },
		blast = { "KABOOM! Ha ha!", "Now THAT'S a finale!" },
		boardsup = { "Somebody fixed the windows! Wasn't me.", "Boards are up! Nice." },
		bargain = { "Sale! Everything must go!", "Cheap thrills!" },
	},
	trap = {
		"Let's light this candle!",
		"Fry, baby, fry!",
	},
	teleport = {
		"WHEEE! Again! Again!",
		"Better than a loop-the-loop!",
	},
	egg = {
		"Uh. Did that thing just glow?",
		"Weird. Shiny. I'm into it.",
	},
	idle = {
		"I once flew under a bridge on a dare. This is worse.",
		"Somebody's gonna write a song about me after this.",
		"When this is over, I'm buying a bigger plane.",
		"Anybody got gum?",
		"Is it just me, or do they smell worse today?",
	},
	gameover = {
		"Well, #@$%. Best show I ever did.",
		"Curtain call. Take a bow, boys.",
	},
	deny_points = {
		"I'm broke! Somebody spot me!",
		"Too rich for my blood.",
		"Can't afford it. Story of my life.",
	},
}

--=====================================================================
-- BARNABY "BRICKS" THORNE: circus strongman. Gentle, hungry, polite.
--=====================================================================
L.bricks = {
	intro = {
		"Ma always said I'd end up somewhere strange. She was right.",
		"Okay. Okay. Nobody panic. Especially me.",
		"I'm Bricks. I lift things. And now, I guess, I shoot things.",
	},
	round_start = {
		"Uh oh. More of 'em.",
		"Here they come! Everybody stay close to me!",
		"I don't like this part.",
		"They never knock. Rude.",
		"Okay, big breath. Let's do this.",
		"Why do they always come at dinnertime?",
	},
	round_end = {
		"Phew! Anybody hungry? I'm hungry.",
		"We did it! ...We did it, right?",
		"Is it over? It's never over.",
		"Good teamwork, everybody!",
		"Snack time. I hid a sandwich somewhere.",
	},
	special = {
		ice = {
			"Brrr! Why are they frozen? Did somebody leave 'em in the icebox?",
			"Ice zombies? Ma never told me about ice zombies!",
			"My nose is cold. My NOSE is cold!",
		},
	},
	kill = {
		"Sorry, mister!",
		"Got one!",
		"Please stay down.",
		"Didn't mean to! ...Okay, I meant to.",
		"Night night!",
		"Oof!",
		"Go away!",
		"That's for scaring me!",
	},
	headshot = {
		"Bonk!",
		"Right on the head! Sorry!",
		"I aimed for that! I think!",
		"Ma would be proud. Maybe.",
		"Bullseye! Is that how you say it?",
	},
	melee_kill = {
		"Hug of doom!",
		"I used to bend horseshoes like that!",
		"Smoosh!",
		"Didn't need a gun for that one.",
	},
	multikill = {
		"Whoa! A bunch of 'em at once!",
		"Strike! Like bowling!",
		"That's a whole family! Sorry, family!",
		"I'm on a roll!",
	},
	crawler = {
		"Aw, he lost his legs. That's sad. Still gotta stop him, though.",
		"Why's he still crawling? Just lie down, mister!",
		"Creepy crawly! I hate creepy crawly!",
	},
	last_zombie = {
		"Just one left! Be careful, everybody!",
		"Last one! Don't let him sneak up!",
		"One more! Then snacks!",
	},
	hurt_low = {
		"Ow ow ow! That really hurts!",
		"I need a bandage! And a hug!",
		"I'm hurt bad, guys!",
		"Not the face!",
	},
	downed = {
		"I'm down! Help! Please!",
		"Ma! ...I mean, guys! Help!",
		"Somebody pick me up! I'm heavy, sorry!",
		"I fell over! Help!",
	},
	teammate_down = {
		"{name}! I got you! Hold on!",
		"Nobody touches {name}!",
		"{name} is hurt! Coming!",
	},
	revived = {
		"Thank you, {name}! You're my best friend now!",
		"You picked me up, {name}! I'm heavy!",
		"Thanks, {name}! I'd hug you, but... zombies.",
	},
	reviving = {
		"Up we go, {name}! Easy does it!",
		"I gotcha, {name}! Bricks has got you!",
		"Don't worry, {name}, I lift heavy stuff all the time!",
	},
	perk = {
		any = {
			"*BUUUUURP* ...Excuse me! Ma would be so mad!",
			"Ooh, tastes like cherry! I think!",
			"Bleh! Tastes like feet!",
			"Mmm! Can I have seconds?",
		},
		ironhide = {
			"GRRRAAAH! I feel like a mountain!",
			"Tastes like iron! Strong iron!",
		},
		quickhands = {
			"My fingers feel all zippy!",
		},
		rapidround = {
			"Hot! Hot hot hot! Water!",
		},
		fleetfoot = {
			"I'm fast! I've never been fast!",
		},
		thirdhand = {
			"Another gun? I'll name it Steve.",
		},
		secondwind = {
			"Tastes like Grandma's medicine. Bleh.",
		},
	},
	box_good = {
		"Ooh! A big one! I like big ones!",
		"This is the best present ever!",
		"Thank you, box!",
		"Look at this! I'm gonna name it Gerald.",
	},
	box_bad = {
		"Oh. It's small. That's okay. Small is fine.",
		"Ma said never look a gift box in the mouth.",
		"Aw, man.",
		"This one's kinda sad. Like me.",
	},
	box_special = {
		"It's making noises! Is it alive?! Is it friendly?!",
		"I don't know what it is, but it's glowing and I love it.",
		"Is this a ray gun? Like in the funnies?!",
	},
	box_move = {
		"The box ran away! Was it something I said?",
		"Bye, box! Come back soon!",
		"Hey! It flew away! Boxes don't fly!",
		"Aw, I scared it off.",
	},
	upgrade = {
		"It's all shiny and new!",
		"The machine gave it back bigger! Thanks, machine!",
		"Ooh, it sparkles!",
	},
	wallbuy = {
		"I'll take this one, please!",
		"Got it!",
		"Off the wall! Like a bad picture!",
		"Ooh, a new one!",
	},
	door = {
		"Open sesame! I always wanted to say that.",
		"Let's see what's in here! Hopefully food.",
		"I opened it! Doors are easy for me.",
		"Hello? Anybody home? ...Please say no.",
	},
	power = {
		"Lights! I don't like the dark!",
		"The lights came on! It's less scary now! A little.",
		"Power's on! Now I can see 'em better. Not sure I wanted that.",
	},
	powerup = {
		fullreload = { "Ammo! Like a free lunch!", "All full! Like my tummy after Sunday dinner!", "Bullets for everybody!" },
		onehit = { "Everybody's squishy now!", "One bonk each! Easy!" },
		doublepay = { "Double money! I'm buying a sandwich!", "Twice the points! Ma would be so happy!" },
		blast = { "Whoa! Where'd they all go?!", "Boom! Bye-bye, everybody!" },
		boardsup = { "Somebody fixed all the windows! Nice!", "Boards are back! I like boards!" },
		bargain = { "Sale! Ma loves a sale!", "Everything's cheap! Like the five-and-dime!" },
	},
	trap = {
		"Zap 'em! Sorry, guys!",
		"I pulled the lever! Was that right?",
	},
	teleport = {
		"Whoa whoa whoa! My tummy!",
		"I think I left my stomach over there!",
	},
	egg = {
		"Did that thing just move? Guys?",
		"That's weird. Is it supposed to do that?",
	},
	idle = {
		"Ma makes the best meatballs. I miss Ma.",
		"I could lift that car. Should I lift that car?",
		"Anybody wanna arm wrestle? No? Okay.",
		"I'm not scared. You're scared.",
		"I named all my guns. That one's Peggy.",
	},
	gameover = {
		"Sorry, Ma. I tried.",
		"Good game, everybody. I love you guys.",
	},
	deny_points = {
		"I don't have enough. Can somebody lend me?",
		"Aw, I'm short.",
		"Not enough points. Story of my life.",
	},
}

--=====================================================================
-- ADA QUILL: radio operator. Fast, suspicious, wrong about everything.
--=====================================================================
L.ada = {
	intro = {
		"Testing, testing. If anyone's receiving this, it's NOT a drill.",
		"I knew it. I KNEW it. Nobody listened. Now look.",
		"Ada Quill, radio operator. Write down everything. It's evidence.",
	},
	round_start = {
		"More incoming! It's a coordinated signal, I'm telling you!",
		"Here they come! Right on schedule. Suspicious.",
		"Another wave. Someone's sending them. Someone always is.",
		"Contacts! Lots of contacts!",
		"They're following a frequency. I can almost hear it.",
		"Stay sharp, team. Nobody touch anything weird. Yet.",
	},
	round_end = {
		"Signal's quiet. Too quiet. Classic.",
		"Lull in transmission. Use it.",
		"That's a pattern. I'm logging that.",
		"Breathe. Reload. Question everything.",
		"We won the round. They wanted us to win the round.",
	},
	special = {
		ice = {
			"Frozen?! It's a cold-storage program! I read about this!",
			"Ice zombies. Cryogenics. Government cryogenics.",
			"Temperature's dropping. That's not weather, that's a weapon.",
		},
	},
	kill = {
		"Neutralized!",
		"Target down!",
		"Another one for the files!",
		"Hah! Didn't see that coming, did you?",
		"That's one less witness.",
		"Logged it.",
		"Off the air!",
		"Signal lost! Yours, specifically!",
	},
	headshot = {
		"Right in the receiver!",
		"Headshot! Dead centre!",
		"Frequency: terminated.",
		"Precision! That's science!",
		"Clean shot. Clean data.",
	},
	melee_kill = {
		"Hands-on research!",
		"Close-range transmission!",
		"Static shock!",
		"Up close! Not my preference!",
	},
	multikill = {
		"Multiple targets down! Excellent data!",
		"Mass disconnection!",
		"That's a whole broadcast network gone!",
		"Chain reaction! I knew that would work!",
	},
	crawler = {
		"No legs and still homing in. They're tracking something. Us, probably.",
		"Crawler! Fascinating! Disgusting! Fascinating!",
		"Like a broken antenna, still twitching.",
	},
	last_zombie = {
		"One signal left on the scope!",
		"Last one! Don't let it phone home!",
		"Single contact remaining!",
	},
	hurt_low = {
		"I'm hit! Lot of red on the readout!",
		"Medic! Is there a medic? There's never a medic!",
		"Critical damage! That's me! I'm the damage!",
		"Okay, ow. That's a lot of blood.",
	},
	downed = {
		"I'm down! Mayday, mayday!",
		"Somebody get me up! I have notes to finish!",
		"Signal's fading! Help!",
		"Down! I'm down! This is not in the manual!",
	},
	teammate_down = {
		"{name}'s down! Moving to assist!",
		"Hold on, {name}! Don't you dare go off the air!",
		"{name}! Stay on the line!",
	},
	revived = {
		"Thanks, {name}! I'll put you in my report. Favourably.",
		"Back online! Thank you, {name}!",
		"You saved me, {name}. That's going in the file.",
	},
	reviving = {
		"Up, {name}! We need everybody!",
		"Reconnecting {name}... connected!",
		"Come on, {name}, back on the air!",
	},
	perk = {
		any = {
			"*BURP* Pardon! The fizz is a cover for the additives.",
			"Tastes like chemicals. Interesting chemicals.",
			"Ugh! Bitter! Definitely experimental.",
			"Mmm, actually? Pretty good. I hate that it's good.",
		},
		ironhide = {
			"AAARGH! My skin feels like a tank! Is that normal?!",
			"Tastes like metal shavings. Very good metal shavings.",
		},
		quickhands = {
			"I can feel my reflexes upgrading! Fascinating!",
		},
		rapidround = {
			"Spicy! My trigger finger is vibrating!",
		},
		fleetfoot = {
			"Speed formula! They've been sitting on this!",
		},
		thirdhand = {
			"Extra carrying capacity. Somebody engineered this.",
		},
		secondwind = {
			"Tastes like... deja vu. Huh.",
		},
	},
	box_good = {
		"Oh, this is military grade! Classified, probably!",
		"Excellent! Somebody's supplying us. Who? WHY?",
		"Now that's a serious piece of hardware!",
		"Perfect. Thank you, mysterious benefactor.",
	},
	box_bad = {
		"This? This is surplus junk!",
		"They're testing us. With bad guns.",
		"Defective. I'm filing a complaint.",
		"Who's stocking this? Amateurs!",
	},
	box_special = {
		"This is experimental! I KNEW they had these!",
		"It's humming at a frequency I don't recognise!",
		"Prototype. Obviously. Don't tell anyone.",
	},
	box_move = {
		"It's moving! It's on a track! A secret track!",
		"The box relocated! Somebody's watching us!",
		"Where's it going?! Follow the box! No, wait, zombies.",
		"It knows when we're close. Think about that.",
	},
	upgrade = {
		"It modified the weapon! Molecular restructuring! Probably!",
		"That machine is NOT standard issue.",
		"Upgraded! Don't ask me how. I'll figure it out.",
	},
	wallbuy = {
		"Requisitioned!",
		"Who mounts rifles on walls? Planned. All planned.",
		"I'll take that, thank you.",
		"Acquired!",
	},
	door = {
		"New area! Map it, everyone!",
		"Opening it. If there's a secret lab, I'm calling it.",
		"Careful. Doors are how they get you.",
		"Breaching! ...Okay, unlocking.",
	},
	power = {
		"Power restored! Now we can find the transmitter!",
		"Grid's live! Somebody's routing power somewhere. Follow the cables!",
		"The lights are on! And something just started humming. Great.",
	},
	powerup = {
		fullreload = { "Resupply! From WHERE, though?", "Full ammo! Courtesy of our invisible friends!", "Restocked! Don't question it. I'll question it later." },
		onehit = { "Their bodies are compromised! Hit them now!", "One-hit kills! Tactical advantage!" },
		doublepay = { "Double points! Someone's adjusting the economy!", "Payday times two! Inflation's real, people!" },
		blast = { "Atomic! I KNEW it was atomic!", "Total wipe! That was a controlled detonation!" },
		boardsup = { "All windows secured! Remotely! Suspicious, but convenient.", "Boards back up! Who's doing that?" },
		bargain = { "Prices dropped! Market manipulation!", "Discount! Buy now, ask questions later!" },
	},
	trap = {
		"Activating the device! Stand clear!",
		"High voltage! I've always wanted to say that!",
	},
	teleport = {
		"Matter transmission! It works! It WORKS!",
		"We teleported! I'm writing a paper!",
	},
	egg = {
		"That's a signal! Someone's sending us a message!",
		"Anomaly detected. Note it. NOTE IT.",
	},
	idle = {
		"Did anybody else notice the moon looks wrong?",
		"It's the water. It's always the water.",
		"If I don't make it, my notes are under the radio. Read them.",
		"They're not zombies. They're... no, okay, they're zombies.",
		"I've been keeping a list. Of everything. Including you.",
	},
	gameover = {
		"Transmission ending. Tell them... tell them I was right.",
		"Signing off. For good, this time.",
	},
	deny_points = {
		"Insufficient funds! The system's rigged!",
		"Can't afford it. Typical.",
		"Not enough points. Budget cuts, everybody.",
	},
}

--=====================================================================
-- BANTER: two of them, close together, a quiet moment. Each exchange is
-- said in order, by whoever its lines name; only when both are there.
--=====================================================================
L.banter = {
	-- Rook and Viv
	{ { "viv", "Hey Gramps, how many'd you get?" }, { "rook", "Enough." }, { "viv", "That's not a number!" } },
	{ { "rook", "You talk a great deal while you shoot." }, { "viv", "Keeps my aim steady!" }, { "rook", "Keeps them coming, too." } },
	{ { "viv", "When we get out of here, I'm taking you flying, Gramps." }, { "rook", "I'll keep my feet on the ground, thank you." } },
	-- Rook and Bricks
	{ { "bricks", "Mister Rook, are you scared?" }, { "rook", "Of them? No. Of running out of tea? Terribly." } },
	{ { "rook", "You're a gentle sort, for a big fellow." }, { "bricks", "Ma says I wouldn't hurt a fly." }, { "rook", "Good. Save it for them." } },
	{ { "bricks", "Did you ever see a sea monster from your lighthouse?" }, { "rook", "Once. Turned out to be a walrus." }, { "bricks", "Wow!" } },
	-- Rook and Ada
	{ { "ada", "Rook, have you noticed they only come at night?" }, { "rook", "They come all day." }, { "ada", "Exactly. Suspicious." } },
	{ { "rook", "You've a theory for everything, girl." }, { "ada", "And not one of them has been disproven!" }, { "rook", "Nor proven." } },
	{ { "ada", "Did your lighthouse ever pick up strange signals?" }, { "rook", "Ships' horns." }, { "ada", "...Coded ships' horns?" } },
	-- Viv and Bricks
	{ { "viv", "Hey Big Guy, betcha I get more kills than you." }, { "bricks", "I'm not counting." }, { "viv", "I am. You're losing." } },
	{ { "bricks", "Viv, can you really fly a plane upside down?" }, { "viv", "Upside down, sideways, through a barn." }, { "bricks", "Was the barn okay?" }, { "viv", "...No." } },
	{ { "viv", "If I go down, you're carrying me, Big Guy." }, { "bricks", "I carry everybody! It's my job!" } },
	-- Viv and Ada
	{ { "ada", "Viv, what if the zombies are from outer space?" }, { "viv", "Then they're ugly space men. Shoot 'em anyway." } },
	{ { "viv", "Sparky, do you ever just shoot without thinking?" }, { "ada", "Never." }, { "viv", "Try it. It's great." } },
	{ { "ada", "I'm logging your kills for the record." }, { "viv", "Finally! Somebody appreciates me!" }, { "ada", "You've also wasted forty bullets." }, { "viv", "Delete that." } },
	-- Bricks and Ada
	{ { "bricks", "Ada, are we gonna be okay?" }, { "ada", "Statistically? Unclear." }, { "bricks", "...Can you say it nicer?" }, { "ada", "We'll be fine!" } },
	{ { "ada", "Bricks, don't eat anything you find down here." }, { "bricks", "...Define \"anything\"." } },
	{ { "bricks", "Ada, what do you think the box is?" }, { "ada", "A supply drop on a hidden rail system." }, { "bricks", "I think it's magic." }, { "ada", "Magic isn't real, Bricks." }, { "bricks", "Neither were zombies." } },
}

return L
