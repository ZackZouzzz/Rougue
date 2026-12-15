extends SceneTree
## Exhaust the legal regular hero/spell selections; the preview must match the
## actual upgrade catalog, including dual recipes and pairs with no fusion.
const Lang = preload("res://game/ui/language.gd")
const Config = preload("res://game/content/combat_config.gd")
const Heroes = preload("res://game/content/hero_catalog.gd")
const Skills = Config.Skills
var profile_path := "user://gear-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")
var failures := 0
var cases := 0
var han := RegEx.create_from_string("[一-龥]")


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = profile_path
			node._use_touch = true)
	_verify.call_deferred()


func _check(valid: bool, label: String) -> void:
	if not valid:
		push_error("FAIL | " + label)
		failures += 1


func _shot(tag: String) -> void:
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(("en-" if Lang.english else "zh-") + tag + ".png"))


func _layout(app: Node) -> void:
	var e = app.entrance
	var safe: Rect2 = root.get_visible_rect()
	for button in [app.difficulty_menu, app.menu_loadout.hero_menu,
			app.menu_loadout.secondary_spell_menu, app.charm_menu]:
		_check(button.is_visible_in_tree() and safe.encloses(button.get_global_rect()), "Offscreen " + button.name)
		var font: Font = button.get_theme_font("font")
		var text_size := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size"))
		_check(text_size.x < button.size.x - 35, "Truncated " + button.text)
	_check(not app.charm_menu.get_global_rect().intersects(e.combinations.get_global_rect()), "Gear overlaps recipes")
	_check(e.combinations.size.x <= 406 and e.combinations.size.y <= 70, "Recipe too long " + e.combinations.text)
	_check(safe.encloses(e.combinations.get_global_rect()), "Offscreen recipes")
	_check(not Lang.english or not han.search(e.combinations.text), "Untranslated recipes " + e.combinations.text)


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	app._profile.unlock_hero(Heroes.THUNDERCALLER)
	app._profile.unlock_frost()
	app._profile.settle("wasteland", Config.NORMAL, true, 3012, {"fire_build": true})
	for english in [false, true]:
		if english:
			app.language_button.pressed.emit()
		else:
			reload_current_scene()
		await scene_changed
		app = current_scene
		_check(Lang.english == english, "Language")
		var e = app.entrance
		e.actions.gear.pressed.emit()
		app.select_difficulty(Config.NIGHTMARE)
		app.charm_menu.item_selected.emit(3)
		var picker = app.menu_loadout
		var recipes_seen := {}
		for hero in app._profile.unlocked_heroes:
			var index: int = app._profile.unlocked_heroes.find(hero)
			picker.hero_menu.select(index)
			picker.hero_menu.item_selected.emit(index)
			for i in picker.secondary_ids.size():
				picker.secondary_spell_menu.select(i)
				picker.secondary_spell_menu.item_selected.emit(i)
				await process_frame
				await process_frame
				var secondary: StringName = picker.secondary_ids[i]
				var expected := Skills.recipes([Heroes.definition(hero).primary_spell, secondary])
				var text: String = e.combinations.text
				for key in Skills.Fusion.RECIPES:
					var recipe: Dictionary = Skills.Fusion.RECIPES[key]
					_check(text.contains(Lang.t(recipe.name)) == (key in expected), "Wrong recipe " + key)
					if key in expected:
						recipes_seen[key] = true
						for need in recipe.needs:
							_check(text.contains(Lang.t(Skills.row(need)[0])), "Missing " + need)
				_check(not text.is_empty() and text.contains("→"), "Show a route even without fusion")
				_layout(app)
				if hero == Heroes.LAMPLIGHTER and secondary == Config.ICE:
					await _shot("dual-recipes")
				if hero == Heroes.NIGHTWATCH and secondary == Config.WIND:
					await _shot("parallel")
				cases += 1
		_check(recipes_seen.size() == Skills.Fusion.RECIPES.size(), "All recipes reached")
		app.select_difficulty(Config.EASY)
		_check(not e.combinations.visible and e.easy_note.visible, "Easy shows only the beginner note")
	await process_frame
	print("Loadout previews %d cases finished with %d failure(s)." % [cases, failures])
	quit(int(failures > 0))
