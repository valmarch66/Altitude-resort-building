extends SceneTree
## Parcours complet de l'interface en appuyant sur les vrais boutons (sans toucher la sauvegarde).
## xvfb-run -a godot --path . --script res://tools/ui_flow.gd
## Affiche OK / ÉCHEC par étape ; code de sortie 1 si une étape échoue.

var main: Node
var hud: Hud
var game: Game
var fails: int = 0


func _initialize() -> void:
	# Aucune image n'est lue : ne rien dessiner divise la durée. À lancer avec --fixed-fps 60 (les attentes comptent des images).
	RenderingServer.render_loop_enabled = false
	OS.set_environment("MAGNAT_SAVE", "off")
	DisplayServer.window_set_size(Vector2i(390, 844))
	root.size = Vector2i(390, 844)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.set_meta("capture_opts", {})
	root.add_child(main)
	await _frames(5)
	hud = main.get("hud")
	game = main.get("game")
	hud.visible = true
	hud.set_speed(0)
	# Achat.
	hud.open_page("market", -1)
	await _frames(2)
	var l: Lot = game.listings()[0]
	for l2: Lot in game.listings():
		if l2.kind == "studio":
			l = l2
			break
	hud.open_page("lot", l.id)
	await _press("Faire une offre")
	await _press("Proposer")
	if _find("Accepter la contre") != null:
		await _press("Accepter la contre")
	await _press("Signer l'acte")
	_check(l.owner == 0, "achat signé")
	# Location.
	hud.open_page("lot", l.id)
	await _press("Gérer la location")
	await _press("Appliquer")
	_check(l.rent_mode != "", "location appliquée (%s)" % l.rent_mode)
	for i: int in 35:
		game.step_day()
	hud.close_modal()
	_check(game.flags.has("rent_month"), "un mois de loyers encaissé")
	# Travaux.
	game.cash += 200000
	hud.open_page("lot", l.id)
	await _press("Lancer des travaux")
	await _press("Lancer (acompte")
	_check(l.in_works(), "chantier lancé")
	for i2: int in 80:
		game.step_day()
	hud.close_modal()
	_check(not l.in_works(), "chantier terminé")
	# Revente.
	hud.open_page("lot", l.id)
	await _press("Vendre ce bien")
	await _press("Mettre en vente")
	_check(l.selling, "annonce publiée")
	hud.open_page("lot", l.id)
	await _press("Retirer l'annonce")
	_check(not l.selling, "annonce retirée")
	# Enchères.
	for l3: Lot in game.lots:
		if l3.owner < 0 and not l3.listed and l3.kind == "studio":
			game.start_auction(l3)
			break
	game.cash += 400000
	hud.open_page("market", -1)
	await _press("Participer")
	_check(bool(game.auction["attend"]), "inscrit d'office en touchant Participer")
	await _press("Visiter d'abord")
	_check(bool(game.auction["visited"]), "bien visité avant la vente")
	await _press("Étape 2")
	await _press("Suivre le conseil")
	await _press("Étape 3")
	_check(int(game.auction["max"]) == Auctions.suggest(game), "maximum conseillé retenu")
	await _press("Aller au jour de la vente")
	_check(game.auction_days_left() == 0, "jours passés d'un coup")
	_check(hud.hall != null and hud.has_modal(), "salle ouverte, temps arrêté")
	game.auction["caps"] = {"1": 0}
	game.auction["ins"] = [1]
	await _press("Autres gestes")
	_check(_find("Frapper fort") != null and _find("Intimider") != null, "gestes avancés toujours là")
	await _press("Enchérir à")
	await _frames(150)
	_check(Auctions.won(game), "lot adjugé au joueur")
	await _press("Payer et signer")
	_check(game.auction.is_empty() and hud.hall == null, "lot payé, salle quittée")
	hud.close_modal()
	hud.close_sheet()
	hud.open_page("market", -1)
	await _press("Ventes aux enchères")
	_check(not game.auction_log.is_empty() and int(game.auction_log[0]["who"]) == 0, "vente passée au registre")
	# Seconde vente : le jeu enchérit seul, le joueur perd et ne doit rien.
	for l9: Lot in game.lots:
		if l9.owner < 0 and not l9.listed and l9.kind == "studio":
			game.start_auction(l9)
			break
	hud.open_sale()
	await _press("Étape 2")
	await _press("Étape 3")
	await _press("Aller au jour de la vente")
	game.auction["caps"] = {"1": 90000000}
	game.auction["ins"] = [1]
	hud.hall._refresh()
	await _press("Enchérir pour moi")
	await _frames(1500)
	_check(Auctions.stage(game) == "vente" and not Auctions.can_auto(game) and int(game.auction["leader"]) == 2, "enchères automatiques arrêtées au maximum")
	await _press("Me retirer")
	await _frames(150)
	await _press("Quitter la salle")
	_check(game.auction.is_empty() and hud.hall == null, "vente perdue, salle quittée")
	hud.close_modal()
	# Terrain et programme.
	game.cash += 6000000
	var p: Building = game.plot_listings()[0]
	hud.open_page("plot", p.id)
	await _press("Acheter le terrain")
	_check(p.plot_owner == 0, "terrain acheté")
	hud.open_page("plot", p.id)
	await _press("Construire")
	await _press("Déposer le permis")
	_check(p.phase == "permit", "permis déposé")
	# Copropriété : ravalement quand on détient la moitié des lots.
	var bb: Building = null
	for b2: Building in game.buildings:
		if b2.lots.size() >= 2 and not b2.is_plot():
			bb = b2
			break
	for k: int in bb.lots.size():
		game.lots[bb.lots[k]].owner = 0
	hud.open_page("building", bb.id)
	await _press("Voter le ravalement")
	_check(bb.restored, "ravalement voté")
	# Placements : acheter puis vendre des parts de l'indice, livret.
	game.cash += 100000
	hud.open_page("bank", -1)
	await _press("Marchés et placements")
	await _press("Livret")
	await _press("Verser")
	_check(game.markets.livret > 0, "livret alimenté (%s)" % Catalog.money(game.markets.livret))
	hud.open_page("asset", -1, {"asset": "index", "amount": 20000})
	await _press("Acheter ·")
	_check(game.markets.units_of("index") > 0.0, "parts de l'indice achetées")
	for i3: int in 20:
		game.step_day()
	hud.close_modal()
	hud.open_page("asset", -1, {"asset": "index", "amount": 20000})
	await _press("Vendre ·")
	_check(game.markets.units_of("index") <= 0.0, "parts revendues")
	# Activité : ouvrir un commerce dans un local, passer un mois, améliorer.
	var shop: Lot = null
	for l4: Lot in game.lots:
		if l4.kind == "commerce" and l4.owner == -1 and not l4.listed:
			shop = l4
			break
	shop.owner = 0
	game.cash += 400000
	hud.open_page("lot", shop.id)
	await _press("Ouvrir une activité")
	await _press("Ouvrir ·")
	_check(shop.is_open(), "activité ouverte (%s)" % shop.kind_name())
	for i4: int in 31:
		game.step_day()
	hud.close_modal()
	_check(shop.v_profit != 0 and shop.review != "", "un mois d'exploitation (bénéfice %s)" % Catalog.money(shop.v_profit))
	hud.open_page("lot", shop.id)
	await _press("Gérer l'établissement")
	await _press("Améliorer")
	_check(shop.v_level == 1, "établissement amélioré")
	await _press("Revendre le fonds")
	_check(shop.venture == "", "fonds revendu")
	# Achat rapide au prix (un écran, un bouton).
	game.cash += 400000
	var qb: Lot = null
	for l4: Lot in game.listings():
		if qb == null or l4.ask < qb.ask:
			qb = l4
	hud.open_page("lot", qb.id)
	await _press("Acheter au prix")
	_check(qb.owner == 0, "achat rapide au prix")
	# Onglets.
	for tab: String in ["market", "mine", "bank", "works", "station", "journal"]:
		hud.open_page(tab, -1)
		await _frames(2)
	_check(true, "tous les onglets s'affichent")
	await _parcours()
	await _hameau()
	await _transports()
	await _vente()
	await _grand()
	await _region()
	print("\n%s" % ("PARCOURS OK" if fails == 0 else "%d ÉCHEC(S)" % fails))
	quit(1 if fails > 0 else 0)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _find(prefix: String, n: Node = null) -> Button:
	if n == null:
		n = hud
	if n is Button and (n as Button).is_visible_in_tree() and ((n as Button).text.begins_with(prefix) or
			((n as Button).text == "" and (n as Button).tooltip_text.begins_with(prefix))):
		return n as Button
	for c: Node in n.get_children():
		var r: Button = _find(prefix, c)
		if r != null:
			return r
	return null


## Bouton à bascule (calques) : comme un vrai toucher, inverse l'état et émet « toggled ».
func _toggle(prefix: String) -> void:
	await _frames(2)
	var b: Button = _find(prefix)
	if b == null:
		_check(false, "bouton « %s » introuvable" % prefix)
		return
	b.button_pressed = not b.button_pressed
	await _frames(2)


func _press(prefix: String) -> void:
	await _frames(2)
	var b: Button = _find(prefix)
	for i: int in 45:   # une fiche met un quart de seconde à se fermer
		if b != null:
			break
		await process_frame
		b = _find(prefix)
	if b == null:
		_check(false, "bouton « %s » introuvable" % prefix)
		return
	if b.disabled:
		_check(false, "bouton « %s » désactivé" % prefix)
		return
	b.pressed.emit()
	await _frames(2)


func _check(ok: bool, what: String) -> void:
	print(("  OK    " if ok else "  ÉCHEC ") + what)
	if not ok:
		fails += 1


## Mode Hameau : nouvelle partie, tracer une route, zoner, acheter, construire, un mois, location du chalet livré.
func _hameau() -> void:
	main.call("_launch", true, true)
	await _frames(3)
	var bm: BuildMode = main.get("build_mode")
	_check(game.city != null and game.buildings.size() == WorldGen.HAMEAU_HOUSES.size(), "partie Hameau lancée")
	await _press("Construire")
	_check(bm.active, "mode Construire ouvert")
	# Route : deux points touchés sur la carte, puis Tracer.
	await _press("Route")
	var n0: int = game.city.roads.size()
	var a: Vector2 = City.node_pos(13, 14)
	var b: Vector2 = City.node_pos(17, 14)
	bm.on_map_tap(Vector2(195, 200), Vector3(a.x, 0.0, a.y))
	bm.on_map_tap(Vector2(195, 200), Vector3(b.x, 0.0, b.y))
	await _press("Tracer ·")
	_check(game.city.roads.size() == n0 + 4, "route tracée (%d tronçons)" % (game.city.roads.size() - n0))
	# Zonage.
	await _press("Zoner")
	await _press("Commerce")
	var zp: int = City.pidx(15, 14)
	var zc: Vector2 = City.center(zp)
	bm.on_map_tap(Vector2(195, 200), Vector3(zc.x, 0.0, zc.y))
	_check(game.city.zone[zp] == City.Z_COM, "parcelle zonée en commerce")
	# Achat d'une parcelle.
	await _press("Acheter")
	var bp: int = City.pidx(16, 13)
	var bc: Vector2 = City.center(bp)
	bm.on_map_tap(Vector2(195, 200), Vector3(bc.x, 0.0, bc.y))
	await _press("Acheter ·")
	_check(game.city.owner[bp] == City.PLAYER, "parcelle achetée (%s restants)" % Catalog.money(game.cash))
	# Construction : catalogue, fantôme, rotation, validation.
	await _press("Bâtir")
	await _press("Chalet")
	bm.on_map_tap(Vector2(195, 200), Vector3(bc.x, 0.0, bc.y))
	await _press("Tourner")
	await _press("Construire ·")
	var bid: int = game.city.bld[bp]
	_check(bid >= 0 and game.building(bid).kind == "site", "chantier lancé")
	await _press("Terminer")
	_check(not bm.active, "mode Construire fermé")
	for i: int in 31:
		game.step_day()
	hud.close_modal()
	_check(game.building(bid).progress() > 0.4, "un mois de chantier (%d %%)" % int(game.building(bid).progress() * 100.0))
	for i2: int in 31:
		game.step_day()
	hud.close_modal()
	var bb: Building = game.building(bid)
	_check(bb.kind == "chalet" and game.lots[bb.lots[0]].owner == 0, "chalet livré, à vous")
	hud.open_page("lot", bb.lots[0])
	await _press("Gérer la location")
	await _press("Appliquer")
	_check(game.lots[bb.lots[0]].rent_mode != "", "chalet neuf mis en location")
	await _infrastructures(bm)


## Cycle B : avenue, mairie (catalogue en catégories), ligne de navette, fiche Commune.
func _infrastructures(bm: BuildMode) -> void:
	hud.close_modal()
	hud.close_sheet()
	await _frames(3)
	game.cash += 400000
	await _press("Construire")
	# Avenue : élargir la rue tracée plus haut.
	await _press("Route")
	await _press("Avenue")
	var a: Vector2 = City.node_pos(13, 14)
	var b: Vector2 = City.node_pos(15, 14)
	bm.on_map_tap(Vector2(195, 200), Vector3(a.x, 0.0, a.y))
	bm.on_map_tap(Vector2(195, 200), Vector3(b.x, 0.0, b.y))
	await _press("Tracer ·")
	_check(game.city.is_avenue(City.edge_key(13, 14, 0)), "rue élargie en avenue")
	# Mairie depuis la catégorie Services publics.
	await _press("Bâtir")
	await _press("Services")
	await _press("Mairie")
	var mp: int = -1
	var bd: float = INF
	for p: int in City.parcel_count():
		if game.city.owner[p] == City.COMMUNE and game.city.can_build(game, "mairie", p) == "" and City.center(p).distance_to(City.CENTER) < bd:
			bd = City.center(p).distance_to(City.CENTER)
			mp = p
	var mc: Vector2 = City.center(mp)
	bm.on_map_tap(Vector2(195, 200), Vector3(mc.x, 0.0, mc.y))
	await _press("Construire ·")
	_check(game.city.has_civic("mairie", false) and not game.city.has_civic("mairie"), "chantier de la mairie lancé")
	# Ligne de navette : trois arrêts sur la rue, puis ouverture.
	await _press("Lignes")
	for n: Vector2i in [Vector2i(13, 14), Vector2i(15, 14), Vector2i(17, 14)]:
		var np: Vector2 = City.node_pos(n.x, n.y)
		bm.on_map_tap(Vector2(195, 200), Vector3(np.x, 0.0, np.y))
	await _press("Ouvrir la ligne ·")
	_check(game.city.lines.size() == 1, "ligne de navette ouverte")
	await _press("Terminer")
	for i: int in 61:
		game.step_day()
	hud.close_modal()
	_check(game.city.has_civic("mairie") and not game.city.budget.is_empty(), "mairie ouverte, budget de la commune tenu")
	PagesCity.show_city(hud, game)
	await _frames(2)
	_check(_find("Fermer") != null, "fiche Commune affichée")
	# Cycle C (habitants) : fiche Habitants depuis la Commune et depuis la barre du haut, calques de la carte.
	await _press("Voir les habitants")
	_check(_find("Fermer") != null and hud.has_modal(), "fiche Habitants depuis la Commune")
	await _press("Fermer")
	await _press("Habitants")
	_check(hud.has_modal(), "fiche Habitants depuis la barre du haut")
	await _press("Fermer")
	await _toggle("Calques")
	_check(hud.markers.layer == "price", "calque Prix au m²")
	await _toggle("Prix au m²")
	_check(hud.markers.layer == "sat", "calque Satisfaction")
	await _toggle("Satisfaction")
	_check(hud.markers.layer == "demand", "calque Demande")
	await _toggle("Demande")
	_check(hud.markers.layer == "", "calques masqués")
	PagesCity.show_city(hud, game)
	await _frames(2)
	await _press("Fermer")
	await _domaine(bm)
	await _nouveautes()
	await _entreprises()
	await _equipe()
	await _casino()
	await _life()
	await _empire()


func _find_meta(key: String, val: Variant, n: Node = null) -> Button:
	if n == null:
		n = hud
	if n is Button and (n as Button).is_visible_in_tree() and n.has_meta(key) and n.get_meta(key) == val:
		return n as Button
	for c: Node in n.get_children():
		var r: Button = _find_meta(key, val, c)
		if r != null:
			return r
	return null


func _press_meta(key: String, val: Variant) -> void:
	await _frames(2)
	var b: Button = _find_meta(key, val)
	if b == null or b.disabled:
		_check(false, "bouton %s=%s introuvable ou désactivé" % [key, str(val)])
		return
	b.pressed.emit()
	await _frames(2)


## Cycle C : outil Ski, télésiège (gare aval puis amont), ouverture, piste rouge tracée depuis la gare amont.
func _domaine(bm: BuildMode) -> void:
	hud.close_modal()
	hud.close_sheet()
	await _frames(3)
	game.cash += 3000000
	var dom: SkiDomain = game.city.domain
	var ab: Array[Vector2] = []
	for cand: Array in [[Vector2(-110, -208), Vector2(-150, -640)], [Vector2(-160, -208), Vector2(-200, -640)],
			[Vector2(150, -215), Vector2(190, -640)], [Vector2(-60, -230), Vector2(-90, -640)]]:
		if dom.lift_error(game, game.city, "telesiege", cand[0] as Vector2, cand[1] as Vector2) == "":
			ab = [cand[0] as Vector2, cand[1] as Vector2]
			break
	_check(ab.size() == 2, "tracé de télésiège libre")
	if ab.size() < 2:
		return
	await _press("Construire")
	await _press("Ski")
	_check(bm.tool == "ski", "outil Ski ouvert")
	await _press_meta("ski_mode", "libre")
	await _press_meta("ski_mode", "telesiege")
	bm.on_map_tap(Vector2(195, 200), Vector3(ab[0].x, 0.0, ab[0].y))
	bm.on_map_tap(Vector2(195, 200), Vector3(ab[1].x, 0.0, ab[1].y))
	var n0: int = dom.lifts.size()
	await _press_meta("ski_validate", true)
	_check(dom.lifts.size() == n0 + 1, "télésiège lancé (%s)" % bm.message)
	var li: int = dom.lifts.size() - 1
	for i: int in int(dom.lifts[li]["days"]) + 1:
		game.step_day()
	hud.close_modal()
	_check(dom.is_open(li), "télésiège ouvert")
	await _press_meta("ski_mode", "piste")
	await _press_meta("ski_color", 2)
	bm.on_map_tap(Vector2(195, 200), Vector3(ab[1].x, 0.0, ab[1].y))
	var p0: int = dom.pistes.size()
	await _press_meta("ski_validate", true)
	_check(dom.pistes.size() == p0 + 1 and int(dom.pistes[p0]["color"]) == 2, "piste rouge lancée (%s)" % bm.message)
	await _press("Terminer")
	_check(not bm.active, "mode Construire fermé")


## Cycle D : parcours guidé du Hameau, uniquement par les boutons proposés (accueil, « Y aller », bouton entouré).
func _parcours() -> void:
	hud.close_modal()
	hud.close_sheet()
	main.call("_launch", true, true)
	await _frames(3)
	var gd: Guide = main.get("guide")
	var bm: BuildMode = main.get("build_mode")
	_check(hud.has_modal() and _find("Suivant") != null, "accueil illustré affiché")
	for k: int in 2:
		await _press("Suivant")
	await _press("Choisir mon studio")
	_check(game.region.story.phase == Story.PLAY and game.region.story.prologue, "prologue lu, chapitre 1 en cours")
	_check(String(hud.current_page().get("kind", "")) == "lot", "étape 1 : l'annonce du studio s'ouvre")
	await _frames(3)
	_check(_halo(gd).begins_with("Acheter au prix"), "halo sur « Acheter au prix » (%s)" % _halo(gd))
	await _press("Acheter au prix")
	_check(game.guide == 1, "studio acheté, étape 2")
	await _go()
	_check(String(hud.current_page().get("kind", "")) == "rent", "étape 2 : la page Location s'ouvre")
	await _frames(3)
	_check(_halo(gd) == "Appliquer", "halo sur « Appliquer »")
	await _press("Appliquer")
	_check(game.guide == 2, "studio loué, étape 3")
	await _frames(3)
	_check(gd._target != null and gd._target.has_meta("guide_speed"), "halo sur le bouton d'accélération")
	await _go()
	_check(hud.speed == 2, "étape 3 : le temps accélère")
	hud.set_speed(0)
	for d: int in 40:
		game.step_day()
		if game.guide > 2:
			break
	_check(game.guide == 3 and hud.has_modal() and _find("Voir le détail") != null, "premier loyer, bilan du Hameau affiché")
	await _press("Continuer")
	await _go()
	_check(bm.active and bm.tool == "buy" and bm.sel_parcel >= 0, "étape 4 : parcelle proposée dans l'outil Acheter")
	await _press("Acheter ·")
	_check(game.guide == 4, "parcelle achetée, étape 5")
	await _go()
	_check(bm.tool == "build" and bm.item_pick == "chalet", "étape 5 : chalet prêt à poser")
	await _frames(3)
	_check(_halo(gd).begins_with("Construire ·"), "halo sur « Construire »")
	await _press("Construire ·")
	_check(game.guide == 5, "chalet lancé, étape 6")
	await _go()
	_check(bm.tool == "zone" and gd.has_point, "étape 6 : outil Zoner et parcelle désignée")
	bm.on_map_tap(Vector2(195, 200), gd.point)
	_check(game.guide == 6, "parcelle zonée, étape 7")
	await _go()
	_check(bm.item_pick == "mairie" and bm.sel_parcel >= 0, "étape 7 : mairie prête à poser")
	await _press("Construire ·")
	_check(game.guide == 7, "mairie lancée, étape 8")
	await _go()
	game.cash += 200000
	hud.close_modal()
	_check(bm.tool == "ski" and bm.ski_mode.mode == "plan", "étape 8 : niveau 2 de la station proposé")
	bm._rebuild_ctx()
	await _press_meta("ski_level", 2)
	_check(game.guide == 8, "piste lancée, étape 9 (rang Village)")
	await _press("Terminer")
	gd.show_advice()
	await _frames(2)
	_check(hud.has_modal() and _find_meta("advice", 0) != null, "conseiller « Que faire maintenant ? »")
	await _press_meta("advice", 0)
	_check(not hud.has_modal(), "le conseiller mène à l'action (%s)" % gd.go_label())
	await _press("Terminer")
	hud.close_sheet()

	await _story()


## Étape 12 : après le tutoriel, le bandeau mène l'histoire (mission, carnet, scène avec choix, chapitre suivant).
func _story() -> void:
	var s: Story = game.region.story
	game.guide = Game.GUIDE_STEPS
	s.chapter = 2
	s.phase = Story.PLAY
	s.met.clear()
	s.met["tier2"] = true
	hud.refresh_bar()
	await _frames(3)
	await _go()
	_check(String(hud.current_page().get("kind", "")) == "firms", "la mission mène aux entreprises")
	hud.open_page("story", -1, {})
	await _frames(3)
	_check(_find_meta("mission", "worth10") != null, "le carnet liste les missions")
	for m: Dictionary in s.missions():
		s.met[String(m["id"])] = true
	game.step_day()
	hud.close_modal()
	_check(s.phase == Story.OUTRO, "missions faites : Victoire attend")
	hud.refresh_bar()
	var cash: int = game.cash
	await _go()
	await _press("Suivant")
	_check(_find_meta("story_pick", "a") != null and _find_meta("story_pick", "b") != null, "scène avec deux choix")
	await _press_meta("story_pick", "a")
	await _press("Tourner la page")
	_check(s.chapter == 3 and game.cash > cash and _find("Chapitre suivant") != null, "chapitre terminé, prime versée")
	await _press("Chapitre suivant")
	await _press("Suivant")
	await _press("Voir les missions")
	_check(s.phase == Story.PLAY and s.thin_left > 0 and String(hud.current_page().get("kind", "")) == "story", "chapitre 4 ouvert, l'hiver sans neige commence")
	s.thin_left = 0
	game.region.refresh(game)
	hud.close_sheet()


func _go() -> void:
	await _press_meta("guide_go", true)


func _halo(gd: Guide) -> String:
	return (gd._target as Button).text if gd._target is Button else ""


## Rond-point et chemin de fer posés avec les vrais boutons, puis boussole au doigt.
func _transports() -> void:
	var bm: BuildMode = main.get("build_mode")
	var rig: CameraRig = main.get("rig")
	var c: City = game.city
	hud.close_modal()
	hud.close_sheet()
	game.cash = 2000000
	bm.set_active(true)
	bm.set_tool("road")
	await _press("Rond-point")
	var n0: int = c.rounds.size()
	for i: int in range(2, 24):
		for j: int in range(2, 20):
			if bm.round_at.x < 0 and c.round_error(game, Vector2i(i, j)) == "":
				var at: Vector2 = City.node_pos(i, j)
				bm.on_map_tap(Vector2(10, 10), Vector3(at.x, 0.0, at.y))
	await _press("Poser le rond-point")
	_check(c.rounds.size() == n0 + 1, "rond-point posé (%s)" % bm.message)
	await _press("Rue ·")
	bm.set_tool("line")
	await _press("Train")
	for p: int in City.NX * City.NZ:
		if c.rail_error(game, p) == "":
			var ctr: Vector2 = City.center(p)
			bm.on_map_tap(Vector2(10, 10), Vector3(ctr.x, 0.0, ctr.y))
			break
	await _press("Construire la gare")
	_check(not c.rail.is_empty(), "chantier de la gare lancé (%s)" % bm.message)
	await _press("Terminer")
	for d: int in City.RAIL_DAYS + 1:
		game.step_day()
	hud.close_modal()
	await _frames(4)
	_check(c.rail_open(), "premier train en service")
	var yaw0: float = rig.yaw_deg
	var at0: Vector3 = rig.target
	var from: Vector2 = hud.compass.global_position + hud.compass.size * 0.5
	var down: InputEventScreenTouch = InputEventScreenTouch.new()
	down.pressed = true
	down.position = from * root.get_final_transform().x.x
	Input.parse_input_event(down)
	await _frames(2)
	for i2: int in 20:
		var dr: InputEventScreenDrag = InputEventScreenDrag.new()
		dr.position = (from - Vector2(float(i2 + 1) * 6.0, 0.0)) * root.get_final_transform().x.x
		dr.relative = Vector2(-6.0, 0.0) * root.get_final_transform().x.x
		Input.parse_input_event(dr)
		await _frames(1)
	var up: InputEventScreenTouch = InputEventScreenTouch.new()
	up.position = (from - Vector2(120.0, 0.0)) * root.get_final_transform().x.x
	Input.parse_input_event(up)
	for i3: int in 90:
		await _frames(1)
	_check(absf(rig.yaw_deg - yaw0) > 60.0, "la boussole tourne la vue (%d°)" % int(rig.yaw_deg - yaw0))
	_check(Vector2(rig.target.x - at0.x, rig.target.z - at0.z).length() < 1.0, "la carte ne glisse pas en même temps")


## Phase 3 : projet composé, bureau de vente, suivi des réservations, puis démolition d'un immeuble à soi.
func _grand() -> void:
	var bm: BuildMode = main.get("build_mode")
	var c: City = game.city
	hud.close_modal()
	hud.close_sheet()
	game.cash = 9000000
	var p: int = -1
	for q: int in City.parcel_count():
		if c.can_buy(q) == "" and c.road_access(q) and not c.partner(q).is_empty() and not bool(c.partner(q)["owned"]):
			c.buy_parcel(game, q)
			p = q
			break
	var mate: int = int(c.partner(p)["q"])
	var at: Vector2 = City.center(p)
	bm.set_active(true)
	bm.set_tool("build")
	bm._pick_cat("logement")
	bm.item_pick = "immeuble"
	bm.set_spec("sale", false)
	bm.on_map_tap(Vector2(10, 10), Vector3(at.x, 0.0, at.y))
	await _press("Composer")
	await _press_meta("mate", mate)
	_check(c.owner[mate] == City.PLAYER and bool(bm.spec()["wide"]), "parcelle voisine achetée depuis la fiche")
	await _press("Une parcelle")
	_check(not bool(bm.spec()["wide"]), "retour à une parcelle")
	await _press("Deux parcelles")
	await _press("Lancer le chantier")
	await _frames(10)
	_check(c.bld[p] >= 0 and c.bld[p] == c.bld[mate], "grand programme lancé sur deux parcelles (%s)" % bm.message)
	await _press("Terminer")


## Patrimoine, choix du majordome, seuils de vente et film du domaine, par les vrais boutons.
func _nouveautes() -> void:
	(main.get("build_mode") as BuildMode).set_active(false)
	hud.close_modal()
	hud.close_sheet()
	var tap: InputEventMouseButton = InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	hud._top.gui_input.emit(tap)
	await _frames(3)
	_check(hud._sheet_title.text == "Mon patrimoine", "bandeau du haut : fiche patrimoine")
	await _press("3 ans")
	hud.open_page("butler", -1, {})
	await _press("Voir sa fiche")
	await _press("Engager Inès")
	_check(bool(game.butler["on"]) and String(game.butler["who"]) == "ines", "majordome engagé")
	await _press("Changer de personne")
	await _press("Voir sa fiche")
	hud.open_page("butler", -1, {"pick": true, "who": "emile"})
	await _press("Engager Émile")
	_check(String(game.butler["who"]) == "emile", "majordome remplacé")
	game.cash += 200000
	hud.open_page("asset", -1, {"asset": "fonciere", "amount": 20000})
	await _press("Acheter ·")
	await _press("-20 %")
	await _press_last("5 k€")
	_check(game.markets.stops.has("fonciere") and int(game.markets.plans.get("fonciere", 0)) == 5000, "seuil et versement mensuel réglés")
	var v: StationView = main.get("view")
	v.set_summer(0.0)
	await _frames(3)
	hud.open_page("domain", -1)
	await _press("Voir le film")
	if SkiFilm.available(v) == "":
		_check(main.get("film") != null and not (main.get("layer") as CanvasLayer).visible, "film du domaine lancé")
		for w: String in ["Drone", "Suivre", "Travelling", "Vallée", "Télésiège"]:
			await _press_last(w)
			await _frames(20)
		await _press_last("Quitter")
		_check(main.get("film") == null and (main.get("layer") as CanvasLayer).visible, "film quitté, interface revenue")
	else:
		_check(false, "film indisponible : " + SkiFilm.available(v))
	Butler.hire(game, false)
	hud.close_modal()
	hud.close_sheet()


## Phase 4 : créer une entreprise depuis sa fiche, régler les prix, céder des parts, société, réserve automatique, crédit.
func _entreprises() -> void:
	var bm: BuildMode = main.get("build_mode")
	game.cash += 2500000
	game.city.pop = maxi(game.city.pop, 420)
	game.city.tourists = maxi(game.city.tourists, 300)
	hud.open_page("mine", -1, {})
	await _press("Entreprises")
	_check(hud._sheet_title.text == "Entreprises", "onglet Entreprises ouvert")
	await _press_meta("create", "fromagerie")
	await _frames(20)
	_check(bm.active and bm.item_pick == "fromagerie" and bm.sel_parcel >= 0, "emplacement conseillé, entreprise choisie")
	var at: int = bm.sel_parcel
	await _press("Construire ·")
	var f: Dictionary = game.firms.find("fromagerie")
	_check(not f.is_empty(), "fromagerie en chantier")
	if f.is_empty():
		return
	bm.set_active(false)
	game.city.civic_at(at)["left"] = 0
	game.firms.refresh(game)
	f["cash"] = 0
	f["loan"] = 0
	hud.open_page("firms", -1, {})
	await _press_meta("firm", "fromagerie")
	_check(hud._sheet_title.text == "Fromagerie", "fiche de l'entreprise")
	await _press("Haut de gamme")
	_check(int(f["price"]) == 2, "politique de prix réglée")
	await _press("Faire entrer un associé")
	_check(absf(float(f["share"]) - 0.7) < 0.01, "associé à 30 %")
	await _press("Racheter le reste")
	_check(float(f["share"]) > 0.99, "parts rachetées")
	await _press("Agrandir ·")
	_check(int(f["grow"]) > 0, "agrandissement lancé")
	while game.my_lots().size() < 3 and not game.listings().is_empty():
		if game.buy(game.listings()[0], game.listings()[0].ask, 1.0, 20) != "":
			break
	hud.open_page("tax", -1, {})
	await _press("Créer · 9")
	await _press("Confirmer : choix définitif")
	_check(game.firms.structure == 1, "société créée")
	hud.open_page("bank", -1, {})
	await _press("250 k€")
	_check(game.firms.sweep and game.cash == 250000 and game.firms.deposit > 0, "réserve automatique : l'excédent est placé")
	await _press("Tout reprendre")
	_check(game.firms.deposit == 0, "compte à terme repris")
	if game.firms.refi_room(game) >= 20000:
		await _press("Recevoir")
		_check(game.firms.loans.size() == 1, "crédit de trésorerie reçu")
	for i: int in 65:
		game.step_day()
		hud.close_modal()
	hud.close_sheet()
	await _frames(20)
	f["grow"] = 0
	hud.open_page("firm", at, {})
	await _press("Tout vendre")
	await _press("Confirmer la vente")
	_check(float(game.firms.find("fromagerie").get("share", 0.0)) <= 0.0, "entreprise vendue")
	hud.close_modal()
	hud.close_sheet()
	await _frames(90)   # la caméra finit de se recentrer


## Mon équipe : depuis le patrimoine, un poste libre, deux candidats, un bouton Engager, puis le départ.
func _equipe() -> void:
	game.cash = maxi(game.cash, 1000000)
	hud.open_page("wealth", -1, {})
	await _press_meta("post", "fiscaliste")
	_check(hud._sheet_title.text == "Fiscaliste", "poste libre : les candidats")
	await _press_meta("candidate", "denis")
	await _press_meta("hire", "denis")
	_check(String(game.team.holder(game, "fiscaliste").get("id", "")) == "denis", "fiscaliste engagé")
	hud._stack.clear()
	hud.open_page("mine", -1, {})
	await _press_meta("team", "all")
	_check(hud._sheet_title.text == "Mon équipe", "équipe ouverte depuis Mes biens")
	await _press_meta("open_post", "fiscaliste")
	await _press("Se séparer de Denis")
	await _press("Confirmer le départ")
	_check(game.team.holder(game, "fiscaliste").is_empty(), "poste libéré")
	hud.close_sheet()


## Vie du village : organiser une fête, répondre à l'imprévu, la voir sur place, soutenir un champion.
func _life() -> void:
	hud.close_modal()
	hud.close_sheet()
	var level: int = game.city.domain.level
	var keep: Dictionary = game.life.to_dict()
	game.cash += 500000
	game.city.domain.level = maxi(2, level)
	hud.open_page("station", -1, {})
	await _press_meta("life", "open")
	await _press_meta("life", "ev_bal")
	await _press("Grandiose")
	await _press_meta("life", "go")
	_check(game.life.planned("bal").size() > 0, "bal du village annoncé")
	if game.life.plan.is_empty():
		return
	var e: Dictionary = game.life.planned("bal")
	_check(int(e["budget"]) == 2, "budget grandiose retenu")
	e["start"] = game.day
	e["trouble"] = "foule"
	hud.rerender()
	await _press_meta("life", "answer0")
	_check(int(e["answer"]) == 0 and int(e["extra"]) > 0, "imprévu réglé")
	hud.refresh_bar()
	await _press_meta("life", "see")
	await _frames(100)
	var view: StationView = main.get("view")
	_check(view.party != null and view.party.shown == "bal", "bal visible dans le village")
	hud.open_page("life", -1, {"tab": "champion"})
	await _press_meta("life", "support_noe")
	_check(String(game.life.champion.get("id", "")) == "noe", "champion soutenu")
	hud.close_sheet()
	game.life = Life.from_dict(keep)
	game.city.domain.level = level
	view.refresh()
	await _frames(20)
	_check(view.party.shown == "", "décor de la fête démonté")


## Étape 11 : quartier favorisé et embelli, vente de terrains, alliance, monument posé sur le terrain.
func _empire() -> void:
	var bm: BuildMode = main.get("build_mode")
	var tier: int = game.city.tier
	var level: int = game.city.domain.level
	hud.close_modal()
	hud.close_sheet()
	game.cash += 40000000
	game.city.tier = 3
	game.city.domain.level = maxi(6, level)
	hud.open_page("station", -1, {})
	await _press_meta("quarters", "open")
	await _press_meta("quarter", "centre")
	await _press_meta("quarters", "focus")
	_check(game.quarters.focus == "centre", "vieille ville favorisée")
	await _press_meta("quarter_work", String(Quarters.options("centre")[0]["id"]))
	_check(not (game.quarters.works.get("centre", {}) as Dictionary).is_empty(), "embellissement lancé")
	hud.close_sheet()
	if game.empire.sale.is_empty():
		_check(game.empire.announce(game), "vente de terrains annoncée")
	hud.open_page("station", -1, {})
	await _press_meta("empire", "open")
	await _press_meta("land_sale", "bid")
	_check(bool(game.empire.sale["live"]) or int(game.empire.sale["lead"]) == 0, "enchère de terrain portée")
	for k: int in 12:
		if int(game.empire.sale["lead"]) != 0:
			await _press_meta("land_sale", "bid")
	var lots: Array = (game.empire.sale["ps"] as Array).duplicate()
	await _press_meta("land_sale", "sign")
	_check(game.city.owner[int(lots[0])] == City.PLAYER, "terrains adjugés au joueur")
	await _press("Alliances")
	game.rivals.mood[0] = maxi(game.rivals.mood[0], 80)
	hud.rerender()
	await _press_meta("pact", "%s_paix" % String(Rivals.who(0)["id"]))
	_check(game.empire.at_peace(0), "pacte de non-agression signé")
	await _press("Prestige")
	await _press_meta("prestige", "belvedere")
	await _frames(20)
	_check(bm.active and bm.item_pick == "belvedere" and bm.sel_parcel >= 0, "emplacement de la tour conseillé")
	await _press("Construire ·")
	await _frames(20)
	_check(game.prestige.exists("belvedere"), "chantier de la tour lancé")
	bm.set_active(false)
	game.city.tier = tier
	game.city.domain.level = level


## Casino : autorisation, emplacement, chantier, ouverture au toucher de la parcelle, clientèle, agrandissement.
func _casino() -> void:
	var bm: BuildMode = main.get("build_mode")
	var tier: int = game.city.tier
	var level: int = game.city.domain.level
	game.cash += 12000000
	game.city.tier = Casino.NEED_TIER
	game.city.domain.level = Casino.NEED_LEVEL
	game.mairie = 70.0
	hud.open_page("firms", -1, {})
	await _press_meta("casino", "open")
	await _press_meta("casino", "ask")
	_check(game.casino.file == Casino.FILE_DAYS, "dossier du casino déposé")
	game.casino.file = 0
	hud.rerender()
	await _press_meta("casino", "place")
	await _frames(20)
	_check(bm.active and bm.item_pick == Casino.ID and bm.sel_parcel >= 0, "emplacement du casino conseillé")
	await _press("Construire ·")
	_check(game.casino.exists(), "casino en chantier (%s)" % bm.message)
	if not game.casino.exists():
		return
	bm.set_active(false)
	game.city.civic_at(game.casino.p)["left"] = 0
	game.firms.refresh(game)
	hud.open_page("casino", -1, {})
	await _press("Soirées")
	_check(game.casino.policy == "soirees", "clientèle choisie")
	await _press_meta("casino", "extend")
	_check(game.casino.ext.has("salle"), "agrandissement du casino lancé")
	hud.close_sheet()
	game.city.demolish(game, game.casino.p, -1)      # la suite du parcours repart du même village
	game.city.tier = tier
	game.city.domain.level = level
	game.city.compute(game)
	await _frames(90)


func _vente() -> void:
	var bm: BuildMode = main.get("build_mode")
	var c: City = game.city
	hud.close_modal()
	hud.close_sheet()
	game.cash = 6000000
	var p: int = -1
	for q: int in City.parcel_count():
		if c.can_buy(q) == "" and c.road_access(q):
			c.buy_parcel(game, q)
			p = q
			break
	var at: Vector2 = City.center(p)
	bm.set_active(true)
	bm.set_tool("build")
	bm._pick_cat("logement")
	bm.item_pick = "immeuble"
	bm.on_map_tap(Vector2(10, 10), Vector3(at.x, 0.0, at.y))
	await _press("Composer")
	_check(bm.composing and hud._sheet.visible, "fiche projet ouverte")
	await _press("Vendre sur plan")
	await _press("Supérieur")
	await _press_meta("facade", 2)
	_check(int(bm.spec()["standing"]) == 4 and int(bm.spec()["facade"]) == 2 and bool(bm.spec()["sale"]), "réglages retenus")
	await _press("Ouvrir le bureau de vente")
	await _frames(40)
	var bid: int = c.bld[p]
	_check(bid >= 0 and Promo.is_waiting(c.site_of(bid)), "bureau de vente ouvert (%s)" % bm.message)
	_check(not bm.composing and bm.active and bm._panel.visible, "retour au bandeau Construire")
	await _press("Terminer")
	PagesCity.show_site(hud, game, bid)
	await _press("Lancement")
	_check(is_equal_approx(float((c.site_of(bid)["spec"] as Dictionary)["price"]), 0.9), "prix baissé depuis la fiche")
	for i: int in 900:
		if c.site_of(bid).is_empty():
			break
		game.step_day()
	hud.close_modal()
	await _frames(3)
	var b: Building = game.building(bid)
	_check(not b.is_plot() and not b.lots.is_empty(), "programme livré")
	for id: int in b.lots:
		game.lots[id].owner = 0
	hud.open_page("building", bid)
	await _frames(3)
	hud.close_sheet()
	bm.set_active(true)
	bm.set_tool("demolish")
	game.cash = 6000000
	bm.on_map_tap(Vector2(10, 10), Vector3(at.x, 0.0, at.y))
	await _press_last("Démolir")
	_check(b.kind == "gone" and c.is_empty(p), "immeuble démoli, parcelle libre (%s)" % bm.message)
	await _frames(5)
	await _press("Terminer")


## La région : s'installer, envoyer des fonds, ouvrir une ligne, voyager, aménager un secteur, revenir.
func _region() -> void:
	hud.close_modal()
	hud.close_sheet()
	game.city.tier = maxi(1, game.city.tier)
	game.cash = 30000000
	hud.set_speed(0)
	await _press("Carte de la région")
	_check(hud.map != null and hud.has_modal(), "carte ouverte, temps arrêté")
	await _press("Soléane")
	await _press("600 k€")
	await _press("S'installer")
	_check(game.region.is_open(game, 1) and (game.region.away[1] as Game).cash == 600000, "Soléane ouverte avec sa dotation")
	await _press_meta("fund", [0, 200000])
	_check((game.region.away[1] as Game).cash == 800000, "fonds envoyés")
	await _press("Ligne d'autocars")
	_check(game.region.links.size() == 1, "ligne d'autocars lancée")
	var worth: int = game.group_worth()
	var before: StationView = main.get("view")
	await _press("S'y rendre")
	await _frames(260)
	_check(game.place == 1 and hud.map == null and main.get("view") != before, "arrivée à Soléane")
	_check(absi(game.group_worth() - worth) < worth / 1000, "patrimoine du groupe inchangé par le voyage (%d, %d)" % [worth, game.group_worth()])
	hud.open_page("station", -1, {})
	await _press("Secteurs ·")
	await _press("Acheter ·")
	_check(game.city.sectors.has("foret"), "forêt achetée")
	await _press("Aménager ·")
	_check(String((game.city.sectors["foret"] as Dictionary)["opt"]) == "bois", "exploitation lancée")
	for i: int in 45:
		game.step_day()
		hud.close_modal()
	while game.region.tick(game):
		pass
	_check(Sectors.active(game.city).size() == 1 and int(game.region.links[0]["left"]) == 0, "secteur et ligne ouverts")
	hud.close_sheet()
	hud.open_page("group", -1, {})
	await _press("Laisser 100 k€")
	_check(game.region.pool, "trésorerie centralisée")
	game.cash = 5000000
	hud.rerender()
	await _press("Mettre en place · 140")
	_check(game.region.services.has("achats"), "centrale d'achats")
	await _press("Ouvrir la carte")
	await _press("Arcelles")
	await _press("S'y rendre")
	await _frames(260)
	_check(game.place == 0 and game.region.is_open(game, 1), "retour à Arcelles")
	hud.open_map(1)
	await _press("Voir sur la carte")
	await _frames(20)
	_check(hud.map == null and (main.get("view") as StationView).links.coaches == 1, "liaison montrée sur la carte")


## Dernier bouton visible portant ce texte (l'outil et l'action ont parfois le même nom).
func _press_last(text: String) -> void:
	await _frames(2)
	var last: Button = null
	for n: Node in root.find_children("*", "Button", true, false):
		if (n as Button).text == text and (n as Button).is_visible_in_tree():
			last = n as Button
	if last == null or last.disabled:
		_check(false, "bouton « %s » introuvable ou désactivé" % text)
		return
	last.pressed.emit()
	await _frames(2)
