class_name PagesCity
extends RefCounted
## Fiches du mode « Hameau » (fenêtres) : la ville (rang, habitants, demande, chantiers) et un chantier en cours.


static func _title(v: VBoxContainer, text: String, sub: String) -> void:
	var t: Label = Kit.label(text, "Title")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if sub != "":
		var s: Label = Kit.label(sub, "Caption")
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(s)


static func _demand_word(v: float) -> String:
	if v > 0.5:
		return "très forte"
	if v > 0.15:
		return "forte"
	if v > -0.15:
		return "équilibrée"
	return "faible"


static func _close(hud: Hud, v: VBoxContainer) -> void:
	v.add_child(Kit.button("Fermer", "Primary", func() -> void: hud.close_modal()))


## Fiche de la ville : rang et progression, population, demande, chantiers.
static func show_city(hud: Hud, g: Game) -> void:
	var c: City = g.city
	if c == null:
		return
	var v: VBoxContainer = Kit.vbox(8)
	_title(v, g.city_name(), "%s · %s" % [c.tier_name(), g.date_label()])
	# Les rangs de la ville, du hameau à la commune.
	var steps: HBoxContainer = Kit.hbox(4)
	for i: int in City.TIERS.size():
		var done: bool = i <= c.tier
		var chip: PanelContainer = Kit.chip(String(City.TIERS[i]["name"]), Kit.INK if done else Kit.CREAM_DEEP, Kit.BRASS_LIGHT if done else Kit.SLATE_SOFT)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		steps.add_child(chip)
	v.add_child(steps)
	var nxt: int = c.next_tier_pop()
	if nxt > 0:
		v.add_child(Kit.progress(float(c.pop) / float(nxt), Kit.GOLD))
		v.add_child(Kit.label("%d habitants sur %d pour devenir un %s." % [c.pop, nxt, String(City.TIERS[c.tier + 1]["name"]).to_lower()], "Small", true))
	else:
		v.add_child(Kit.label("Rang le plus haut atteint : la commune compte dans la vallée.", "Small", true))
	var card: PanelContainer = Kit.card()
	var cv: VBoxContainer = Kit.vbox(4)
	card.add_child(cv)
	cv.add_child(Kit.kv("Habitants", str(c.pop), Kit.INK, true))
	cv.add_child(Kit.kv("Touristes en ce moment", str(c.tourists)))
	cv.add_child(Kit.kv("Lits touristiques", str(c.beds)))
	cv.add_child(Kit.kv("Emplois", str(c.jobs)))
	cv.add_child(Kit.kv("Commerces", str(c.shops)))
	v.add_child(card)
	v.add_child(Kit.section("Demande"))
	for d: Array in [["Logements (zones résidentielles)", c.demand_res], ["Commerces", c.demand_com], ["Hébergements touristiques", c.demand_tour]]:
		var val: float = float(d[1])
		v.add_child(Kit.kv(String(d[0]), _demand_word(val), Kit.GREEN if val > 0.15 else (Kit.SLATE if val > -0.15 else Kit.RED)))
	var mine: int = 0
	var npc: int = 0
	for key: Variant in c.sites:
		if int((c.sites[key] as Dictionary)["owner"]) == City.PLAYER:
			mine += 1
		else:
			npc += 1
	v.add_child(Kit.section("Chantiers"))
	v.add_child(Kit.kv("Les vôtres", str(mine)))
	v.add_child(Kit.kv("Promoteurs du coin", "%d en cours · %d livrés" % [npc, c.built_npc]))
	v.add_child(Kit.label(_advice(c), "Small", true))
	_close(hud, v)
	hud.show_modal(v)


static func _advice(c: City) -> String:
	if c.demand_res > 0.15:
		return "Conseil : zonez des parcelles en résidentiel le long des routes, les promoteurs suivront. Vos chalets se loueront vite."
	if c.demand_tour > 0.15:
		return "Conseil : la clientèle de ski manque de lits. Une résidence ou un hôtel près du téléski se remplira."
	if c.demand_com > 0.15:
		return "Conseil : les habitants réclament des commerces. Zonez en commerce ou bâtissez des boutiques."
	return "Conseil : tracez de nouvelles rues et une place publique pour relancer l'envie de s'installer."


## Fiche d'un chantier de la ville (le vôtre ou celui d'un promoteur).
static func show_site(hud: Hud, g: Game, bid: int) -> void:
	var c: City = g.city
	var s: Dictionary = c.site_of(bid)
	var b: Building = g.building(bid)
	if s.is_empty() or b == null:
		return
	var it: Dictionary = City.item(String(s["item"]))
	var mine: bool = int(s["owner"]) == City.PLAYER
	var v: VBoxContainer = Kit.vbox(8)
	_title(v, "Chantier · %s" % String(it["name"]), "Votre chantier" if mine else "Promoteur du coin")
	v.add_child(Kit.progress(b.progress(), Kit.GOLD))
	v.add_child(Kit.kv("Livraison", "dans " + Catalog.days(maxi(0, b.days_left))))
	v.add_child(Kit.label(String(it["blurb"]), "Small", true))
	if mine:
		var cost: int = int(s["cost"])
		var down: int = int(s["down"])
		v.add_child(Kit.kv("Coût du chantier", Catalog.money(cost)))
		v.add_child(Kit.kv("Apport payé", Catalog.money(down)))
		v.add_child(Kit.kv("Prêt à la livraison", "%s sur 20 ans à %s" % [Catalog.money(cost - down), Catalog.pct(g.loan_rate(20) / 100.0, 2)]))
		v.add_child(Kit.label("À la livraison, les lots apparaissent dans « Mes biens » : location, travaux et revente comme d'habitude.", "Caption", true))
	_close(hud, v)
	hud.show_modal(v)
