--!strict
--[[
	QuestionBank (SERVER-ONLY)
	Central question storage (SDD §3).

	Rules:
	- Never parent this module into ReplicatedStorage.
	- `answer` is the answer key and must never be sent to clients.
	- Keep ids unique; ids are used for per-player history and analytics.

	Difficulty: 1 = easy, 2 = medium, 3 = hard.
]]

export type Question = {
	id: string,
	category: string,
	difficulty: number,
	statement: string,
	answer: boolean,
	explanation: string,
	enabled: boolean,
}

local function q(
	id: string,
	category: string,
	difficulty: number,
	statement: string,
	answer: boolean,
	explanation: string
): Question
	return {
		id = id,
		category = category,
		difficulty = difficulty,
		statement = statement,
		answer = answer,
		explanation = explanation,
		enabled = true,
	}
end

local QuestionBank: { Question } = {
	-- -----------------------------------------------------------------
	-- Easy (difficulty 1)
	-- -----------------------------------------------------------------
	q("SCI_001", "Science", 1, "The Earth revolves around the Sun.", true, "The Earth orbits the Sun once roughly every 365 days."),
	q("SCI_002", "Science", 1, "The Sun is a star.", true, "The Sun is a medium-sized main-sequence star."),
	q("BIO_001", "Biology", 1, "Fish breathe using lungs.", false, "Fish absorb oxygen from water using gills."),
	q("GEO_001", "Geography", 1, "Mount Everest is the highest mountain above sea level.", true, "Everest's summit is about 8,849 m above sea level."),
	q("GEO_002", "Geography", 1, "The capital of Japan is Tokyo.", true, "Tokyo has been Japan's capital since 1868."),
	q("MAT_001", "Math", 1, "A triangle has four sides.", false, "A triangle has three sides; four-sided shapes are quadrilaterals."),
	q("SCI_003", "Science", 1, "Ice is frozen water.", true, "Water becomes ice at 0 degrees Celsius at standard pressure."),
	q("BIO_002", "Biology", 1, "Spiders have six legs.", false, "Spiders are arachnids and have eight legs."),
	q("BIO_003", "Biology", 1, "Humans have three hearts.", false, "Humans have one heart with four chambers."),
	q("AST_001", "Astronomy", 1, "The Moon is a planet.", false, "The Moon is a natural satellite of Earth."),
	q("BIO_004", "Biology", 1, "Honey is made by bees.", true, "Bees produce honey from flower nectar."),
	q("SCI_004", "Science", 1, "Lightning is hotter than the surface of the Sun.", true, "A lightning channel can exceed 30,000 K, far hotter than the Sun's surface."),
	q("BIO_005", "Biology", 1, "Penguins can fly.", false, "Penguins are flightless birds; they swim instead."),
	q("GEO_003", "Geography", 1, "The Pacific is the largest ocean on Earth.", true, "The Pacific covers about one third of the planet's surface."),
	q("SCI_005", "Science", 1, "Sound travels faster in water than in air.", true, "Sound moves roughly 4.3 times faster in water than in air."),
	q("CAL_001", "Calendar", 1, "A common year has 365 days.", true, "A common year has 365 days; a leap year has 366."),
	q("BIO_006", "Biology", 1, "Bats are birds.", false, "Bats are mammals; they give birth and produce milk."),
	q("CHE_001", "Chemistry", 1, "The chemical symbol for gold is Au.", true, "Au comes from the Latin word aurum."),
	q("BIO_007", "Biology", 1, "Plants need carbon dioxide to photosynthesize.", true, "Plants use CO2, water and light to make sugars."),
	q("MAT_002", "Math", 1, "A kilometer is longer than a mile.", false, "One mile is about 1.609 kilometers."),
	q("BIO_008", "Biology", 1, "Bananas grow on trees.", false, "Bananas grow on large herbaceous plants, not woody trees."),
	q("GEO_004", "Geography", 1, "The Great Wall of China is in Asia.", true, "The Great Wall is located in northern China."),
	q("BIO_009", "Biology", 1, "Camels store water in their humps.", false, "Humps store fat, which also acts as an energy reserve."),
	q("CHE_002", "Chemistry", 1, "Water boils at 100 degrees Celsius at sea level.", true, "At standard atmospheric pressure water boils at 100 C."),

	-- -----------------------------------------------------------------
	-- Medium (difficulty 2)
	-- -----------------------------------------------------------------
	q("BIO_010", "Biology", 2, "An adult human body typically has 206 bones.", true, "Babies start with more bones that later fuse."),
	q("SCI_006", "Science", 2, "Sound travels fastest in a vacuum.", false, "Sound needs a medium; it cannot travel through a vacuum."),
	q("GEO_005", "Geography", 2, "The Nile flows into the Mediterranean Sea.", true, "The Nile drains into the Mediterranean near Egypt's coast."),
	q("AST_002", "Astronomy", 2, "Venus is the hottest planet in the solar system.", true, "A runaway greenhouse effect keeps Venus around 465 C."),
	q("BIO_011", "Biology", 2, "DNA stands for deoxyribonucleic acid.", true, "DNA stores genetic instructions in cells."),
	q("AST_003", "Astronomy", 2, "Jupiter is the largest planet in the solar system.", true, "Jupiter's mass is more than twice all other planets combined."),
	q("HIS_001", "History", 2, "The French Revolution began in 1789.", true, "The storming of the Bastille took place on 14 July 1789."),
	q("BIO_012", "Biology", 2, "Sharks are mammals.", false, "Sharks are cartilaginous fish."),
	q("CAL_002", "Calendar", 2, "Century years are leap years only when divisible by 400.", true, "1900 was not a leap year; 2000 was."),
	q("GEO_006", "Geography", 2, "The Great Barrier Reef lies off the coast of Brazil.", false, "It lies off the coast of Queensland, Australia."),
	q("AST_004", "Astronomy", 2, "Mercury is the closest planet to the Sun.", true, "Mercury orbits the Sun at an average of about 58 million km."),
	q("HIS_002", "History", 2, "The Berlin Wall fell in 1989.", true, "The wall opened on 9 November 1989."),
	q("BIO_013", "Biology", 2, "Octopuses have three hearts.", true, "Two pump blood to the gills and one to the body."),
	q("GEO_007", "Geography", 2, "Mount Kilimanjaro is in Kenya.", false, "Kilimanjaro is in Tanzania."),
	q("HIS_003", "History", 2, "The Eiffel Tower was built for the 1889 World's Fair.", true, "It served as the entrance arch for the Exposition Universelle."),
	q("SCI_007", "Science", 2, "Water expands when it freezes.", true, "This is why ice floats on liquid water."),
	q("BIO_014", "Biology", 2, "The human brain uses about 20 percent of the body's oxygen.", true, "The brain is metabolically expensive despite its small mass."),
	q("GEO_008", "Geography", 2, "The Sahara is the largest desert on Earth.", false, "Antarctica is the largest desert; the Sahara is the largest hot desert."),
	q("BIO_015", "Biology", 2, "Photosynthesis releases oxygen as a by-product.", true, "Oxygen is released when water is split during photosynthesis."),
	q("HIS_004", "History", 2, "The Statue of Liberty was a gift from France.", true, "France gifted it to the United States in 1886."),
	q("GEO_009", "Geography", 2, "A nautical mile is longer than a statute mile.", true, "One nautical mile is 1,852 m versus 1,609 m."),
	q("CHE_003", "Chemistry", 2, "Gold is a good conductor of electricity.", true, "Gold's conductivity and corrosion resistance make it useful in electronics."),
	q("HIS_005", "History", 2, "The first Olympic Games were held in Rome.", false, "The ancient Olympics began at Olympia in Greece."),
	q("BIO_016", "Biology", 2, "Coral is an animal, not a plant.", true, "Corals are colonies of tiny animals called polyps."),

	-- -----------------------------------------------------------------
	-- Hard (difficulty 3)
	-- -----------------------------------------------------------------
	q("SCI_008", "Science", 3, "The speed of light in a vacuum is about 299,792 kilometers per second.", true, "This is the defining constant c used in physics."),
	q("MAT_003", "Math", 3, "The Pythagorean theorem applies to every triangle.", false, "It only holds for right-angled triangles."),
	q("BIO_017", "Biology", 3, "The human genome contains roughly 20,000 protein-coding genes.", true, "Estimates cluster around 19,000 to 20,000."),
	q("SCI_009", "Science", 3, "Absolute zero equals -273.15 degrees Celsius.", true, "0 Kelvin is the lowest possible temperature."),
	q("MED_001", "Medicine", 3, "Penicillin was discovered by Alexander Fleming.", true, "Fleming noticed mould killing bacteria in 1928."),
	q("SCI_010", "Science", 3, "The Higgs boson was confirmed at CERN in 2012.", true, "ATLAS and CMS announced the discovery on 4 July 2012."),
	q("GEO_010", "Geography", 3, "The Mariana Trench is deeper than Mount Everest is tall.", true, "Challenger Deep is about 10,935 m deep."),
	q("AST_005", "Astronomy", 3, "Pluto was reclassified as a dwarf planet in 2006.", true, "The IAU redefined planet criteria that year."),
	q("SCI_011", "Science", 3, "Sound waves are transverse waves.", false, "Sound is longitudinal in fluids; only solids support transverse sound."),
	q("HIS_006", "History", 3, "The Western Roman Empire fell in 476 AD.", true, "Odoacer deposed Romulus Augustulus that year."),
	q("BIO_018", "Biology", 3, "Mitochondria contain their own DNA.", true, "Mitochondrial DNA is inherited mainly from the mother."),
	q("HIS_007", "History", 3, "Napoleon was defeated at Waterloo in 1815.", true, "The battle ended his rule on 18 June 1815."),
	q("AST_006", "Astronomy", 3, "Alpha Centauri is the nearest star system to the Sun.", true, "At about 4.37 light-years away."),
	q("SCI_012", "Science", 3, "The Coriolis effect makes toilets flush counterclockwise in the Southern Hemisphere.", false, "Toilet rotation is dominated by fixture design, not the Coriolis effect."),
	q("CHE_004", "Chemistry", 3, "Diamonds are made of carbon.", true, "Diamond is a carbon allotrope with a tetrahedral lattice."),
	q("TEC_001", "Technology", 3, "The Turing test was proposed by Alan Turing in 1950.", true, "It appeared in his paper Computing Machinery and Intelligence."),
	q("BIO_019", "Biology", 3, "Osmosis moves water toward the higher solute concentration.", true, "Water crosses toward lower water potential."),
	q("HIS_008", "History", 3, "The Rosetta Stone was key to deciphering Egyptian hieroglyphs.", true, "It provided parallel scripts including Greek."),
	q("AST_007", "Astronomy", 3, "Helium is the second most abundant element in the universe.", true, "Only hydrogen is more abundant."),
	q("HIS_009", "History", 3, "The Hundred Years' War lasted more than 116 years.", true, "It ran from 1337 to 1453, about 116 years."),
	q("MED_002", "Medicine", 3, "Antibiotics are effective against viruses.", false, "Antibiotics target bacteria, not viruses."),
	q("SCI_013", "Science", 3, "A light-year is a unit of time.", false, "A light-year is a distance: how far light travels in one year."),
	q("AST_008", "Astronomy", 3, "Venus rotates in the opposite direction to most planets.", true, "Venus has retrograde rotation and a very long day."),
	q("CHE_005", "Chemistry", 3, "The pH of a neutral solution at 25 C is 7.", true, "Neutral water has equal hydrogen and hydroxide ion concentrations."),
}

return QuestionBank
