class_name ChainBrand
extends RefCounted
## Enseigne du joueur (étape 14, lot W) : salon de thé après-ski ou restaurant. Simulation pure.
## Le nom est choisi dans une liste générée (ChainNetwork.name_choices), la couleur dans ChainNetwork.COLORS,
## le standing (0 bistrot, 1 brasserie, 2 gastronomique) fixe prix, fréquentation et coûts.
## La réputation (0..100) monte avec la qualité (standing, améliorations) et le nombre d'établissements ;
## les améliorations s'achètent une fois et valent pour tous les établissements.

const TEA: String = "tea"
const RESTO: String = "resto"
const FAMILIES: Array[String] = [TEA, RESTO]
const START_REPUTATION: float = 30.0

var id: int = 0
var family: String = TEA
var name: String = ""
var color: int = 0
var standing: int = 0
var reputation: float = START_REPUTATION
var upgrades: Array[String] = []
var founded_day: int = 0


static func family_label(f: String) -> String:
	return "Salon de thé" if f == TEA else "Restaurant"


func has_upgrade(up: String) -> bool:
	return upgrades.has(up)


func to_dict() -> Dictionary:
	return {"id": id, "family": family, "name": name, "color": color, "standing": standing,
		"reputation": snappedf(reputation, 0.01), "upgrades": upgrades.duplicate(), "founded_day": founded_day}


## Lecture tolérante : champ absent ou invalide = valeur par défaut. null si l'enseigne est inutilisable.
static func from_dict(d: Dictionary) -> ChainBrand:
	var b: ChainBrand = ChainBrand.new()
	b.id = int(d.get("id", 0))
	b.family = String(d.get("family", TEA))
	if b.id <= 0 or not FAMILIES.has(b.family):
		return null
	b.name = String(d.get("name", "")).left(32)
	if b.name == "":
		b.name = family_label(b.family)
	b.color = int(d.get("color", 0))
	b.standing = clampi(int(d.get("standing", 0)), 0, 2)
	b.reputation = clampf(float(d.get("reputation", START_REPUTATION)), 0.0, 100.0)
	var ups: Variant = d.get("upgrades", [])
	if ups is Array:
		for u: Variant in (ups as Array):
			if not b.upgrades.has(String(u)):
				b.upgrades.append(String(u))
	b.founded_day = int(d.get("founded_day", 0))
	return b
