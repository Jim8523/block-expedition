extends Control

const COLS := 10
const ROWS := 20
const LEVEL_COUNT := 30
const LINE_POINTS := [0, 100, 300, 500, 800]
const PIECES := [
	[Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)],
	[Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)],
	[Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)],
	[Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1)],
	[Vector2i(-1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)],
	[Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)],
	[Vector2i(-1, 1), Vector2i(0, 1), Vector2i(0, 0), Vector2i(1, 0)],
]
const PALETTE := [
	Color("#39e9ff"), Color("#ffe76a"), Color("#b87cff"), Color("#4cffb0"),
	Color("#ff5fa2"), Color("#ffad55"), Color("#5c8dff")
]
const BG := Color("#070b1d")
const PANEL := Color("#111a35")
const MUTED := Color("#99a8cb")
const REMOVE_ADS_PRODUCT_ID := "block_expedition_remove_ads"

var page := "title"
var buttons := {}
var style_cache := {}
var stars := []
var unlocked_level := 1
var current_level := 1
var score := 0
var total_lines := 0
var board := []
var current_kind := 0
var current_shape := []
var current_pos := Vector2i(4, 0)
var next_queue := []
var piece_bag := []
var held_kind := -1
var hold_used := false
var gravity_elapsed := 0.0
var save_elapsed := 0.0
var elapsed := 0.0
var reduced_motion := false
var music_enabled := true
var sfx_enabled := true
var haptics_enabled := true
var left_handed := false
var tutorial_seen := false
var current_save_available := false
var remove_ads_purchased := false
var remove_ads_product_available := false
var monetization_message := "广告仅在每 3 关后展示一次。"
var admob: Admob
var billing_client: BillingClient
var interstitial_loaded := false
var interstitial_ad_id := ""
var pending_ad_level := 0
var pointer_start := Vector2.ZERO
var pointer_active := false
var pointer_button := false
var last_hard_drop_msec := -1000
var last_back_request_msec := -1000
var piece_locking := false
var audio_player: AudioStreamPlayer
var audio_playback: AudioStreamGeneratorPlayback
var audio_clock := 0.0


func _ready() -> void:
	_apply_android_fullscreen()
	set_process(true)
	_load_progress()
	_new_board()
	_start_music()
	_setup_monetization()
	queue_redraw()


func _setup_monetization() -> void:
	if OS.get_name() != "Android":
		return
	admob = get_node_or_null("Admob") as Admob
	if admob != null:
		admob.initialization_completed.connect(_on_ads_initialized)
		admob.consent_info_updated.connect(_on_ads_consent_info_updated)
		admob.consent_info_update_failed.connect(_on_ads_consent_info_failed)
		admob.consent_form_loaded.connect(_on_ads_consent_form_loaded)
		admob.consent_form_dismissed.connect(_on_ads_consent_form_dismissed)
		admob.interstitial_ad_loaded.connect(_on_interstitial_loaded)
		admob.interstitial_ad_failed_to_load.connect(_on_interstitial_failed_to_load)
		admob.interstitial_ad_dismissed_full_screen_content.connect(_on_interstitial_dismissed)
		admob.interstitial_ad_failed_to_show_full_screen_content.connect(_on_interstitial_failed_to_show)
		admob.update_consent_info()
	billing_client = BillingClient.new()
	add_child(billing_client)
	billing_client.connected.connect(_on_billing_connected)
	billing_client.disconnected.connect(_on_billing_disconnected)
	billing_client.connect_error.connect(_on_billing_connect_error)
	billing_client.query_product_details_response.connect(_on_billing_product_details)
	billing_client.query_purchases_response.connect(_on_billing_purchases)
	billing_client.on_purchase_updated.connect(_on_billing_purchase_updated)
	billing_client.acknowledge_purchase_response.connect(_on_billing_acknowledged)
	billing_client.start_connection()


func _on_ads_consent_info_updated() -> void:
	if admob.is_consent_form_available():
		admob.load_consent_form()
	else:
		admob.initialize()


func _on_ads_consent_info_failed(_error_data: FormError) -> void:
	monetization_message = "无法确认广告同意状态，暂不加载广告。"
	queue_redraw()


func _on_ads_consent_form_loaded() -> void:
	admob.show_consent_form()


func _on_ads_consent_form_dismissed(_error_data: FormError) -> void:
	admob.initialize()


func _on_ads_initialized(_status_data: InitializationStatus) -> void:
	if not remove_ads_purchased:
		admob.load_interstitial_ad()


func _on_interstitial_loaded(ad_info: AdInfo, _response_info: ResponseInfo) -> void:
	interstitial_ad_id = ad_info.get_ad_id()
	interstitial_loaded = true


func _on_interstitial_failed_to_load(_ad_info: AdInfo, _error_data: LoadAdError) -> void:
	interstitial_loaded = false
	interstitial_ad_id = ""


func _on_interstitial_dismissed(_ad_info: AdInfo) -> void:
	interstitial_loaded = false
	interstitial_ad_id = ""
	if pending_ad_level > 0:
		var next_level := pending_ad_level
		pending_ad_level = 0
		_start_level(next_level)
	if not remove_ads_purchased:
		admob.load_interstitial_ad()


func _on_interstitial_failed_to_show(_ad_info: AdInfo, _error_data: AdError) -> void:
	interstitial_loaded = false
	interstitial_ad_id = ""
	if pending_ad_level > 0:
		var next_level := pending_ad_level
		pending_ad_level = 0
		_start_level(next_level)
	if not remove_ads_purchased:
		admob.load_interstitial_ad()


func _advance_to_next_level() -> void:
	var next_level := mini(current_level + 1, unlocked_level)
	if current_level % 3 == 0 and not remove_ads_purchased and interstitial_loaded and admob != null:
		pending_ad_level = next_level
		admob.show_interstitial_ad(interstitial_ad_id)
	else:
		_start_level(next_level)


func _on_billing_connected() -> void:
	billing_client.query_product_details(PackedStringArray([REMOVE_ADS_PRODUCT_ID]), BillingClient.ProductType.INAPP)
	billing_client.query_purchases(BillingClient.ProductType.INAPP)


func _on_billing_disconnected() -> void:
	monetization_message = "Google Play 暂时不可用，可稍后重试。"


func _on_billing_connect_error(_response_code: int, _debug_message: String) -> void:
	monetization_message = "请通过 Google Play 安装后购买或恢复。"
	queue_redraw()


func _on_billing_product_details(response: Dictionary) -> void:
	if int(response.get("response_code", -1)) == BillingClient.BillingResponseCode.OK:
		remove_ads_product_available = not response.get("product_details", []).is_empty()
		monetization_message = "可在 Google Play 查看价格并一次性购买。" if remove_ads_product_available else "去广告商品尚未在 Play Console 启用。"
	else:
		remove_ads_product_available = false
		monetization_message = "去广告商品暂不可用，请稍后重试。"
	queue_redraw()


func _on_billing_purchases(response: Dictionary) -> void:
	if int(response.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		return
	var owned := false
	for purchase in response.get("purchases", []):
		if _is_remove_ads_purchase(purchase):
			owned = true
			_acknowledge_remove_ads(purchase)
	_set_remove_ads_owned(owned)


func _on_billing_purchase_updated(response: Dictionary) -> void:
	if int(response.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		monetization_message = "购买未完成。"
		queue_redraw()
		return
	for purchase in response.get("purchases", []):
		if _is_remove_ads_purchase(purchase):
			_set_remove_ads_owned(true)
			_acknowledge_remove_ads(purchase)


func _is_remove_ads_purchase(purchase: Dictionary) -> bool:
	var purchased := int(purchase.get("purchase_state", -1)) == BillingClient.PurchaseState.PURCHASED
	var owns_product: bool = REMOVE_ADS_PRODUCT_ID in purchase.get("product_ids", PackedStringArray())
	return purchased and owns_product


func _acknowledge_remove_ads(purchase: Dictionary) -> void:
	if not bool(purchase.get("is_acknowledged", false)):
		billing_client.acknowledge_purchase(str(purchase.get("purchase_token", "")))


func _on_billing_acknowledged(response: Dictionary) -> void:
	if int(response.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		monetization_message = "已解锁去广告；Google Play 正在确认订单。"
	queue_redraw()


func _set_remove_ads_owned(owned: bool) -> void:
	remove_ads_purchased = owned
	monetization_message = "已永久去除广告。" if owned else "广告仅在每 3 关后展示一次。"
	if owned:
		interstitial_loaded = false
		interstitial_ad_id = ""
	_save_progress(current_save_available)
	queue_redraw()


func _buy_remove_ads() -> void:
	if billing_client == null or not billing_client.is_ready():
		monetization_message = "请通过 Google Play 安装后购买。"
	elif not remove_ads_product_available:
		monetization_message = "去广告商品暂不可用，请稍后重试。"
	else:
		billing_client.purchase(REMOVE_ADS_PRODUCT_ID)
		monetization_message = "已打开 Google Play 购买确认。"
	queue_redraw()


func _restore_remove_ads() -> void:
	if billing_client == null or not billing_client.is_ready():
		monetization_message = "请通过 Google Play 安装后恢复购买。"
	else:
		billing_client.query_purchases(BillingClient.ProductType.INAPP)
		monetization_message = "正在检查 Google Play 购买记录。"
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_apply_android_fullscreen()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_request()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if page == "play":
			page = "pause"
			_save_progress(true)
			queue_redraw()


func _apply_android_fullscreen() -> void:
	if OS.get_name() == "Android":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _process(delta: float) -> void:
	elapsed += delta
	if page == "play":
		gravity_elapsed += delta
		save_elapsed += delta
		if save_elapsed >= 2.0:
			save_elapsed = 0.0
			_save_progress(true)
		if gravity_elapsed >= _gravity_interval():
			gravity_elapsed = 0.0
			if not _move_piece(0, 1):
				_lock_piece()
	if audio_playback != null and music_enabled:
		_fill_music_buffer()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_pointer_down(event.position)
		else:
			_pointer_up(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if OS.has_feature("mobile"):
			return
		if event.pressed:
			_pointer_down(event.position)
		else:
			_pointer_up(event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_BACK:
			_handle_back_request()
			get_viewport().set_input_as_handled()
		elif page == "play":
			match event.keycode:
				KEY_LEFT: _move_piece(-1, 0)
				KEY_RIGHT: _move_piece(1, 0)
				KEY_DOWN: _soft_drop()
				KEY_UP: _rotate_piece()
				KEY_SPACE: _hard_drop()
				KEY_C: _hold_piece()


func _pointer_down(point: Vector2) -> void:
	if page == "play":
		if _hit_button(point):
			pointer_button = true
			return
		if _board_rect().has_point(point):
			pointer_start = point
			pointer_active = true
			pointer_button = false
			return
	_hit_button(point)


func _pointer_up(point: Vector2) -> void:
	if pointer_button:
		pointer_button = false
		return
	if not pointer_active:
		return
	pointer_active = false
	var travel := point - pointer_start
	if absf(travel.x) > 28.0 and absf(travel.x) > absf(travel.y) * 1.1:
		var count := clampi(int(absf(travel.x) / 38.0), 1, 6)
		for _i in range(count):
			_move_piece(signi(int(travel.x)), 0)
	elif travel.y > 35.0:
		var count := clampi(int(travel.y / 42.0), 1, 8)
		for _i in range(count):
			if not _move_piece(0, 1):
				_lock_piece()
				break
	else:
		_rotate_piece()


func _hit_button(point: Vector2) -> bool:
	for key in buttons.keys():
		if buttons[key].has_point(point):
			_activate(str(key))
			return true
	return false


func _activate(action: String) -> void:
	match action:
		"start":
			if not tutorial_seen:
				page = "tutorial"
			else:
				page = "levels"
		"resume_saved": _continue_saved_game()
		"levels": page = "levels"
		"settings": page = "settings"
		"back_title": page = "title"
		"tutorial_start":
			tutorial_seen = true
			_start_level(current_level)
		"tutorial_skip":
			tutorial_seen = true
			page = "levels"
		"pause": _pause_game()
		"continue": _resume_game()
		"retry":
			if page == "pause":
				page = "confirm_retry"
			else:
				_start_level(current_level)
		"exit_game": _exit_game()
		"confirm_retry_yes": _start_level(current_level)
		"confirm_retry_no": page = "play"; gravity_elapsed = 0.0
		"level_list": page = "levels"
		"next_level": _advance_to_next_level()
		"buy_remove_ads": _buy_remove_ads()
		"restore_remove_ads": _restore_remove_ads()
		"toggle_music": music_enabled = not music_enabled; _set_music_enabled()
		"toggle_sfx": sfx_enabled = not sfx_enabled
		"toggle_haptics": haptics_enabled = not haptics_enabled
		"toggle_motion": reduced_motion = not reduced_motion
		"toggle_hand": left_handed = not left_handed
		"hold": _hold_piece()
		"left": _move_piece(-1, 0)
		"right": _move_piece(1, 0)
		"rotate": _rotate_piece()
		"soft": _soft_drop()
		"hard": _hard_drop()
	if action.begins_with("level_"):
		_start_level(int(action.trim_prefix("level_")))
	_save_progress(page == "play" or page == "pause" or current_save_available)
	queue_redraw()


func _new_board() -> void:
	board.clear()
	for _y in range(ROWS):
		var row := []
		for _x in range(COLS):
			row.append(-1)
		board.append(row)


func _start_level(level: int) -> void:
	current_level = clampi(level, 1, LEVEL_COUNT)
	score = 0
	total_lines = 0
	_new_board()
	piece_bag.clear()
	next_queue.clear()
	held_kind = -1
	hold_used = false
	gravity_elapsed = 0.0
	for _i in range(3):
		next_queue.append(_draw_kind())
	_spawn_next()
	page = "play"
	current_save_available = true
	_play_sfx(430.0, 0.08)
	_save_progress(true)
	queue_redraw()


func _continue_saved_game() -> void:
	var config := ConfigFile.new()
	if config.load("user://progress.cfg") != OK or not bool(config.get_value("session", "available", false)):
		page = "levels"
		return
	current_level = int(config.get_value("session", "level", 1))
	score = int(config.get_value("session", "score", 0))
	total_lines = int(config.get_value("session", "lines", 0))
	board = config.get_value("session", "board", board)
	current_kind = int(config.get_value("session", "kind", 0))
	current_shape = config.get_value("session", "shape", PIECES[0].duplicate())
	current_pos = config.get_value("session", "pos", Vector2i(4, 0))
	next_queue = config.get_value("session", "queue", [])
	piece_bag = config.get_value("session", "bag", [])
	held_kind = int(config.get_value("session", "held", -1))
	hold_used = bool(config.get_value("session", "hold_used", false))
	page = "play"
	queue_redraw()


func _draw_kind() -> int:
	if piece_bag.is_empty():
		piece_bag = [0, 1, 2, 3, 4, 5, 6]
		piece_bag.shuffle()
	return int(piece_bag.pop_back())


func _spawn_next() -> void:
	if next_queue.is_empty():
		next_queue.append(_draw_kind())
	current_kind = int(next_queue.pop_front())
	while next_queue.size() < 3:
		next_queue.append(_draw_kind())
	current_shape = PIECES[current_kind].duplicate()
	current_pos = Vector2i(4, 0)
	hold_used = false
	if not _fits(current_shape, current_pos):
		_finish_level(false)


func _fits(shape: Array, origin: Vector2i) -> bool:
	for cell in shape:
		var x: int = origin.x + cell.x
		var y: int = origin.y + cell.y
		if x < 0 or x >= COLS or y >= ROWS:
			return false
		if y >= 0 and board[y][x] != -1:
			return false
	return true


func _move_piece(dx: int, dy: int) -> bool:
	var candidate := current_pos + Vector2i(dx, dy)
	if _fits(current_shape, candidate):
		current_pos = candidate
		if dy > 0:
			_play_sfx(240.0, 0.025)
		return true
	return false


func _rotate_piece() -> void:
	var rotated := []
	for cell in current_shape:
		rotated.append(Vector2i(-cell.y, cell.x))
	for kick in [0, -1, 1, -2, 2]:
		var candidate := current_pos + Vector2i(kick, 0)
		if _fits(rotated, candidate):
			current_shape = rotated
			current_pos = candidate
			_play_sfx(620.0, 0.07)
			return


func _soft_drop() -> void:
	if page != "play":
		return
	if not _move_piece(0, 1):
		_lock_piece()


func _hard_drop() -> void:
	if page != "play":
		return
	var now := Time.get_ticks_msec()
	if now - last_hard_drop_msec < 180:
		return
	last_hard_drop_msec = now
	var distance := 0
	while distance < ROWS and _fits(current_shape, current_pos + Vector2i(0, 1)):
		current_pos.y += 1
		distance += 1
	_lock_piece()
	_play_sfx(150.0 + distance * 9.0, 0.12)
	queue_redraw()


func _hold_piece() -> void:
	if hold_used:
		return
	var previous := held_kind
	held_kind = current_kind
	if previous < 0:
		_spawn_next()
	else:
		current_kind = previous
		current_shape = PIECES[current_kind].duplicate()
		current_pos = Vector2i(4, 0)
	hold_used = true
	_play_sfx(520.0, 0.08)


func _lock_piece() -> void:
	if page != "play" or piece_locking:
		return
	piece_locking = true
	for cell in current_shape:
		var x: int = current_pos.x + cell.x
		var y: int = current_pos.y + cell.y
		if y < 0:
			_finish_level(false)
			piece_locking = false
			return
		board[y][x] = current_kind
	var cleared := 0
	var y := ROWS - 1
	while y >= 0:
		var full := true
		for x in range(COLS):
			if board[y][x] < 0:
				full = false
				break
		if full:
			board.remove_at(y)
			var row := []
			for _x in range(COLS):
				row.append(-1)
			board.insert(0, row)
			cleared += 1
		else:
			y -= 1
	if cleared > 0:
		total_lines += cleared
		score += LINE_POINTS[cleared] * current_level
		_play_sfx(740.0 + cleared * 130.0, 0.18)
		if haptics_enabled and OS.has_feature("mobile"):
			Input.vibrate_handheld(35 + cleared * 12)
		if not reduced_motion:
			for _i in range(22 + cleared * 10):
				var dot := ColorRect.new()
				dot.color = PALETTE[current_kind]
				dot.size = Vector2(4, 4)
				dot.position = _board_rect().position + Vector2(randf_range(20, _board_rect().size.x - 20), randf_range(40, _board_rect().size.y - 40))
				add_child(dot)
				var tween := create_tween()
				tween.tween_property(dot, "position", dot.position + Vector2(randf_range(-35, 35), randf_range(-80, 30)), 0.34)
				tween.parallel().tween_property(dot, "modulate:a", 0.0, 0.34)
				tween.tween_callback(dot.queue_free)
	_save_progress(true)
	if score >= _goal_score():
		_finish_level(true)
	else:
		_spawn_next()
	piece_locking = false


func _finish_level(won: bool) -> void:
	page = "result"
	if won:
		var result_stars := 1
		if total_lines >= 5:
			result_stars = 2
		if total_lines >= 10:
			result_stars = 3
		stars[current_level - 1] = maxi(stars[current_level - 1], result_stars)
		unlocked_level = maxi(unlocked_level, mini(LEVEL_COUNT, current_level + 1))
		current_save_available = false
		_play_sfx(880.0, 0.28)
	else:
		current_save_available = false
		_play_sfx(110.0, 0.24)
	_save_progress(false)


func _pause_game() -> void:
	if page == "play":
		page = "pause"
		_save_progress(true)


func _handle_back_request() -> void:
	var now := Time.get_ticks_msec()
	if now - last_back_request_msec < 300:
		return
	last_back_request_msec = now
	match page:
		"play": _pause_game()
		"pause": _resume_game()
		"confirm_retry": page = "pause"
		"levels", "settings", "tutorial": page = "title"
		"result": page = "levels"
		"title": get_tree().quit()
	queue_redraw()


func _resume_game() -> void:
	if page == "pause":
		page = "play"
		gravity_elapsed = 0.0
		_save_progress(true)


func _exit_game() -> void:
	_save_progress(true)
	get_tree().quit()


func _goal_score() -> int:
	return 5000 + (current_level - 1) * 15000


func _gravity_interval() -> float:
	var milestones := floori(float(current_level - 1) / 3.0)
	return maxf(0.25, 0.95 * pow(0.91, milestones))


func _save_progress(in_game: bool) -> void:
	var config := ConfigFile.new()
	config.load("user://progress.cfg")
	config.set_value("profile", "unlocked", unlocked_level)
	config.set_value("profile", "stars", stars)
	config.set_value("settings", "motion", reduced_motion)
	config.set_value("settings", "music", music_enabled)
	config.set_value("settings", "sfx", sfx_enabled)
	config.set_value("settings", "haptics", haptics_enabled)
	config.set_value("settings", "left_handed", left_handed)
	config.set_value("settings", "tutorial_seen", tutorial_seen)
	config.set_value("settings", "remove_ads", remove_ads_purchased)
	config.set_value("session", "available", in_game)
	if in_game:
		config.set_value("session", "level", current_level)
		config.set_value("session", "score", score)
		config.set_value("session", "lines", total_lines)
		config.set_value("session", "board", board)
		config.set_value("session", "kind", current_kind)
		config.set_value("session", "shape", current_shape)
		config.set_value("session", "pos", current_pos)
		config.set_value("session", "queue", next_queue)
		config.set_value("session", "bag", piece_bag)
		config.set_value("session", "held", held_kind)
		config.set_value("session", "hold_used", hold_used)
	config.save("user://progress.cfg")


func _load_progress() -> void:
	stars.resize(LEVEL_COUNT)
	stars.fill(0)
	var config := ConfigFile.new()
	if config.load("user://progress.cfg") == OK:
		unlocked_level = clampi(int(config.get_value("profile", "unlocked", 1)), 1, LEVEL_COUNT)
		var stored_stars = config.get_value("profile", "stars", [])
		for i in range(mini(stored_stars.size(), LEVEL_COUNT)):
			stars[i] = int(stored_stars[i])
		reduced_motion = bool(config.get_value("settings", "motion", false))
		music_enabled = bool(config.get_value("settings", "music", true))
		sfx_enabled = bool(config.get_value("settings", "sfx", true))
		haptics_enabled = bool(config.get_value("settings", "haptics", true))
		left_handed = bool(config.get_value("settings", "left_handed", false))
		tutorial_seen = bool(config.get_value("settings", "tutorial_seen", false))
		remove_ads_purchased = bool(config.get_value("settings", "remove_ads", false))
		current_save_available = bool(config.get_value("session", "available", false))


func _board_rect() -> Rect2:
	var size := get_viewport_rect().size
	var tile := minf((size.x - 64.0) / COLS, (size.y - 360.0) / ROWS)
	var board_size := Vector2(tile * COLS, tile * ROWS)
	return Rect2(Vector2((size.x - board_size.x) * 0.5, (size.y - board_size.y) * 0.5 + 8.0), board_size)


func _draw() -> void:
	buttons.clear()
	var size := get_viewport_rect().size
	_draw_background(size)
	match page:
		"title": _draw_title(size)
		"levels": _draw_levels(size)
		"play": _draw_game(size)
		"pause": _draw_game(size); _draw_overlay(size, "已暂停", "进度已保存，可继续或退出游戏。", [["继续", "continue"], ["重试", "retry"], ["关卡", "level_list"], ["退出游戏", "exit_game"]])
		"confirm_retry": _draw_game(size); _draw_overlay(size, "重开本关？", "当前关卡的本局棋盘会重置。", [["确认重开", "confirm_retry_yes"], ["继续游戏", "confirm_retry_no"]])
		"result": _draw_result(size)
		"settings": _draw_settings(size)
		"tutorial": _draw_tutorial(size)


func _draw_background(size: Vector2) -> void:
	for i in range(24):
		var ratio := float(i) / 23.0
		var color := BG.lerp(Color("#17123b"), ratio * 0.62)
		draw_rect(Rect2(0, size.y * ratio, size.x, size.y / 24.0 + 2.0), color)
	var pulse := 0.0 if reduced_motion else sin(elapsed * 0.36) * 0.5 + 0.5
	for i in range(5):
		var x := size.x * (0.12 + float(i) * 0.19) + (0.0 if reduced_motion else sin(elapsed * 0.23 + i) * 12.0)
		var y := size.y * (0.15 + float((i * 7) % 11) / 16.0)
		var radius := 70.0 + float((i * 17) % 45)
		var color: Color = [Color("#15759a"), Color("#563eaa"), Color("#a02c89")][i % 3]
		for layer in range(5, 0, -1):
			var alpha := (0.012 + pulse * 0.01) * (6 - layer)
			draw_circle(Vector2(x, y), radius * float(layer) * 0.46, Color(color.r, color.g, color.b, alpha))
	for i in range(42):
		var x := fposmod(float(i * 91 + 23), size.x)
		var y := fposmod(float(i * 157 + 61) + (0.0 if reduced_motion else elapsed * (4.0 + float(i % 5))), size.y)
		var a := 0.17 + float(i % 5) * 0.045
		draw_circle(Vector2(x, y), 1.0 + float(i % 3) * 0.35, Color(0.55, 0.84, 1.0, a))


func _draw_title(size: Vector2) -> void:
	_draw_text("NEON • PUZZLE QUEST", Rect2(0, 76, size.x, 32), 16, Color("#89cfff"), HORIZONTAL_ALIGNMENT_CENTER)
	_draw_text("方块远征", Rect2(0, 145, size.x, 70), 54, Color("#f2f6ff"), HORIZONTAL_ALIGNMENT_CENTER)
	_draw_text("把每一块，放进星河里", Rect2(0, 214, size.x, 42), 21, Color("#aebcda"), HORIZONTAL_ALIGNMENT_CENTER)
	_draw_hero_piece(size)
	_draw_panel(Rect2(42, size.y * 0.58, size.x - 84, 92), Color("#101a37"), Color("#3c79bc"))
	_draw_text("30 个分数目标关卡", Rect2(48, size.y * 0.594, size.x - 96, 30), 21, Color("#dceaff"), HORIZONTAL_ALIGNMENT_CENTER)
	_draw_text("离线畅玩  ·  本地保存  ·  可一次性去广告", Rect2(48, size.y * 0.63, size.x - 96, 28), 15, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	if current_save_available:
		var saved_button_height := minf(54.0, size.y * 0.065)
		var saved_first_y := size.y * 0.70
		var saved_button_gap := 10.0
		_draw_button(Rect2(70, saved_first_y, size.x - 140, saved_button_height), "继续上次", "resume_saved", true)
		_draw_button(Rect2(70, saved_first_y + saved_button_height + saved_button_gap, size.x - 140, saved_button_height), "开始闯关", "start", false)
		_draw_button(Rect2(70, saved_first_y + (saved_button_height + saved_button_gap) * 2, size.x - 140, saved_button_height), "设置", "settings", false)
	else:
		var title_button_height := minf(58.0, size.y * 0.07)
		var title_first_y := size.y * 0.75
		_draw_button(Rect2(70, title_first_y, size.x - 140, title_button_height), "开始闯关", "start", true)
		_draw_button(Rect2(70, title_first_y + title_button_height + 12, size.x - 140, title_button_height), "设置", "settings", false)
	_draw_text("第 %02d / 30 关已解锁" % unlocked_level, Rect2(0, size.y - 56, size.x, 28), 15, MUTED, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_hero_piece(size: Vector2) -> void:
	var cx := size.x * 0.5
	var cy := size.y * 0.42
	for i in range(7):
		var angle := TAU * float(i) / 7.0 - elapsed * (0.1 if not reduced_motion else 0.0)
		var pos := Vector2(cx + cos(angle) * 114.0, cy + sin(angle) * 72.0)
		_draw_tile(pos, Vector2(31, 31), PALETTE[i], 0.82)
	for i in range(6):
		var alpha := 0.10 + float(i) * 0.025
		draw_arc(Vector2(cx, cy), 56.0 + i * 7.0, 0.0, TAU, 64, Color(0.3, 0.74, 1.0, alpha), 1.0, true)


func _draw_levels(size: Vector2) -> void:
	_draw_header("選擇關卡", "back_title", size)
	_draw_text("達成目標分數即可通關", Rect2(24, 150, size.x - 48, 30), 17, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	var gap := 10.0
	var cell_w := (size.x - 40.0 - gap * 4.0) / 5.0
	var cell_h := minf(76.0, (size.y - 270.0 - gap * 5.0) / 6.0)
	for i in range(LEVEL_COUNT):
		var col := i % 5
		var row := floori(float(i) / 5.0)
		var rect := Rect2(20.0 + col * (cell_w + gap), 220.0 + row * (cell_h + gap), cell_w, cell_h)
		var unlocked := i + 1 <= unlocked_level
		var fill := Color("#172647") if unlocked else Color("#0d142b")
		var border := Color("#2c507e") if unlocked else Color("#232a40")
		_draw_panel(rect, fill, border)
		_draw_text("%02d" % (i + 1), Rect2(rect.position.x, rect.position.y + 10, rect.size.x, 31), 23, Color("#e9f4ff") if unlocked else Color("#626f8b"), HORIZONTAL_ALIGNMENT_CENTER)
		var line := "★".repeat(stars[i]) + "☆".repeat(3 - stars[i])
		_draw_text(line, Rect2(rect.position.x, rect.position.y + 43, rect.size.x, 24), 13, Color("#ffd875") if unlocked else Color("#46506a"), HORIZONTAL_ALIGNMENT_CENTER)
		if unlocked:
			buttons["level_%d" % (i + 1)] = rect
	_draw_button(Rect2(90, size.y - 102, size.x - 180, 54), "返回首页", "back_title", false)


func _draw_game(size: Vector2) -> void:
	_draw_text("第 %02d 关" % current_level, Rect2(22, 22, 148, 36), 23, Color("#f0f6ff"))
	_draw_text("目标  %d" % _goal_score(), Rect2(22, 61, 165, 28), 16, Color("#8c9bbc"))
	_draw_text("%06d" % score, Rect2(size.x - 170, 26, 116, 36), 24, Color("#55eaff"), HORIZONTAL_ALIGNMENT_RIGHT)
	var pause_rect := Rect2(size.x - 48, 25, 32, 32)
	_draw_button(pause_rect, "Ⅱ", "pause", false, 16)
	var board_rect := _board_rect()
	_draw_panel(board_rect.grow(8), Color("#080f24"), Color("#2b4671"))
	var tile := board_rect.size.x / COLS
	for y in range(ROWS):
		for x in range(COLS):
			var cell_rect := Rect2(board_rect.position + Vector2(x * tile, y * tile), Vector2(tile, tile))
			draw_rect(cell_rect, Color(0.22, 0.35, 0.57, 0.18), false, 1.0)
			if board[y][x] >= 0:
				_draw_tile(cell_rect.position + Vector2(1.5, 1.5), Vector2(tile - 3, tile - 3), PALETTE[board[y][x]])
	var ghost_y := current_pos.y
	while _fits(current_shape, Vector2i(current_pos.x, ghost_y + 1)):
		ghost_y += 1
	for cell in current_shape:
		var x: int = current_pos.x + cell.x
		var y: int = current_pos.y + cell.y
		if y >= 0:
			var ghost_rect := Rect2(board_rect.position + Vector2(x, ghost_y + cell.y) * tile + Vector2(2, 2), Vector2(tile - 4, tile - 4))
			draw_rect(ghost_rect, Color(PALETTE[current_kind].r, PALETTE[current_kind].g, PALETTE[current_kind].b, 0.15))
			draw_rect(ghost_rect, Color(PALETTE[current_kind].r, PALETTE[current_kind].g, PALETTE[current_kind].b, 0.48), false, 1.2)
			_draw_tile(board_rect.position + Vector2(x, y) * tile + Vector2(2, 2), Vector2(tile - 4, tile - 4), PALETTE[current_kind])
	_draw_progress_bar(Rect2(20, board_rect.position.y - 30, size.x - 40, 8), float(score) / float(maxi(1, _goal_score())))
	_draw_preview_panels(board_rect, tile)
	if page == "play":
		_draw_controls(size)
	_draw_text("消行 %d   ·   已得 %d / 3 星" % [total_lines, stars[current_level - 1]], Rect2(12, size.y - 151, size.x - 24, 24), 14, MUTED, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_preview_panels(board_rect: Rect2, tile: float) -> void:
	var side_w := maxf(65.0, (get_viewport_rect().size.x - board_rect.size.x) * 0.5 - 16.0)
	var left_rect := Rect2(10, board_rect.position.y + 30, side_w, 94)
	var right_rect := Rect2(get_viewport_rect().size.x - side_w - 10, board_rect.position.y + 30, side_w, 180)
	_draw_panel(left_rect, Color("#111a35"), Color("#283f6a"))
	_draw_text("暂存", Rect2(left_rect.position.x, left_rect.position.y + 8, side_w, 22), 14, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	if held_kind >= 0:
		_draw_mini_piece(held_kind, Vector2(left_rect.position.x + side_w * 0.5, left_rect.position.y + 58), 12)
	_draw_panel(right_rect, Color("#111a35"), Color("#283f6a"))
	_draw_text("接下来", Rect2(right_rect.position.x, right_rect.position.y + 8, side_w, 22), 14, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	for i in range(mini(3, next_queue.size())):
		_draw_mini_piece(int(next_queue[i]), Vector2(right_rect.position.x + side_w * 0.5, right_rect.position.y + 54 + i * 45), 9)


func _draw_mini_piece(kind: int, center: Vector2, unit: float) -> void:
	for cell in PIECES[kind]:
		_draw_tile(center + Vector2(cell.x, cell.y) * unit - Vector2(unit * 0.5, unit * 0.5), Vector2(unit - 1, unit - 1), PALETTE[kind], 0.9)


func _draw_controls(size: Vector2) -> void:
	var gap := 6.0
	var margin := 18.0
	var width := (size.x - margin * 2 - gap * 5) / 6.0
	var y := size.y - 111.0
	var labels := [["暂存", "hold"], ["◀", "left"], ["旋转", "rotate"], ["▶", "right"], ["软降", "soft"], ["硬降", "hard"]]
	if left_handed:
		labels = [["硬降", "hard"], ["软降", "soft"], ["▶", "right"], ["旋转", "rotate"], ["◀", "left"], ["暂存", "hold"]]
	for i in range(labels.size()):
		var rect := Rect2(margin + i * (width + gap), y, width, 58)
		_draw_button(rect, labels[i][0], labels[i][1], labels[i][1] == "hard", 15)


func _draw_result(size: Vector2) -> void:
	_draw_game(size)
	var won := score >= _goal_score()
	var text := "关卡完成！" if won else "再试一次"
	var detail := "目标 %d 分 · 本局 %d 分 · 消除 %d 行" % [_goal_score(), score, total_lines]
	var options := [["下一关", "next_level"], ["重试本关", "retry"], ["关卡列表", "level_list"]] if won else [["重试本关", "retry"], ["关卡列表", "level_list"]]
	if won and current_level == LEVEL_COUNT:
		text = "旅程完成！"
		options = [["再玩最后一关", "retry"], ["关卡列表", "level_list"]]
	var overlay_h := 340.0
	var top := (size.y - overlay_h) * 0.5
	_draw_panel(Rect2(30, top, size.x - 60, overlay_h), Color("#111a35"), Color("#59dfff"))
	_draw_text(text, Rect2(48, top + 30, size.x - 96, 54), 36, Color("#f5f8ff"), HORIZONTAL_ALIGNMENT_CENTER)
	if won:
		var earned := 1
		if total_lines >= 5: earned = 2
		if total_lines >= 10: earned = 3
		_draw_text("★".repeat(earned) + "☆".repeat(3 - earned), Rect2(50, top + 94, size.x - 100, 50), 34, Color("#ffd875"), HORIZONTAL_ALIGNMENT_CENTER)
	_draw_text(detail, Rect2(48, top + 151, size.x - 96, 36), 16, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	for i in range(options.size()):
		_draw_button(Rect2(70, top + 204 + i * 48, size.x - 140, 42), options[i][0], options[i][1], i == 0)


func _draw_overlay(size: Vector2, title: String, detail: String, options: Array) -> void:
	var overlay_height := 170.0 + options.size() * 50.0
	var top := (size.y - overlay_height) * 0.5
	_draw_panel(Rect2(32, top, size.x - 64, overlay_height), Color("#111a35"), Color("#58dfff"))
	_draw_text(title, Rect2(52, top + 30, size.x - 104, 56), 36, Color("#f2f6ff"), HORIZONTAL_ALIGNMENT_CENTER)
	_draw_text(detail, Rect2(52, top + 92, size.x - 104, 42), 17, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	for i in range(options.size()):
		_draw_button(Rect2(70, top + 152 + i * 50, size.x - 140, 43), options[i][0], options[i][1], i == 0)


func _draw_settings(size: Vector2) -> void:
	_draw_header("设置", "back_title", size)
	var rows := [
		["背景音乐", "toggle_music", music_enabled], ["音效", "toggle_sfx", sfx_enabled],
		["震动反馈", "toggle_haptics", haptics_enabled], ["减少动态效果", "toggle_motion", reduced_motion],
		["左手操作布局", "toggle_hand", left_handed]
	]
	for i in range(rows.size()):
		var rect := Rect2(28, 215 + i * 86, size.x - 56, 66)
		_draw_panel(rect, PANEL, Color("#30466f"))
		_draw_text(rows[i][0], Rect2(rect.position.x + 18, rect.position.y + 18, rect.size.x - 90, 30), 19, Color("#e8f0ff"))
		var toggle := Rect2(rect.end.x - 66, rect.position.y + 17, 48, 32)
		_draw_panel(toggle, Color("#267d98") if rows[i][2] else Color("#313b55"), Color("#6bccef"))
		_draw_text("开" if rows[i][2] else "关", toggle, 15, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		buttons[rows[i][1]] = rect
	var purchase_label := "已购买 · 广告已移除" if remove_ads_purchased else "一次性付费去广告"
	_draw_button(Rect2(44, 650, size.x - 88, 54), purchase_label, "owned_remove_ads" if remove_ads_purchased else "buy_remove_ads", true, 17)
	_draw_button(Rect2(44, 718, size.x - 88, 48), "恢复购买", "restore_remove_ads", false, 16)
	_draw_text(monetization_message, Rect2(30, 776, size.x - 60, 32), 13, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_draw_button(Rect2(80, size.y - 108, size.x - 160, 56), "返回首页", "back_title", false)


func _draw_tutorial(size: Vector2) -> void:
	_draw_header("快速上手", "tutorial_skip", size)
	_draw_panel(Rect2(32, 180, size.x - 64, 476), Color("#111a35"), Color("#53cfff"))
	var lines := ["左右滑动：移动方块", "点击棋盘：旋转方块", "向下滑动：加速下落", "暂存：每个方块可换一次", "软降 / 硬降：按钮快速落下", "达到本关目标分数即可通关"]
	for i in range(lines.size()):
		_draw_text("✦  " + lines[i], Rect2(58, 216 + i * 57, size.x - 116, 38), 18, Color("#d5e5ff"))
	_draw_button(Rect2(56, 704, size.x - 112, 58), "开始第一关", "tutorial_start", true)
	_draw_button(Rect2(56, 778, size.x - 112, 50), "以后再看", "tutorial_skip", false)


func _draw_header(title: String, action: String, size: Vector2) -> void:
	_draw_button(Rect2(22, 30, 42, 42), "‹", action, false, 27)
	_draw_text(title, Rect2(78, 30, size.x - 156, 42), 26, Color("#f0f5ff"), HORIZONTAL_ALIGNMENT_CENTER)
	_draw_text("方块远征", Rect2(0, 91, size.x, 28), 14, MUTED, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_tile(pos: Vector2, tile_size: Vector2, color: Color, alpha: float = 1.0) -> void:
	var rect := Rect2(pos, tile_size)
	var glow := Color(color.r, color.g, color.b, 0.13 * alpha)
	draw_rect(rect.grow(3), glow)
	draw_rect(Rect2(rect.position + Vector2(2, 3), rect.size), Color(0.02, 0.03, 0.09, 0.65 * alpha))
	draw_rect(rect, Color(color.r * 0.64, color.g * 0.64, color.b * 0.77, alpha))
	draw_rect(Rect2(rect.position + Vector2(2, 2), Vector2(rect.size.x - 4, maxf(2, rect.size.y * 0.22))), Color(color.r, color.g, color.b, 0.92 * alpha))
	draw_rect(Rect2(rect.position + Vector2(2, rect.size.y - 4), Vector2(rect.size.x - 4, 2)), Color(0.86, 0.94, 1.0, 0.5 * alpha))
	draw_rect(rect, Color(0.72, 0.91, 1.0, 0.6 * alpha), false, 1.0)


func _draw_progress_bar(rect: Rect2, ratio: float) -> void:
	_draw_panel(rect, Color("#141d39"), Color("#263a60"))
	var fill := Rect2(rect.position, Vector2(rect.size.x * clampf(ratio, 0.0, 1.0), rect.size.y))
	draw_rect(fill, Color("#45dfff"))
	draw_rect(Rect2(fill.position, Vector2(fill.size.x, maxf(2, fill.size.y * 0.35))), Color("b3f6ff", 0.54))


func _draw_panel(rect: Rect2, fill: Color, border: Color) -> void:
	var key := "%s|%s" % [fill.to_html(), border.to_html()]
	if not style_cache.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.border_color = border
		style.set_border_width_all(1)
		style.set_corner_radius_all(14)
		style.shadow_color = Color(border.r, border.g, border.b, 0.18)
		style.shadow_size = 7
		style_cache[key] = style
	draw_style_box(style_cache[key], rect)


func _draw_button(rect: Rect2, label: String, action: String, primary: bool, font_size: int = 18) -> void:
	var fill := Color("#17698b") if primary else Color("#172341")
	var edge := Color("#58dbff") if primary else Color("#344b76")
	_draw_panel(rect, fill, edge)
	_draw_text(label, rect, font_size, Color("#f1f8ff"), HORIZONTAL_ALIGNMENT_CENTER)
	buttons[action] = rect


func _draw_text(text: String, rect: Rect2, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := ThemeDB.fallback_font
	var baseline := rect.position.y + (rect.size.y + font_size * 0.72) * 0.5
	draw_string(font, Vector2(rect.position.x, baseline), text, align, rect.size.x, font_size, color)


func _start_music() -> void:
	audio_player = AudioStreamPlayer.new()
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 22050
	stream.buffer_length = 0.7
	audio_player.stream = stream
	add_child(audio_player)
	if music_enabled:
		audio_player.play()
		audio_playback = audio_player.get_stream_playback()


func _set_music_enabled() -> void:
	if audio_player == null:
		return
	if music_enabled:
		audio_player.play()
		audio_playback = audio_player.get_stream_playback()
	else:
		audio_player.stop()
		audio_playback = null


func _fill_music_buffer() -> void:
	var frames := mini(audio_playback.get_frames_available(), 1200)
	for _i in range(frames):
		var t := audio_clock
		var chord_index := floori(fposmod(t, 16.0) / 4.0)
		var roots := [110.0, 130.81, 98.0, 146.83]
		var root: float = roots[chord_index]
		var beat := fposmod(t, 2.0)
		var shimmer := 0.5 + 0.5 * sin(t * 0.72)
		var envelope := 0.55 + 0.45 * sin(PI * beat / 2.0)
		var sample := (sin(TAU * root * t) * 0.023 + sin(TAU * root * 1.5 * t) * 0.012 + sin(TAU * root * 2.0 * t + 0.3) * 0.008) * envelope
		var pluck_note: float = root * [2.0, 2.5, 3.0, 2.0][floori(fposmod(t, 4.0))]
		sample += sin(TAU * pluck_note * t) * exp(-fposmod(t, 0.5) * 3.6) * 0.012 * shimmer
		audio_playback.push_frame(Vector2(sample, sample))
		audio_clock += 1.0 / 22050.0


func _play_sfx(frequency: float, duration: float) -> void:
	if not sfx_enabled:
		return
	var sample_rate := 22050
	var count := int(sample_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in range(count):
		var t := float(i) / sample_rate
		var envelope := exp(-t * 12.0) * minf(1.0, t * 70.0)
		var sample := int(clampf(sin(TAU * frequency * t) * envelope * 11500.0, -32767.0, 32767.0))
		bytes.encode_s16(i * 2, sample)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.data = bytes
	var player := AudioStreamPlayer.new()
	player.stream = stream
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
