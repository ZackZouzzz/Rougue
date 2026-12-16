extends RefCounted
## A button can still own another finger when a choice or its meaning changes.


static func cancel(button: BaseButton) -> void:
	if button.toggle_mode or not button.is_visible_in_tree() or not button.is_pressed():
		return
	# Hide/show in the same call drops the viewport's touch capture as well as
	# the pressed state. Disabling alone can block the next finger in that slot.
	var focused := button.has_focus()
	button.hide()
	button.show()
	if focused:
		button.grab_focus()


static func cancel_in(panel: Node) -> void:
	for button: BaseButton in panel.find_children("*", "BaseButton", true, false):
		cancel(button)
