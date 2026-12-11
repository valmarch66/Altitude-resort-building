class_name DailyMissions
extends RefCounted
## Missions du jour et succès (étape 13, lot U) : simulation pure.
##
## Chaque jour, trois missions tirées (déterministe, selon le jour) parmi celles possibles dans la
## station (un héliport pour l'héliski, un stade pour la course…). Une mission remplie paie sa
## récompense tout de suite. Les succès sont des paliers de carrière (premiers secours, courses,
## stations à l'étranger…) payés une seule fois.
## Les « faits » (Dictionary) sont fournis par l'appelant : compteurs du jour et cumuls.

const PER_DAY: int = 3
## fact : clé du fait lu ; target : objectif (« scale » : multiplié par la taille de la station) ;
## needs : fait booléen requis pour proposer la mission.
const POOL: Array[Dictionary] = [
	{"id": "visitors", "title": "Accueillir %s visiteurs", "fact": "visitors_today", "target": 60, "scale": true, "reward": 1500},
	{"id": "income", "title": "Encaisser %s € dans la journée", "fact": "income_today", "target": 4000, "scale": true, "reward": 2000},
	{"id": "hand_groom", "title": "Damer une piste au volant", "fact": "hand_grooms_today", "target": 1, "reward": 1500},
	{"id": "groom_star", "title": "Damer une piste à 3 étoiles", "fact": "groom_stars_today", "target": 3, "reward": 2500},
	{"id": "rescue", "title": "Secourir un skieur blessé", "fact": "rescues_today", "target": 1, "reward": 1500},
	{"id": "heliski", "title": "Vendre deux sorties héliski", "fact": "heliski_today", "target": 2, "reward": 2000, "needs": "has_pad"},
	{"id": "race", "title": "Organiser une course au stade", "fact": "races_today", "target": 1, "reward": 2500, "needs": "has_stadium"},
	{"id": "satisfaction", "title": "Atteindre %s %% de satisfaction", "fact": "satisfaction", "target": 70, "reward": 1500},
	{"id": "build", "title": "Construire une piste ou une remontée", "fact": "built_today", "target": 1, "reward": 1000},
	# Étape 14 (lot W) : enseignes (proposées seulement si le joueur en a une : tirages inchangés sinon).
	{"id": "chain_open", "title": "Ouvrir un établissement d'enseigne", "fact": "chain_opened_today", "target": 1, "reward": 2000, "needs": "has_brand"},
	{"id": "chain_upgrade", "title": "Améliorer une de tes enseignes", "fact": "chain_upgraded_today", "target": 1, "reward": 1500, "needs": "has_brand"},
]
const ACHIEVEMENTS: Array[Dictionary] = [
	{"id": "first_rescue", "title": "Ange gardien", "text": "Premier secours en hélicoptère", "fact": "rescues", "target": 1, "reward": 3000},
	{"id": "rescues_10", "title": "Secours d'élite", "text": "10 blessés secourus", "fact": "rescues", "target": 10, "reward": 12000},
	{"id": "driver", "title": "Pilote de nuit", "text": "Damer une piste au volant", "fact": "hand_grooms", "target": 1, "reward": 2500},
	{"id": "driver_ace", "title": "As du damage", "text": "Une piste damée à 3 étoiles", "fact": "best_groom_stars", "target": 3, "reward": 6000},
	{"id": "heliski_5", "title": "Poudreuse héliportée", "text": "5 sorties héliski", "fact": "heliski", "target": 5, "reward": 8000},
	{"id": "races_3", "title": "Organisateur", "text": "3 courses au stade", "fact": "races", "target": 3, "reward": 7000},
	{"id": "missions_10", "title": "Assidu", "text": "10 missions du jour remplies", "fact": "missions_done", "target": 10, "reward": 10000},
	{"id": "visitors_400", "title": "Station courue", "text": "400 visiteurs en une journée", "fact": "best_visitors", "target": 400, "reward": 9000},
	{"id": "days_30", "title": "Une saison entière", "text": "30 journées jouées", "fact": "days", "target": 30, "reward": 15000},
	{"id": "chain_3", "title": "Franchise", "text": "3 établissements d'enseigne ouverts", "fact": "chain_outlets", "target": 3, "reward": 12000},
	{"id": "world", "title": "Ambassadeur", "text": "Ouvrir une station dans un autre massif", "fact": "world_sites", "target": 1, "reward": 25000},
]

var day: int = -1
var today: Array[Dictionary] = []       ## {"id", "title", "fact", "target", "reward", "done"}
var achieved: Array[String] = []
var missions_done: int = 0


## Tire les missions du jour `d` (sans effet si déjà tirées). size : taille de la station (≥ 1).
func roll(d: int, size: float, facts: Dictionary) -> void:
	if d == day and not today.is_empty():
		return
	day = d
	today.clear()
	var pool: Array[Dictionary] = []
	for m: Dictionary in POOL:
		var need: String = String(m.get("needs", ""))
		if need == "" or bool(facts.get(need, false)):
			pool.append(m)
	var r: SimRng = SimRng.new(SimRng.hash2(d, 1313, 77))
	while today.size() < PER_DAY and not pool.is_empty():
		var m: Dictionary = pool.pop_at(r.range_int(0, pool.size() - 1))
		var target: int = int(m["target"])
		if bool(m.get("scale", false)):
			target = int(snappedf(float(target) * clampf(size, 1.0, 12.0), 10.0))
		var title: String = String(m["title"])
		if title.contains("%s"):
			title = title % _thousands(target)
		today.append({"id": m["id"], "title": title, "fact": m["fact"], "target": target,
			"reward": int(m["reward"]) + (int(m["reward"]) * int(size) / 4), "done": false})


## Évalue missions et succès. Renvoie les nouvelles réussites [{"kind": "mission"|"achievement", "title", "reward"}].
func evaluate(facts: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in today:
		if not bool(m["done"]) and float(facts.get(String(m["fact"]), 0)) >= float(m["target"]):
			m["done"] = true
			missions_done += 1
			out.append({"kind": "mission", "title": m["title"], "reward": int(m["reward"])})
	var f2: Dictionary = facts.duplicate()
	f2["missions_done"] = missions_done
	for a: Dictionary in ACHIEVEMENTS:
		if achieved.has(String(a["id"])):
			continue
		if float(f2.get(String(a["fact"]), 0)) >= float(a["target"]):
			achieved.append(String(a["id"]))
			out.append({"kind": "achievement", "title": a["title"], "reward": int(a["reward"])})
	return out


## Avancement d'une mission (0..1).
static func progress(m: Dictionary, facts: Dictionary) -> float:
	if bool(m.get("done", false)):
		return 1.0
	return clampf(float(facts.get(String(m["fact"]), 0)) / maxf(1.0, float(m["target"])), 0.0, 1.0)


func done_count() -> int:
	var n: int = 0
	for m: Dictionary in today:
		if bool(m["done"]):
			n += 1
	return n


static func _thousands(v: int) -> String:
	var s: String = str(absi(v))
	var out: String = ""
	while s.length() > 3:
		out = " " + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out


func to_dict() -> Dictionary:
	return {"day": day, "today": today.duplicate(true), "achieved": achieved.duplicate(), "done": missions_done}


func load_dict(d: Dictionary) -> void:
	day = int(d.get("day", -1))
	today.clear()
	var t: Variant = d.get("today", [])
	if t is Array:
		for m: Variant in (t as Array):
			if m is Dictionary and (m as Dictionary).has("fact") and (m as Dictionary).has("target"):
				var md: Dictionary = (m as Dictionary).duplicate()
				md["target"] = int(md["target"])
				md["reward"] = int(md.get("reward", 0))
				md["done"] = bool(md.get("done", false))
				today.append(md)
	achieved.clear()
	var a: Variant = d.get("achieved", [])
	if a is Array:
		for id: Variant in (a as Array):
			achieved.append(String(id))
	missions_done = maxi(0, int(d.get("done", 0)))
