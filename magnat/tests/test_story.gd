extends RefCounted
## Étape 12 : l'histoire en six chapitres (sim/story.gd) : missions, scènes, choix, hiver sans neige, sauvegarde.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _game() -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	return g


func _meet_all(g: Game) -> void:
	for m: Dictionary in g.region.story.missions():
		g.region.story.met[String(m["id"])] = true
	g.region.story._look(g, false)


func test_texts() -> void:
	var ids: Dictionary = {}
	for c: Dictionary in Story.CHAPTERS:
		check((c["missions"] as Array).size() >= 3, "chapitre %s : au moins trois missions" % String(c["id"]))
		check(not (c["intro"] as Array).is_empty() and not (c["outro"] as Array).is_empty(), "deux scènes")
		for m: Variant in (c["missions"] as Array):
			var id: String = String((m as Dictionary)["id"])
			check(not ids.has(id), "mission %s unique" % id)
			ids[id] = true
			for key: String in ["text", "go", "say"]:
				check(String((m as Dictionary)[key]) != "", "mission %s complète" % id)


func test_new_game_starts_asleep() -> void:
	var g: Game = _game()
	var s: Story = g.region.story
	check(s.phase == Story.INTRO and s.chapter == 0, "l'histoire commence au premier chapitre")
	var sc: Dictionary = s.scene(g)
	check(String(((sc["lines"] as Array)[0] as Array)[2]) != "", "la scène a des répliques")
	check(not str(s.prologue_scene(g)).contains("{v}"), "le nom du village est posé dans le prologue")
	check(s.advance(g) == 0 and s.phase == Story.PLAY, "ouverture lue : les missions commencent")
	check(s.done_count() == 0, "rien n'est déjà fait dans une partie neuve")
	for m: Dictionary in s.missions():
		var a: Array[int] = Story.measure(g, String(m["id"]))
		check(a[0] < a[1], "mission %s pas remplie au départ" % String(m["id"]))


func test_every_mission_starts_unmet() -> void:
	var g: Game = _game()
	for c: Dictionary in Story.CHAPTERS:
		for m: Variant in (c["missions"] as Array):
			var id: String = String((m as Dictionary)["id"])
			var a: Array[int] = Story.measure(g, id)
			check(a[0] < a[1], "%s : %d / %d au départ" % [id, a[0], a[1]])
			check(Story.share(g, id) < 1.0, "%s : jauge pas pleine" % id)


func test_mission_met_and_kept() -> void:
	var g: Game = _game()
	var s: Story = g.region.story
	s.chapter = 1
	s.phase = Story.INTRO
	s.advance(g)
	g.city.domain.level = 3
	s.step_day(g)
	check(s.is_met("ski3") and String(s.next_mission()["id"]) == "desk2", "niveau 3 : mission réussie, la suivante passe devant")
	check(String(g.news[0]["text"]).contains("Victoire") or String(g.news[-1]["text"]).contains("Victoire"), "Victoire commente la réussite")
	g.city.domain.level = 1
	s.step_day(g)
	check(s.is_met("ski3"), "une mission réussie le reste")
	check(s.phase == Story.PLAY, "le chapitre attend les autres missions")


func test_choices() -> void:
	for pick: String in ["a", "b"]:
		var g: Game = _game()
		var s: Story = g.region.story
		s.chapter = 2
		s.phase = Story.PLAY
		_meet_all(g)
		check(s.phase == Story.OUTRO, "toutes les missions faites : la conclusion attend")
		var cash: int = g.cash
		var town: float = g.mairie
		check(s.advance(g) == 0 and s.phase == Story.OUTRO, "sans choix, l'histoire n'avance pas")
		s.advance(g, pick)
		check(s.chapter == 3 and s.phase == Story.INTRO, "chapitre suivant")
		check(g.cash - cash == 250000 + (900000 if pick == "b" else 0), "prime versée une fois (choix %s)" % pick)
		check((g.mairie > town) == (pick == "a"), "le village réagit au choix %s" % pick)


func test_thin_winter() -> void:
	var g: Game = _game()
	var s: Story = g.region.story
	s.chapter = 3
	s.phase = Story.INTRO
	var before: float = g.city.domain.reach
	s.advance(g)
	check(is_equal_approx(g.city.domain.reach, before * Story.THIN), "la neige manque au chapitre 4")
	g.city.domain.works["snow"] = 0
	g.region.refresh(g)
	check(is_equal_approx(g.city.domain.reach, before), "les canons sauvent la saison")
	g.city.domain.works.erase("snow")
	for d: int in Story.THIN_DAYS:
		s.step_day(g)
	check(is_equal_approx(g.city.domain.reach, before), "la neige revient après deux mois")


func test_whole_story() -> void:
	var g: Game = _game()
	var s: Story = g.region.story
	var paid: int = 0
	for c: int in Story.CHAPTERS.size():
		s.advance(g)
		_meet_all(g)
		paid += s.advance(g, "a")
	check(s.phase == Story.END and s.scene(g).is_empty() and s.next_mission().is_empty(), "l'histoire se termine")
	check(s.keepsakes().size() == 6, "six souvenirs")
	check(paid == 3510000, "primes totales : %d" % paid)
	s.step_day(g)
	check(s.phase == Story.END, "plus rien ne bouge après la fin")


func test_save_and_travel() -> void:
	var g: Game = _game()
	var s: Story = g.region.story
	s.prologue = true
	s.advance(g)
	s.met["own3"] = true
	s.choices["plans"] = "b"
	var d: Dictionary = g.to_dict()
	var g2: Game = Game.new()
	check(g2.from_dict(JSON.parse_string(JSON.stringify(d)) as Dictionary), "partie relue")
	var s2: Story = g2.region.story
	check(s2.phase == Story.PLAY and s2.is_met("own3") and s2.prologue and String(s2.choices["plans"]) == "b", "l'histoire est conservée")
	(d["region"] as Dictionary).erase("story")
	var g3: Game = Game.new()
	check(g3.from_dict(JSON.parse_string(JSON.stringify(d)) as Dictionary) and g3.region.story.phase == Story.INTRO, "une ancienne partie commence l'histoire sans rien perdre")
	check(g3.cash == g.cash and g3.lots.size() == g.lots.size(), "ancienne partie intacte")
