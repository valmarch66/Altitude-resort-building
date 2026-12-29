class_name PagesSettings
extends RefCounted
## Réglages : image, taille des textes, points de sauvegarde. Rien ici ne change la partie, sauf « Reprendre ».

const QUALITY: Array[Array] = [["auto", "Auto"], ["0", "Économe"], ["1", "Moyenne"], ["2", "Complète"]]
const ZOOMS: Array[Array] = [[1.0, "Normale"], [1.08, "Grande"], [1.16, "Très grande"]]


static func _value(key: String, fallback: Variant) -> Variant:
	var cf: ConfigFile = ConfigFile.new()
	if OS.get_environment("MAGNAT_SAVE") != "off" and cf.load(Sound.SETTINGS) == OK:
		return cf.get_value("view", key, fallback)
	return fallback


static func _store(key: String, v: Variant) -> void:
	if OS.get_environment("MAGNAT_SAVE") == "off":
		return
	var cf: ConfigFile = ConfigFile.new()
	cf.load(Sound.SETTINGS)
	cf.set_value("view", key, v)
	cf.save(Sound.SETTINGS)


static func zoom() -> float:
	return clampf(float(_value("zoom", 1.0)), 1.0, 1.16)


static func quality() -> String:
	return String(_value("quality", "auto"))


static func apply_zoom(w: Window, z: float) -> void:
	w.content_scale_factor = z


static func page(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var pages: Pages = hud.pages
	body.add_child(Kit.section("Taille des textes"))
	var z: float = float(state.get("zoom", zoom()))
	body.add_child(pages._seg(ZOOMS, z, func(k: Variant) -> void:
		state["zoom"] = float(k)
		_store("zoom", float(k))
		apply_zoom(hud.get_tree().root, float(k))
		hud.rerender.call_deferred()))
	if hud.markers.view != null:
		body.add_child(Kit.section("Qualité de l'image"))
		body.add_child(pages._seg(QUALITY, StationView.quality_mode, func(k2: Variant) -> void:
			_store("quality", String(k2))
			hud.markers.view.set_quality_mode(String(k2))
			hud.rerender()))
		body.add_child(PagesInvest._note("Auto baisse les détails si l'appareil chauffe ou ralentit. Choisissez Économe pour garder de la batterie."))
	body.add_child(Kit.section("Points de sauvegarde"))
	body.add_child(PagesInvest._note("La partie s'enregistre toute seule chaque mois. Gardez ici jusqu'à trois moments où revenir, avant un gros pari par exemple."))
	var hameau: bool = g.city != null
	for i: int in SaveStore.SLOTS:
		var info: Dictionary = SaveStore.slot_info(hameau, i)
		var c: PanelContainer = Kit.card()
		var v: VBoxContainer = Kit.vbox(6)
		c.add_child(v)
		v.add_child(Kit.kv("Emplacement %d" % (i + 1), "Libre" if info.is_empty() else String(info["label"]), Kit.INK, true))
		if not info.is_empty():
			v.add_child(Kit.kv("Patrimoine", Kit.short_money(int(info["worth"]))))
		var row: HBoxContainer = Kit.hbox(8)
		var arm: String = String(state.get("arm", ""))
		var put: Button = Kit.button("Garder ce moment" if info.is_empty() else ("Remplacer ?" if arm == "put%d" % i else "Remplacer"), "Primary" if info.is_empty() else "", func() -> void:
			if not info.is_empty() and String(state.get("arm", "")) != "put%d" % i:
				state["arm"] = "put%d" % i
			else:
				state["arm"] = ""
				hud.toast("Moment gardé." if SaveStore.write_slot(g, i) else "L'appareil n'a plus de place pour enregistrer.", "good")
			hud.rerender())
		put.set_meta("slot_put", i)
		put.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(put)
		if not info.is_empty():
			var back: Button = Kit.button("Confirmer" if arm == "back%d" % i else "Reprendre ici", "Accent" if arm == "back%d" % i else "", func() -> void:
				if String(state.get("arm", "")) != "back%d" % i:
					state["arm"] = "back%d" % i
					hud.rerender()
				elif SaveStore.restore_slot(g, i):
					hud.get_tree().reload_current_scene())
			back.set_meta("slot_back", i)
			back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(back)
		v.add_child(row)
		body.add_child(c)
	body.add_child(PagesInvest._note("En reprenant un moment, la partie en cours devient la copie de secours."))
	return {"title": "Réglages", "sub": "Confort de jeu et sauvegardes"}
