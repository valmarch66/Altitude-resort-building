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


static func _signed(v: int) -> String:
	if v == 0:
		return "0 €"
	return ("+" if v > 0 else "-") + Catalog.money(absi(v))


static func _close(hud: Hud, v: VBoxContainer) -> void:
	v.add_child(Kit.button("Fermer", "Primary", func() -> void: hud.close_modal()))


## Fiche « Commune » : rang et conditions du suivant, chiffres de la ville, budget de la commune, couverture des
## services, demande, chantiers. Défile si elle dépasse l'écran.
static func show_city(hud: Hud, g: Game) -> void:
	var c: City = g.city
	if c == null:
		return
	var outer: VBoxContainer = Kit.vbox(8)
	_title(outer, g.city_name(), "%s · %s" % [c.tier_name(), g.date_label()])
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, clampf(hud.size.y - 250.0, 320.0, 620.0))
	outer.add_child(scroll)
	var v: VBoxContainer = Kit.vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	# Rangs, du hameau à la station.
	var steps: HBoxContainer = Kit.hbox(4)
	for i: int in City.TIERS.size():
		var done: bool = i <= c.tier
		var chip: PanelContainer = Kit.chip(String(City.TIERS[i]["name"]), Kit.INK if done else Kit.CREAM_DEEP, Kit.BRASS_LIGHT if done else Kit.SLATE_SOFT)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		steps.add_child(chip)
	v.add_child(steps)
	var nxt: int = c.next_tier_pop()
	if nxt > 0:
		var nname: String = String(City.TIERS[c.tier + 1]["name"])
		v.add_child(Kit.label("Pour devenir %s :" % ("une " + nname.to_lower() if nname == "Commune" or nname == "Station" else "un " + nname.to_lower()), "H2"))
		v.add_child(Kit.progress(float(c.pop) / float(nxt), Kit.GOLD))
		v.add_child(Kit.kv("Habitants", "%d / %d" % [c.pop, nxt], Kit.GREEN if c.pop >= nxt else Kit.SLATE))
		for id: Variant in (City.TIERS[c.tier + 1]["need"] as Array):
			var it: Dictionary = City.item(String(id))
			var have: bool = c.has_civic(String(id))
			var doing: bool = not have and c.has_civic(String(id), false)
			v.add_child(Kit.kv(String(it["name"]), "ouverte" if have else ("en chantier" if doing else "à construire"),
				Kit.GREEN if have else (Kit.GOLD if doing else Kit.RED)))
	else:
		v.add_child(Kit.label("Rang le plus haut atteint : une vraie station, connue dans toute la vallée.", "Small", true))
	v.add_child(Kit.stats_row([["Habitants", str(c.pop)], ["Touristes", str(c.tourists)], ["Emplois", str(c.jobs)]]))
	v.add_child(Kit.stats_row([["Lits", str(c.beds)], ["Commerces", str(c.shops)], ["Navettes", str(c.lines.size())]]))
	# Budget de la commune (le dernier mois, ou une estimation).
	var bud: Dictionary = c.budget if not c.budget.is_empty() else c.month_budget(g)
	v.add_child(Kit.section("Budget de la commune" + ("" if not c.budget.is_empty() else " (estimation)")))
	var card: PanelContainer = Kit.card()
	var cv: VBoxContainer = Kit.vbox(4)
	card.add_child(cv)
	var share: float = float(bud["share"])
	cv.add_child(Kit.kv("Taxe foncière reversée (%s)" % Catalog.pct(share), _signed(int(bud["tax"])), Kit.GREEN))
	cv.add_child(Kit.kv("Subventions", _signed(int(bud["sub"])), Kit.GREEN))
	cv.add_child(Kit.kv("Tickets de navette", _signed(int(bud["fares"])), Kit.GREEN))
	cv.add_child(Kit.kv("Entretien des équipements", _signed(-int(bud["upkeep"])), Kit.RED))
	cv.add_child(Kit.kv("Exploitation des navettes", _signed(-int(bud["lines"])), Kit.RED))
	cv.add_child(Kit.rule())
	var net: int = int(bud["net"])
	cv.add_child(Kit.kv("Solde du mois pour vous", ("+" if net >= 0 else "") + Catalog.money(net), Kit.GREEN if net >= 0 else Kit.RED, true))
	v.add_child(card)
	if share == 0.0:
		v.add_child(Kit.label("Sans mairie, la commune ne vous reverse rien. Chaque équipement ouvert augmente votre part (35 % au plus).", "Caption", true))
	# Couverture des services.
	v.add_child(Kit.section("Services publics"))
	for it2: Dictionary in City.CIVIC:
		var id2: String = String(it2["id"])
		var row: VBoxContainer = Kit.vbox(2)
		if c.has_civic(id2):
			var cov: float = c.coverage(g, id2)
			row.add_child(Kit.kv(String(it2["name"]), "couvre %s des maisons" % Catalog.pct(cov) if float(it2["radius"]) > 0.0 else "toute la ville", Kit.GREEN))
			if float(it2["radius"]) > 0.0:
				row.add_child(Kit.progress(cov, Kit.GREEN))
		elif c.has_civic(id2, false):
			row.add_child(Kit.kv(String(it2["name"]), "en chantier", Kit.GOLD))
		else:
			row.add_child(Kit.kv(String(it2["name"]), "absent", Kit.SLATE_SOFT))
			row.add_child(Kit.label(String(it2["effect"]), "Caption", true))
		v.add_child(row)
	if c.saturated():
		v.add_child(Kit.label("La ville sature : sans déchetterie, plus personne ne veut s'installer.", "Small", true))
	v.add_child(Kit.section("Demande"))
	for d: Array in [["Logements", c.demand_res], ["Commerces", c.demand_com], ["Hébergements touristiques", c.demand_tour]]:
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
	_close(hud, outer)
	hud.show_modal(outer)


static func _advice(c: City) -> String:
	if not c.has_civic("mairie", false):
		return "Conseil : bâtissez la mairie (Bâtir, Services). Elle ouvre le rang Village, les permis des résidences et votre part de la taxe foncière."
	if c.saturated() and not c.has_civic("dechets", false):
		return "Conseil : la ville sature. Une déchetterie, un peu à l'écart, relance l'envie de s'installer."
	var miss: Array[String] = c.missing_for(c.tier + 1)
	if not miss.is_empty() and c.pop >= c.next_tier_pop() * 0.7:
		return "Conseil : pour le rang suivant, il vous manque : %s." % ", ".join(PackedStringArray(miss)).to_lower()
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
