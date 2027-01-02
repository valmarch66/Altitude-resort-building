extends SceneTree
## Joue le début du Hameau comme un nouveau joueur, en touchant les vrais boutons proposés par le parcours guidé,
## et enregistre une capture « iPhone » (échelle 2) à chaque étape.
## xvfb-run -a -s "-screen 0 1200x2600x24" godot --fixed-fps 60 --path . --script res://tools/guide_capture.gd -- out_dir [--scale=2]

var main: Node
var hud: Hud
var game: Game
var out: String = "out"
var n: int = 0


func _initialize() -> void:
	var sc: float = 2.0
	var tall: float = 844.0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--scale="):
			sc = float(a.substr(8))
		elif a.begins_with("--h="):
			tall = float(a.substr(4))
		elif not a.begins_with("--"):
			out = a
	DirAccess.make_dir_recursive_absolute(out)
	OS.set_environment("MAGNAT_SAVE", "off")
	var px: Vector2i = Vector2i(roundi(390.0 * sc), roundi(tall * sc))
	DisplayServer.window_set_size(px)
	root.size = px
	await _frames(3)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.set_meta("capture_opts", {})
	root.add_child(main)
	await _frames(4)
	hud = main.get("hud")
	game = main.get("game")
	main.call("_launch", true, true)
	await _frames(40)
	if OS.get_cmdline_user_args().has("--story"):
		await _story()
		quit()
		return
	await _shot("accueil_1")
	for k: int in 2:
		await _press("Suivant")
		await _frames(100)
		if k >= 0:
			await _shot("accueil_%d" % (k + 2))
	await _press("Choisir mon studio")
	await _frames(50)
	hud.clear_toasts()
	await _shot("etape1_studio")
	await _press("Acheter au prix")
	await _frames(20)
	await _shot("etape2_louer")
	await _go()
	await _shot("etape2_page_location")
	await _press("Appliquer")
	await _frames(10)
	await _shot("etape3_mois")
	await _go()
	for d: int in 40:
		game.step_day()
		if hud.has_modal():
			break
	main.get("view").call("refresh")
	await _frames(10)
	await _shot("etape3_bilan")
	hud.close_modal()
	hud.set_speed(0)
	hud.clear_toasts()
	await _frames(5)
	await _shot("etape4_parcelle")
	await _frames(190)
	await _shot("etape4_bulle")
	await _go()
	await _frames(50)
	await _shot("etape4_choix")
	await _press("Acheter ·")
	hud.clear_toasts()
	await _frames(5)
	await _go()
	await _frames(50)
	await _shot("etape5_chalet")
	await _press("Construire ·")
	hud.clear_toasts()
	await _go()
	await _frames(50)
	await _shot("etape6_zoner")
	var gd: Guide = main.get("guide")
	var bm: BuildMode = main.get("build_mode")
	bm.on_map_tap(Vector2.ZERO, gd.point)
	hud.clear_toasts()
	await _frames(5)
	await _go()
	await _frames(50)
	await _shot("etape7_mairie")
	await _press("Construire ·")
	hud.clear_toasts()
	await _go()
	await _frames(60)
	await _shot("etape8_piste")
	var ok: Button = _find_meta("ski_validate", true, hud)
	if ok != null:
		ok.pressed.emit()
	await _frames(5)
	await _press("Terminer")
	hud.clear_toasts()
	await _frames(30)
	await _shot("etape9_village")
	gd.show_advice()
	await _frames(20)
	await _shot("conseiller")
	hud.close_modal()
	for b: Building in game.buildings:
		var nl: int = 0
		for lid: int in b.lots:
			if game.lots[lid].listed and game.lots[lid].owner != 0:
				nl += 1
		if nl >= 2:
			main.call("open_building", b.id)
			break
	await _frames(50)
	await _shot("fiche_immeuble")
	print("étape du parcours : %d (%s), trésorerie %s" % [game.guide, String(game.guide_goal().get("id", "")), Catalog.money(game.cash)])
	quit()


func _frames(k: int) -> void:
	RenderingServer.render_loop_enabled = false   # rien à dessiner pendant l'attente (demande --fixed-fps 60, aucune particule GPU)
	for i: int in k:
		await process_frame


func _shot(name: String) -> void:
	await _frames(3)
	RenderingServer.render_loop_enabled = true
	for i: int in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	n += 1
	var path: String = "%s/G_%02d_%s.png" % [out, n, name]
	var img: Image = root.get_viewport().get_texture().get_image()
	print("capture ", path, " -> ", error_string(img.save_png(path)))


func _go() -> void:
	await _press("", true)


func _find(prefix: String, nd: Node) -> Button:
	if nd is Button and (nd as Button).is_visible_in_tree() and (nd as Button).text.begins_with(prefix):
		return nd as Button
	for c: Node in nd.get_children():
		var r: Button = _find(prefix, c)
		if r != null:
			return r
	return null


func _find_meta(key: String, val: Variant, nd: Node) -> Button:
	if nd is Button and (nd as Button).is_visible_in_tree() and nd.has_meta(key) and nd.get_meta(key) == val:
		return nd as Button
	for c: Node in nd.get_children():
		var r: Button = _find_meta(key, val, c)
		if r != null:
			return r
	return null


func _press(prefix: String, go: bool = false) -> void:
	await _frames(2)
	var b: Button = _find_meta("guide_go", true, hud) if go else _find(prefix, hud)
	if b == null or b.disabled:
		print("  !! bouton « %s » introuvable ou désactivé" % ("Y aller" if go else prefix))
		return
	b.pressed.emit()
	await _frames(3)


## Histoire : bandeau, carnet, scène d'ouverture, choix du chapitre 3 et fin de chapitre (option --story).
func _story() -> void:
	var gd: Guide = main.get("guide")
	hud.close_modal()
	game.guide = Game.GUIDE_STEPS
	var s: Story = game.region.story
	hud.refresh_bar()
	await _frames(20)
	await _shot("bandeau_victoire")
	s.prologue = true
	for c: int in Story.CHAPTERS.size():
		s.chapter = c
		s.phase = Story.INTRO
		gd.story_go()
		await _frames(200)
		if c in [1, 2, 3, 4, 5]:
			await _shot("ch%d_ouverture" % (c + 1))
		while _find("Voir les missions", hud) == null:
			await _press("Suivant")
		await _press("Voir les missions")
		await _frames(30)
		if c in [1, 3]:
			hud.set_sheet_expanded(true)
			await _frames(20)
			await _shot("ch%d_carnet" % (c + 1))
		if c == 1:
			hud.close_sheet()
			hud.refresh_bar()
			await _frames(20)
			await _shot("bandeau_mission")
		for m: Dictionary in s.missions():
			s.met[String(m["id"])] = true
		s._look(game, false)
		gd.story_go()
		await _frames(20)
		while _find("Suivant", hud) != null:
			await _press("Suivant")
		await _frames(200)
		var pick: Button = _find_meta("story_pick", "a", hud)
		if pick != null:
			await _shot("ch%d_choix" % (c + 1))
			pick.pressed.emit()
			await _frames(160)
			await _shot("ch%d_reponse" % (c + 1))
		await _press("Tourner la page")
		await _frames(20)
		if c in [2, 5]:
			await _shot("ch%d_fin" % (c + 1))
		hud.close_modal()
		hud.close_sheet()
