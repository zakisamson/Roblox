--!strict
--[[
	TriviaBank (SERVER-ONLY)
	Facts and their True/False questions for Trivia Mode.

	Rules:
	- Never parent this module into ReplicatedStorage: `answer` is the key.
	- Keep ids unique and stable; they are stored in player data (seen and
	  learned facts), so renaming an id makes the fact "new" again.
	- One fact teaches one idea. Each question must be answerable from its
	  fact, and `why` should explain, not just repeat the answer.
	- `visual` describes the picture a future art pass should draw.
]]

export type Question = {
	statement: string,
	answer: boolean,
	why: string,
	extra: string,
}

export type Fact = {
	id: string,
	theme: string,
	headline: string,
	body: string,
	extra: string,
	visual: string,
	questions: { Question },
}

local function q(statement: string, answer: boolean, why: string, extra: string?): Question
	return { statement = statement, answer = answer, why = why, extra = extra or "" }
end

local function fact(
	id: string,
	theme: string,
	headline: string,
	body: string,
	extra: string,
	visual: string,
	questions: { Question }
): Fact
	return {
		id = id,
		theme = theme,
		headline = headline,
		body = body,
		extra = extra,
		visual = visual,
		questions = questions,
	}
end

local Facts: { Fact } = {
	-- Space -------------------------------------------------------------
	fact("SPACE_VENUS_DAY", "Space", "A day on Venus is longer than its year",
		"Venus takes about 243 Earth days to spin once, but only about 225 Earth days to orbit the Sun.",
		"Venus spins backwards, so the Sun rises in the west there.",
		"Venus next to the Sun with a slow spin arrow", {
			q("A day on Venus is longer than a year on Venus.", true,
				"One spin takes about 243 Earth days; one trip around the Sun takes about 225.",
				"Venus spins in the opposite direction to most planets."),
		}),
	fact("SPACE_SUNLIGHT", "Space", "Sunlight is about 8 minutes old",
		"Light from the Sun takes about 8 minutes and 20 seconds to travel the 150 million km to Earth.",
		"So when you see the Sun, you see it as it was 8 minutes ago.",
		"A light ray travelling from the Sun to Earth with a timer", {
			q("Light from the Sun reaches Earth in about 8 minutes.", true,
				"Light covers the 150 million km in roughly 8 minutes and 20 seconds.",
				"Light from the Moon takes only about 1.3 seconds."),
		}),
	fact("SPACE_MOON_FOOTPRINTS", "Space", "Moon footprints can last millions of years",
		"The Moon has no air, wind or rain, so nothing wears away the footprints astronauts left there.",
		"Only tiny meteorite impacts slowly disturb the Moon's dust.",
		"An astronaut boot print in grey Moon dust", {
			q("Footprints on the Moon are blown away by wind within a few years.", false,
				"The Moon has no atmosphere, so there is no wind to erase them.",
				"The Apollo footprints from 1969 are still there."),
		}),
	fact("SPACE_SATURN_DENSITY", "Space", "Saturn is less dense than water",
		"Saturn is mostly hydrogen and helium. On average it is lighter than the same volume of water.",
		"It is still about 95 times heavier than Earth, because it is so big.",
		"Saturn floating in a giant bathtub", {
			q("Saturn is less dense than water.", true,
				"Its average density is about 0.7 g/cm³; water is 1 g/cm³.",
				"Saturn is the only planet in our solar system less dense than water."),
		}),

	-- Animals -----------------------------------------------------------
	fact("ANIMAL_OCTOPUS_HEARTS", "Animals", "Octopuses have three hearts",
		"Two hearts pump blood through the gills. The third pumps it around the rest of the body.",
		"Their blood is blue because it carries oxygen with copper, not iron.",
		"An octopus with its three hearts highlighted", {
			q("Octopuses have only one heart.", false,
				"They have three: two pump blood to the gills and one pumps it to the body.",
				"Their blood is blue because it uses copper."),
		}),
	fact("ANIMAL_FLAMINGO_GROUP", "Animals", "A group of flamingos is a 'flamboyance'",
		"Many animal groups have special names. Flamingos together are called a flamboyance.",
		"Flamingos are pink because of pigments in the shrimp and algae they eat.",
		"A crowd of pink flamingos standing on one leg", {
			q("A group of flamingos is called a 'flamboyance'.", true,
				"That is the collective noun for flamingos.",
				"A group of crows is called a 'murder'."),
		}),
	fact("ANIMAL_KOALA_SLEEP", "Animals", "Koalas sleep up to 20 hours a day",
		"Koalas eat eucalyptus leaves, which give very little energy, so they rest most of the day.",
		"",
		"A koala asleep in the fork of a eucalyptus tree", {
			q("Koalas sleep for only about 4 hours a day.", false,
				"They sleep or rest for around 18 to 20 hours a day to save energy.",
				"Eucalyptus leaves are tough to digest and low in energy."),
		}),

	-- Human Body --------------------------------------------------------
	fact("BODY_BABY_BONES", "Human Body", "Babies have more bones than adults",
		"A newborn has around 300 bones. Many fuse together as we grow, leaving adults with 206.",
		"The smallest bone, the stapes, is inside your ear.",
		"A baby skeleton next to an adult skeleton", {
			q("Babies have fewer bones than adults.", false,
				"Babies have about 300 bones. Many fuse as they grow, so adults have 206.",
				"The smallest bone in your body is in your ear."),
		}),
	fact("BODY_HEARTBEATS", "Human Body", "Your heart beats about 100,000 times a day",
		"At around 70 beats a minute, a resting heart beats roughly 100,000 times every day.",
		"",
		"A heart with a counter rolling past 100,000", {
			q("A human heart beats about 100,000 times a day.", true,
				"About 70 beats a minute × 1,440 minutes ≈ 100,000 beats.",
				"Over a lifetime that adds up to billions of beats."),
		}),
	fact("BODY_TONGUE_MAP", "Human Body", "The 'tongue map' is a myth",
		"Every part of your tongue that has taste buds can taste sweet, salty, sour, bitter and umami.",
		"The myth came from a misread German study from 1901.",
		"A tongue with the old zone map crossed out", {
			q("Each part of your tongue can taste only one flavour.", false,
				"Taste buds all over the tongue can detect every basic taste.",
				"Umami is the savoury taste found in foods like broth and cheese."),
		}),
	fact("BODY_STOMACH_LINING", "Human Body", "Your stomach lining renews every few days",
		"Stomach acid is strong, so the cells lining your stomach are replaced every few days.",
		"A layer of mucus also protects the stomach from its own acid.",
		"A stomach with a fresh layer of cells", {
			q("The inner lining of your stomach replaces itself every few days.", true,
				"Its surface cells wear out quickly in the acid and are constantly replaced.",
				"Mucus helps stop the stomach from digesting itself."),
		}),

	-- Geography ---------------------------------------------------------
	fact("GEO_RUSSIA_TIMEZONES", "Geography", "Russia spans 11 time zones",
		"Russia is so wide that when people in the far east wake up, it is still the evening before in the west.",
		"",
		"A map of Russia split into time-zone strips", {
			q("Russia spans more than 10 time zones.", true,
				"Russia covers 11 time zones from west to east.",
				"France has even more if you count its overseas territories."),
		}),
	fact("GEO_CANADA_LAKES", "Geography", "Canada has more lakes than the rest of the world",
		"Canada has over half of the world's natural lakes, many carved out by glaciers during the ice ages.",
		"",
		"A map of Canada dotted with blue lakes", {
			q("Canada has more lakes than all other countries combined.", true,
				"Most of the world's natural lakes are in Canada, many left behind by glaciers.",
				"Lakes cover almost 9% of Canada."),
		}),
	fact("GEO_AFRICA_HEMISPHERES", "Geography", "Africa sits in all four hemispheres",
		"Both the equator and the prime meridian cross Africa, so it is in the north, south, east and west.",
		"",
		"Africa with the equator and prime meridian drawn across it", {
			q("Africa is the only continent in all four hemispheres.", true,
				"The equator and the prime meridian both cross it.",
				"They meet in the ocean just off West Africa."),
		}),
	fact("GEO_DEAD_SEA", "Geography", "The Dead Sea shore is the lowest land on Earth",
		"The shores of the Dead Sea are about 430 metres below sea level, lower than anywhere else on land.",
		"The water is so salty that people float easily.",
		"A person floating and reading on the Dead Sea", {
			q("The shore of the Dead Sea is the lowest land on Earth.", true,
				"It lies about 430 metres below sea level.",
				"Its very salty water lets people float with ease."),
		}),

	-- Ocean -------------------------------------------------------------
	fact("OCEAN_PACIFIC_SIZE", "Ocean", "The Pacific is bigger than all land combined",
		"The Pacific covers about 165 million km², more than all of Earth's land put together (about 149 million km²).",
		"",
		"The Pacific Ocean beside all the continents stacked together", {
			q("The Pacific Ocean is bigger than all of Earth's land combined.", true,
				"About 165 million km² of ocean versus about 149 million km² of land.",
				"It is also the deepest ocean."),
		}),
	fact("OCEAN_MARIANA_DEPTH", "Ocean", "The deepest trench is deeper than Everest is tall",
		"The Mariana Trench goes down about 11 km. Mount Everest rises about 8.8 km.",
		"",
		"Mount Everest dropped into the Mariana Trench with water above it", {
			q("Mount Everest would fit inside the Mariana Trench.", true,
				"The trench is about 11 km deep; Everest is about 8.8 km tall.",
				"There would still be about 2 km of water above the summit."),
		}),
	fact("OCEAN_OXYGEN", "Ocean", "The ocean makes about half our oxygen",
		"Tiny ocean plants called phytoplankton make roughly half of the oxygen on Earth.",
		"",
		"Phytoplankton under a microscope, releasing bubbles", {
			q("Tiny ocean plants make about half of Earth's oxygen.", true,
				"Phytoplankton produce roughly 50% of the oxygen we breathe.",
				"They are so small you need a microscope to see them."),
		}),

	-- History -----------------------------------------------------------
	fact("HISTORY_PYRAMID_RECORD", "History", "The Great Pyramid held a record for ~3,800 years",
		"It was the tallest human-made structure on Earth until Lincoln Cathedral in England passed it around 1311.",
		"",
		"The Great Pyramid with a height marker", {
			q("The Great Pyramid was the tallest human-made structure for only about 100 years.", false,
				"It held the record for about 3,800 years, until around 1311.",
				"Lincoln Cathedral's spire later collapsed in 1548."),
		}),
	fact("HISTORY_CLEOPATRA_TIME", "History", "Cleopatra lived closer to the Moon landing than to the pyramids",
		"The Great Pyramid was built around 2560 BC. Cleopatra died in 30 BC, about 2,000 years before 1969.",
		"",
		"A timeline: pyramid, Cleopatra, Moon landing", {
			q("Cleopatra lived closer in time to the Moon landing than to the building of the Great Pyramid.", true,
				"About 2,500 years separate her from the pyramid, but about 2,000 from the Moon landing.",
				"The pyramids were already ancient in her time."),
		}),
	fact("HISTORY_OXFORD_AZTECS", "History", "Oxford University is older than the Aztec Empire",
		"Teaching at Oxford began by 1096. The Aztec capital Tenochtitlan was founded in 1325.",
		"",
		"An old university tower next to an Aztec temple", {
			q("Oxford University is older than the Aztec Empire.", true,
				"Oxford was teaching by 1096; Tenochtitlan was founded in 1325.",
				"Tenochtitlan was built on an island in a lake."),
		}),
	fact("HISTORY_VIKING_HELMETS", "History", "Vikings did not wear horned helmets",
		"No Viking battle helmet with horns has ever been found. The idea came from 1800s costumes and art.",
		"",
		"A plain round Viking helmet next to a crossed-out horned one", {
			q("Viking warriors commonly wore horned helmets into battle.", false,
				"There is no evidence of horned battle helmets; the idea came from 19th-century art and opera.",
				"The only complete Viking helmet found is plain and round."),
		}),

	-- Technology --------------------------------------------------------
	fact("TECH_FIRST_BUG", "Technology", "The first computer 'bug' was a real bug",
		"In 1947, engineers found a moth stuck in the Harvard Mark II computer and taped it into their logbook.",
		"",
		"A moth taped into a logbook", {
			q("The first recorded computer 'bug' was a real insect.", true,
				"A moth was found in the Harvard Mark II in 1947 and taped into the logbook.",
				"Engineers had used 'bug' for faults before, but this made it famous."),
		}),
	fact("TECH_FIRST_WEBSITE", "Technology", "The first website went live in 1991",
		"Tim Berners-Lee put the first website online at CERN in 1991. It explained what the web was.",
		"",
		"An old computer screen showing a plain text web page", {
			q("The first website went online in the early 1990s.", true,
				"It went live at CERN in 1991.",
				"You can still visit a copy of it today."),
		}),
	fact("TECH_QWERTY", "Technology", "QWERTY was made for typewriters",
		"The QWERTY layout was designed in the 1870s for mechanical typewriters, long before computers.",
		"",
		"A vintage typewriter with QWERTY keys", {
			q("The QWERTY keyboard layout was invented for computers.", false,
				"It was designed in the 1870s for typewriters.",
				"Computers kept it because people were already used to it."),
		}),

	-- Nature ------------------------------------------------------------
	fact("NATURE_BAMBOO_GROWTH", "Nature", "Some bamboo grows almost 1 metre a day",
		"Certain bamboo species can grow up to about 90 cm in 24 hours, one of the fastest-growing plants on Earth.",
		"",
		"A bamboo stalk next to a height ruler", {
			q("Some bamboo can grow almost 1 metre in a single day.", true,
				"Some species grow up to about 90 cm in 24 hours.",
				"Bamboo is a grass, not a tree."),
		}),
	fact("NATURE_BANANA_BERRY", "Nature", "Bananas are berries, strawberries are not",
		"To botanists, a berry grows from one flower with one ovary. Bananas fit; strawberries do not.",
		"",
		"A banana labelled berry and a strawberry labelled not a berry", {
			q("Botanically, strawberries are berries but bananas are not.", false,
				"It is the other way round: bananas are berries, strawberries are not.",
				"Grapes and tomatoes are berries too."),
		}),

	-- Science -----------------------------------------------------------
	fact("SCIENCE_LIGHTNING_HEAT", "Science", "Lightning is hotter than the Sun's surface",
		"A lightning bolt can reach about 30,000 °C, roughly five times hotter than the surface of the Sun.",
		"",
		"A lightning bolt beside the Sun with thermometers", {
			q("Lightning is cooler than the surface of the Sun.", false,
				"Lightning reaches about 30,000 °C, about five times hotter.",
				"A bolt lasts only a fraction of a second."),
		}),
	fact("SCIENCE_ICE_EXPANDS", "Science", "Water grows when it freezes",
		"Water expands by about 9% as it turns to ice. That makes ice lighter than water, so it floats.",
		"",
		"An ice cube floating in a glass of water", {
			q("Water shrinks when it freezes.", false,
				"It expands by about 9%, which is why ice floats.",
				"That is also why frozen pipes can burst."),
		}),
	fact("SCIENCE_SOUND_SPACE", "Science", "Space is silent",
		"Sound needs something to travel through, like air or water. Space is almost empty, so sound cannot travel.",
		"",
		"Two astronauts shouting with no sound waves between them", {
			q("Sound travels through space just like it does on Earth.", false,
				"Sound needs a medium such as air; space is nearly a vacuum.",
				"Astronauts talk to each other by radio."),
		}),

	-- Food --------------------------------------------------------------
	fact("FOOD_HONEY_LASTS", "Food", "Honey can stay edible for thousands of years",
		"Very little water and high acidity stop bacteria from growing. Honey has been found in ancient Egyptian tombs.",
		"",
		"An ancient clay jar of honey", {
			q("Honey goes bad within a few years, even when sealed.", false,
				"Sealed honey can last for thousands of years because bacteria cannot grow in it.",
				"Archaeologists have found honey in ancient Egyptian tombs."),
		}),
	fact("FOOD_PEANUTS_LEGUMES", "Food", "Peanuts are not nuts",
		"Peanuts grow underground in pods, like beans and peas. That makes them legumes.",
		"",
		"A peanut plant with pods growing under the soil", {
			q("Peanuts are true nuts, like hazelnuts.", false,
				"They are legumes that grow in pods underground, like beans.",
				"Hazelnuts and chestnuts are true nuts."),
		}),
}

local ById: { [string]: Fact } = {}
for _, entry in Facts do
	assert(ById[entry.id] == nil, `[TriviaBank] duplicate fact id {entry.id}`)
	assert(#entry.questions > 0, `[TriviaBank] fact {entry.id} has no questions`)
	ById[entry.id] = entry
end

return {
	Facts = Facts,
	ById = ById,
}
