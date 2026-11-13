class_name DriverFacts
extends RefCounted
## Who is driving a stopped car and what is wrong with them (hidden until
## the inspector checks). Odds are first guesses for play, not statistics.
## Names: common Uzbek given names and Khorezm surnames; none of the story's
## characters.

const MEN := ["Jasur", "Bekzod", "Sherzod", "Ulug'bek", "Otabek", "Doniyor", "Farrux", "Sanjar", "Islom", "Behruz",
		"Akmal", "Shavkat", "Murod", "Komil", "Alisher", "Javlon", "Sardorbek", "Quvonchbek", "Ilhom", "Nodir"]
const WOMEN := ["Dilnoza", "Gulnora", "Madina", "Shahnoza", "Zarina", "Feruza", "Nodira", "Malika", "Sevinch",
		"Mohinur"]
const SURNAMES := ["Matyoqubov", "Otajonov", "Bobojonov", "Sapayev", "Masharipov", "Atajanov", "Yoqubov",
		"Allaberganov", "Ro'zmetov", "Qurbonov", "Ismoilov", "Saidov", "Aliyev", "Abdullayev", "Normatov",
		"Sultonov", "Hasanov", "Jumaniyozov", "Xudoyberganov", "Bekchanov"]

## Charges the protocol can carry: id -> [severity class (Profile.REWARD), text key].
const CHARGES := {
	"speed": ["light", "charge.speed"],
	# Seen on the road (PatrolDirector: the inspector's Qayd or a camera).
	# Severity by docs/04 section 4: red light medium, overtaking over the
	# solid line / onto the oncoming side heavy.
	"red": ["medium", "charge.red"],
	"overtake": ["heavy", "charge.overtake"],
	"belt": ["light", "charge.belt"],
	"insurance": ["light", "charge.insurance"],
	"tint": ["light", "charge.tint"],
	"registration": ["medium", "charge.registration"],
	"license": ["medium", "charge.license"],
	"drunk": ["heavy", "charge.drunk"],
	"wanted": ["heavy", "charge.wanted"],
}


## Penalty points (E-jarimaball) for a protocol written by an inspector:
## Cabinet of Ministers resolution No. 296 of 6 May 2025, annex 2 (in force
## 1 June 2025), as tabulated on the AvtoSmart site
## (variant-vision-quiz-main/src/lib/jarimaBallari.ts). Only charges in that
## table carry points; camera fines carry none (resolution, section 1).
## Speeding by how much over: [upper bound km/h, article, points].
const SPEED_POINTS := [[20, "128³-m. 1-q.", 0.5], [40, "128³-m. 2-q.", 1.0], [60, "128³-m. 3-q.", 1.5],
		[9999, "128³-m. 4-q.", 2.0]]
## red: "Svetoforning taqiqlovchi signaliga ... qaramay o'tib ketish"
## (jarimaBallari.ts line 196); overtake: "Quvib o'tish qoidalarini buzish"
## (line 214; the same table's 128⁵-m. 2-q., line 205, "qarama-qarshi
## harakat uchun mo'ljallangan tomonga chiqish", 1 point too, may be the
## article a court picks for the crossing - not settled by the sources).
## Fine amounts (BHM): not in the user's sources - "tekshirilmagan", none
## shown (rule 7).
const POINTS := {"tint": ["126-m. 1-q.", 0.5], "red": ["128⁴-m. 2-q.", 1.0], "overtake": ["128⁹-m.", 1.0]}
const POINTS_WARN := 8.0 # an SMS warning
const POINTS_COURT := 12.0 # over this in a year: to court, licence at stake


## [article, points] of a charge ("" and 0 where the table has none).
static func points_for(charge: String, over_kmh := 0) -> Array:
	if charge == "speed":
		for row in SPEED_POINTS:
			if over_kmh <= int(row[0]):
				return [row[1], row[2]]
	if POINTS.has(charge):
		return POINTS[charge]
	return ["", 0.0]


## The licence category a vehicle needs, by TrafficSystem.MODELS kind (the
## documents show it). Bus D, lorry and tow truck C, tractor its own
## tractor licence ("TR"), anything else B. Not checked against an official
## source: the user's sources (videodarslar/manbalar) carry no category
## table - "tekshirilmagan" (rule 7); the mapping is from the task brief.
const CATEGORY := {"avtobus": "D", "yuk_mashinasi": "C", "evakuator": "C", "traktor": "TR"}


static func category_for(kind: String) -> String:
	return str(CATEGORY.get(kind, "B"))


static func roll(rng: RandomNumberGenerator, night: bool) -> Dictionary:
	var woman := rng.randf() < 0.14
	var first: String = (WOMEN if woman else MEN)[rng.randi() % (WOMEN if woman else MEN).size()]
	var last: String = SURNAMES[rng.randi() % SURNAMES.size()]
	if woman:
		last += "a"
	var year := 2026 - rng.randi_range(19, 68)
	return {
		"name": "%s %s" % [first, last],
		"woman": woman,
		"born": year,
		"license_ok": rng.randf() > 0.07,
		"category": "B", # TrafficSystem.request_stop sets it by the vehicle
		"license_until": "%02d.%d" % [rng.randi_range(1, 12), rng.randi_range(2021, 2025)],
		"insurance_ok": rng.randf() > 0.1,
		"registration_ok": rng.randf() > 0.03,
		"drunk": rng.randf() < (0.14 if night else 0.05),
		"wanted": rng.randf() < 0.02,
		"belt_off": rng.randf() < 0.12,
		"tint": rng.randf() < 0.08,
		"unpaid": rng.randi_range(0, 4) if rng.randf() < 0.2 else 0,
		"bribe": rng.randf() < 0.35,
		# Points already on record this year (most drivers have none).
		"points": 0.0 if rng.randf() < 0.65 else snappedf(rng.randf_range(0.5, 11.5), 0.5),
	}


## How much the driver has to hide: the chance to run from the stop rises.
static func guilt(f: Dictionary) -> float:
	var g := 0.0
	if f.get("drunk", false):
		g += 0.25
	if f.get("wanted", false):
		g += 0.5
	if not f.get("license_ok", true):
		g += 0.12
	return g
