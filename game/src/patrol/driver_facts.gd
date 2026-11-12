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
	"belt": ["light", "charge.belt"],
	"insurance": ["light", "charge.insurance"],
	"tint": ["light", "charge.tint"],
	"registration": ["medium", "charge.registration"],
	"license": ["medium", "charge.license"],
	"drunk": ["heavy", "charge.drunk"],
	"wanted": ["heavy", "charge.wanted"],
}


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
		"license_until": "%02d.%d" % [rng.randi_range(1, 12), rng.randi_range(2021, 2025)],
		"insurance_ok": rng.randf() > 0.1,
		"registration_ok": rng.randf() > 0.03,
		"drunk": rng.randf() < (0.14 if night else 0.05),
		"wanted": rng.randf() < 0.02,
		"belt_off": rng.randf() < 0.12,
		"tint": rng.randf() < 0.08,
		"unpaid": rng.randi_range(0, 4) if rng.randf() < 0.2 else 0,
		"bribe": rng.randf() < 0.35,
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
