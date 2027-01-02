class_name PagesStory
extends RefCounted
## L'après Wall Street (sim/story.gd) : chapitre en cours, missions, souvenirs. Ouvert depuis le bandeau d'objectif ou la Station.


static func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Caption", true)
	l.add_theme_color_override("font_color", col)
	return l


## Carte d'accès dans la page Station.
static func entry(hud: Hud, g: Game) -> PanelContainer:
	var s: Story = g.region.story
	var c: PanelContainer = Kit.card()
	var h: HBoxContainer = Kit.hbox(12)
	c.add_child(h)
	h.add_child(StoryView.medal("victoire", 54.0))
	var v: VBoxContainer = Kit.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(Kit.label("L'APRÈS WALL STREET", "Brass"))
	v.add_child(Kit.label("Histoire terminée" if s.phase == Story.END else "Chapitre %d : %s" % [s.chapter + 1, String(s.current()["title"])], "H2", true))
	v.add_child(_note("Victoire a un dossier pour vous." if s.waiting() else "Vos trophées vous attendent." if s.phase == Story.END else "%d mission%s sur %d" % [s.done_count(), "s" if s.done_count() > 1 else "", s.missions().size()]))
	var b: Button = Kit.button("Ouvrir", "Seg", func() -> void: hud.open_page("story", -1, {}))
	b.custom_minimum_size = Vector2(72, 44)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.set_meta("story", "open")
	h.add_child(b)
	return c


static func page(hud: Hud, g: Game, _state: Dictionary, body: VBoxContainer) -> Dictionary:
	var s: Story = g.region.story
	var c: Dictionary = s.current()
	body.add_child(PagesFirms.framed("res://assets/story/%s.webp" % String(c["art"]), 190.0, true))
	if s.phase == Story.END:
		body.add_child(Kit.label("Vous avez gagné votre liberté. L'empire, lui, continue.", "Body", true))
	elif s.waiting():
		var w: PanelContainer = Kit.card()
		var wh: HBoxContainer = Kit.hbox(12)
		w.add_child(wh)
		wh.add_child(StoryView.medal("victoire", 54.0))
		var wl: Label = Kit.label("J'ai un dossier pour vous. Deux minutes, pas plus.", "Body", true)
		wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wh.add_child(wl)
		body.add_child(w)
		var b: Button = Kit.button("Écouter Victoire", "Primary", func() -> void: hud.guide.story_go())
		b.set_meta("story", "listen")
		body.add_child(b)
	else:
		body.add_child(Kit.label(s.goal_text(g), "Body", true))
		for m: Dictionary in s.missions():
			body.add_child(_mission(hud, g, m, s.is_met(String(m["id"]))))
		body.add_child(Kit.kv("Prime du chapitre", Catalog.money(int(c["reward"])), Kit.GREEN, true))
	if s.thin_left > 0:
		body.add_child(_note("Hiver sans neige : encore %s.%s" % [Catalog.days(s.thin_left), " Vos canons tiennent les pistes." if Resort.has(g.city.domain, "snow") else " Des canons à neige sauveraient la saison."], Kit.SKY))
	body.add_child(Kit.section("Trophées · %d / %d" % [s.keepsakes().size(), Story.CHAPTERS.size()]))
	var card: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	card.add_child(v)
	for i: int in Story.CHAPTERS.size():
		var got: bool = i < s.keepsakes().size()
		var h: HBoxContainer = Kit.hbox(10)
		h.add_child(Kit.diamond(9.0, Kit.BRASS if got else Kit.LINE))
		var l: Label = Kit.label(String(Story.CHAPTERS[i]["keep"]) if got else "Chapitre %d" % (i + 1), "Small", true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not got:
			l.add_theme_color_override("font_color", Kit.SLATE_SOFT)
		h.add_child(l)
		v.add_child(h)
	body.add_child(card)
	return {"title": "L'après Wall Street", "sub": "L'histoire est finie, le village continue" if s.phase == Story.END else "Chapitre %d sur %d · %s" % [s.chapter + 1, Story.CHAPTERS.size(), String(c["title"])], "live": true}


static func _mission(hud: Hud, g: Game, m: Dictionary, done: bool) -> PanelContainer:
	var id: String = String(m["id"])
	var c: PanelContainer = Kit.card()
	var h: HBoxContainer = Kit.hbox(10)
	c.add_child(h)
	h.add_child(Icon.make("star" if done else "star_empty", Kit.BRASS if done else Kit.SLATE_SOFT, 24.0))
	var v: VBoxContainer = Kit.vbox(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(Kit.label(String(m["text"]), "H2", true))
	if done:
		v.add_child(_note("« %s »" % String(m["say"])))
		return c
	var t: String = Story.progress_text(g, id)
	if t != "":
		v.add_child(_note(t))
		v.add_child(Kit.progress(Story.share(g, id), Kit.BRASS))
	var b: Button = Kit.button("Y aller", "Seg", func() -> void: hud.guide.mission_go(m))
	b.custom_minimum_size = Vector2(76, 44)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.set_meta("mission", id)
	h.add_child(b)
	return c
