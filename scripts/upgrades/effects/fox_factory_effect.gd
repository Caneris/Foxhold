extends UpgradeEffect
## Fox Factory: the knight price stops rising. Freezes the knight purchase count
## used for the price at the moment the card is taken (see main._get_cost), so
## every further knight costs what the next one cost then.


func _connect_events() -> void:
	if main == null or not "purchase_counts" in main:
		return
	GameManager.player_stats.knight_price_frozen_at = main.purchase_counts.get("Knight_Foxling", 0)
	if main.has_method("_update_all_cost_labels"):
		main._update_all_cost_labels()


func get_stat_line() -> String:
	return "%s: knight price frozen" % _title()
