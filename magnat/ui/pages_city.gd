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
	if int(bud.get("credit", 0)) > 0:
		cv.add_child(Kit.kv("Emprunts d'équipement", _signed(-int(bud["credit"])), Kit.RED))
	cv.add_child(Kit.rule())
	var net: int = int(bud["net"])
	cv.add_child(Kit.kv("Solde du mois pour vous", ("+" if net >= 0 else "") + Catalog.money(net), Kit.GREEN if net >= 0 else Kit.RED, true))
	v.add_child(card)
	v.add_child(Kit.stats_row([["Caisse de la commune", Kit.short_money(int(c.treasury))], ["Reste à rembourser", Kit.short_money(c.credit_debt())]]))
	v.add_child(Kit.label("La commune paie 30 % de chaque équipement tant que sa caisse le permet. Elle se remplit avec les habitants, les touristes et les taxes.", "Caption", true))
	if share == 0.0:
		v.add_child(Kit.label("Sans mairie, la commune ne vous reverse rien. Chaque équipement ouvert augmente votre part (35 % au plus).", "Caption", true))
	# Couverture des services.
	v.add_child(Kit.section("Services publics"))
	for it2: Dictionary in City.CIVIC:
		var id2: String = String(it2["id"])
		var row: VBoxContainer = Kit.vbox(2)
		if c.has_civic(id2):
			var cov: float = c.coverage(g, id2)
			row.add_child(Kit.kv(String(it2["name"]), "couvre %s des maisons" % Catalog.pct(cov) if float(it2.get("radius", 0.0)) > 0.0 else "toute la ville", Kit.GREEN))
			if float(it2.get("radius", 0.0)) > 0.0:
				row.add_child(Kit.progress(cov, Kit.GREEN))
		elif c.has_civic(id2, false):
			row.add_child(Kit.kv(String(it2["name"]), "en chantier", Kit.GOLD))
		else:
			row.add_child(Kit.kv(String(it2["name"]), "absent", Kit.SLATE_SOFT))
			row.add_child(Kit.label(String(it2["effect"]), "Caption", true))
		v.add_child(row)
	if c.saturated():
		v.add_child(Kit.label("La ville sature : sans déchetterie, plus personne ne veut s'installer.", "Small", true))
	v.add_child(Kit.section("Ce que cherchent les gens"))
	for d: Array in [["Logements", c.demand_res], ["Commerces", c.demand_com], ["Lits pour les touristes", c.demand_tour]]:
		var val: float = float(d[1])
		v.add_child(Kit.kv(String(d[0]), _demand_word(val), Kit.GREEN if val > 0.15 else (Kit.SLATE if val > -0.15 else Kit.RED)))
	v.add_child(Kit.button("Voir les habitants", "Ghost", func() -> void: show_people(hud, g)))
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
	var adv: Array[Dictionary] = c.people.advice(c)
	if not adv.is_empty() and float(adv[0]["sev"]) >= 2.0:
		return "Conseil : " + String(adv[0]["text"])
	if c.demand_res > 0.15:
		return "Conseil : zonez des parcelles en résidentiel le long des routes, les promoteurs suivront. Vos chalets se loueront vite."
	if c.demand_tour > 0.15:
		return "Conseil : la clientèle de ski manque de lits. Une résidence ou un hôtel près du télésiège se remplira."
	if c.demand_com > 0.15:
		return "Conseil : les habitants réclament des commerces. Zonez en commerce ou bâtissez des boutiques."
	return "Conseil : tracez de nouvelles rues et une place publique pour relancer l'envie de s'installer."


## Couleur d'une satisfaction (0-1).
static func mood_color(x: float) -> Color:
	if x >= 0.6:
		return Kit.GREEN
	if x >= 0.45:
		return Kit.GOLD
	return Kit.RED


static func _tension_word(t: float) -> String:
	if t > 0.5:
		return "introuvables"
	if t > 0.15:
		return "recherchés"
	if t > -0.15:
		return "équilibre"
	return "trop de vides"


## Fiche « Habitants » : qui vit ici, ce qui leur manque (conseils concrets d'abord), logements par standing,
## emplois et saison. Défile si elle dépasse l'écran.
static func show_people(hud: Hud, g: Game) -> void:
	var c: City = g.city
	if c == null:
		return
	var pp: Population = c.people
	pp.evaluate(c, g)
	var outer: VBoxContainer = Kit.vbox(8)
	_title(outer, "Habitants", "%s · %s · %s" % [g.city_name(), c.tier_name(), g.season_label()])
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, clampf(hud.size.y - 250.0, 320.0, 620.0))
	outer.add_child(scroll)
	var v: VBoxContainer = Kit.vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	var ms: float = pp.resident_sat()
	var work: Array = ["Postes libres", str(int(pp.vacant_jobs)), Kit.GOLD] if pp.vacant_jobs >= 1.0 else (["Chômeurs", str(int(pp.unemployed)), Kit.RED] if pp.unemployed >= 1.0 else ["Emploi", "plein", Kit.GREEN])
	v.add_child(Kit.stats_row([["Habitants", str(c.pop)], ["Humeur", "%d %%" % int(ms * 100.0), mood_color(ms)], work]))
	v.add_child(Kit.stats_row([["Touristes", str(c.tourists)], ["Saisonniers", str(int(round(pp.get_count("saisonniers"))))],
		["Secondaires", str(int(round(pp.get_count("secondaires"))))]]))
	# Ce qui manque : trois conseils concrets au plus.
	v.add_child(Kit.section("Ce qui manque"))
	var adv: Array[Dictionary] = pp.advice(c)
	if adv.is_empty():
		v.add_child(Kit.label("Rien d'urgent : les habitants sont bien logés et trouvent ce qu'il leur faut. Une place ou un parc les rendra encore plus heureux.", "Small", true))
	for i: int in mini(3, adv.size()):
		var card: PanelContainer = Kit.card()
		var sb: StyleBoxFlat = Kit.flat(Kit.PAPER, 10, Kit.RED if float(adv[i]["sev"]) >= 2.5 else Kit.GOLD, 0, 10.0)
		sb.border_width_left = 6
		sb.border_color = Kit.RED if float(adv[i]["sev"]) >= 2.5 else Kit.GOLD
		card.add_theme_stylebox_override("panel", sb)
		var cv: VBoxContainer = Kit.vbox(2)
		card.add_child(cv)
		cv.add_child(Kit.label(Population.need_name(String(adv[i]["need"])).to_upper(), "Brass"))
		cv.add_child(Kit.label(String(adv[i]["text"]), "Small", true))
		v.add_child(card)
	# Profils : effectif, humeur, besoin le moins couvert.
	v.add_child(Kit.section("Qui vit ici"))
	for p: Dictionary in Population.PROFILES:
		var id: String = String(p["id"])
		var n: int = int(round(pp.get_count(id)))
		var want: int = int(round(float(pp.want.get(id, 0.0))))
		if n == 0 and want == 0:
			continue
		var s: float = float(pp.sat.get(id, 0.5))
		var row: VBoxContainer = Kit.vbox(2)
		var head: HBoxContainer = Kit.hbox(6)
		var nl: Label = Kit.label(String(p["name"]), "H2")
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(nl)
		head.add_child(Kit.chip("%d · %s" % [n, Population.mood_word(s)], mood_color(s)))
		row.add_child(head)
		row.add_child(Kit.progress(s, mood_color(s)))
		var line: String = String(p["blurb"])
		var w: String = String(pp.worst.get(id, ""))
		if w != "":
			line += " Il leur manque surtout : %s." % Population.need_name(w).to_lower()
		var miss: int = pp.unhoused(id)
		if miss >= 3 and String(p["home"]) == "res":
			line += (" %d cherchent encore à acheter." if id == "secondaires" else " %d cherchent encore un logement.") % miss
		row.add_child(Kit.label(line, "Caption", true))
		row.add_child(Kit.label("Budget : " + String(p["budget"]), "Caption"))
		v.add_child(row)
	# Logements par standing : demande, vacance, loyers.
	v.add_child(Kit.section("Logements à l'année"))
	for t: int in 3:
		var tn: float = pp.tier_tension(t)
		var col: Color = Kit.RED if tn > 0.5 else (Kit.GOLD if tn > 0.15 else (Kit.SLATE if tn > -0.15 else Kit.SKY))
		var trend: String = "loyers en hausse" if tn > 0.15 else ("loyers en baisse" if tn < -0.15 else "loyers stables")
		v.add_child(Kit.kv(Population.TIER_SHORT[t], "%s · %s" % [_tension_word(tn), trend], col))
		v.add_child(Kit.label("%d places pour %d demandes, %d %% vides" % [int(pp.res_supply[t]), int(pp.res_demand[t]), int(pp.tier_vacancy(t) * 100.0)], "Caption"))
	v.add_child(Kit.section("Emplois"))
	v.add_child(Kit.kv("À l'année", str(int(round(pp.jobs_year)))))
	v.add_child(Kit.kv("Saisonniers ce mois-ci", "%d (jusqu'à %d en hiver)" % [int(round(pp.jobs_season)), int(round(pp.jobs_peak))]))
	v.add_child(Kit.kv("Actifs", str(int(round(pp.workers)))))
	v.add_child(Kit.label("Commerces, hôtels, équipements, remontées et chantiers créent des emplois. Sans logement bon marché, les postes restent vides.", "Caption", true))
	v.add_child(Kit.section("Besoins de la ville"))
	for nd: Array in Population.NEEDS:
		var nid: String = String(nd[0])
		if not pp.cover.has(nid):
			continue
		var cv2: float = float(pp.cover[nid])
		var r2: VBoxContainer = Kit.vbox(2)
		r2.add_child(Kit.kv(String(nd[1]), "%d %%" % int(cv2 * 100.0), mood_color(cv2)))
		r2.add_child(Kit.progress(cv2, mood_color(cv2)))
		v.add_child(r2)
	v.add_child(Kit.label("Calques « Satisfaction » et « Demande » : bouton rond en bas à droite de la carte.", "Caption", true))
	_close(hud, outer)
	hud.show_modal(outer)


## Fiche d'un chantier de la ville (le vôtre ou celui d'un promoteur).
static func show_site(hud: Hud, g: Game, bid: int) -> void:
	var c: City = g.city
	var s: Dictionary = c.site_of(bid)
	var b: Building = g.building(bid)
	if s.is_empty() or b == null:
		return
	if int(s["owner"]) == City.PLAYER and Promo.is_sale(s):
		PagesPromo.show_sale(hud, g, bid)
		return
	var it: Dictionary = Promo.item_for(String(s["item"]), s.get("spec", {}) as Dictionary)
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
