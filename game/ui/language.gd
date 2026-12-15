extends RefCounted
## Translate display strings before formatting. IDs, combat rules and save data stay canonical.
const EN = preload("res://game/ui/english.gd").MESSAGES
static var english := false


static func t(source: String) -> String:
	return EN.get(source, source) if english else source


static func configure(profile_path: String) -> void:
	var prefs := ConfigFile.new()
	var path := profile_path.get_basename() + "-language.cfg"
	english = prefs.load(path) == OK and prefs.get_value("ui", "language", "zh") == "en"
	TranslationServer.set_locale("en" if english else "zh_CN")


static func switch_language(profile_path: String) -> Error:
	var prefs := ConfigFile.new()
	prefs.set_value("ui", "language", "zh" if english else "en")
	return prefs.save(profile_path.get_basename() + "-language.cfg")


static func translate_scene(root: Node) -> void:
	if not english:
		return
	if root is Label or root is Button or root is Label3D:
		root.text = t(root.text)
	if root is Control and not root.tooltip_text.is_empty():
		root.tooltip_text = t(root.tooltip_text)
	for child in root.get_children():
		translate_scene(child)
