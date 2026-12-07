extends GdToolsTest


func test_a_missing_host_stays_quiet() -> void:
	var port := HudPort.new(null)
	assert_false(port.alive(), "a missing host looked alive")
	assert_false(port.paused(), "a missing host claimed to be paused")
	assert_false(port.touch(), "a missing host claimed touch")
	assert_eq(port.chrome_scale(), 1.0, "a missing host invented a chrome scale")
	assert_null(port.hud_layer(), "a missing host invented a hud layer")
	assert_false(port.hud_visible(), "a missing hud layer read as shown")
	port.set_hud_visible(true)
	assert_null(port.select_layer(), "a missing host invented a select layer")
	port.set_select_visible(false)
	assert_false(port.select_open(), "a missing host claimed the select was open")
	port.clear_select()
	port.set_paused(true)
	var menu := MenuPort.new(null)
	assert_null(menu.menus(), "a missing host invented menus")
	assert_null(menu.wiki(), "a missing host invented an encyclopedia")
	assert_false(menu.shell_active(), "a missing host claimed an active shell")
	menu.close_menus(true)
	menu.open_menu()
	menu.ask_quit()


func test_a_bare_host_answers_the_quiet_defaults() -> void:
	var port := HudPort.new(RefCounted.new())
	assert_true(port.alive(), "a live host read as dead")
	assert_false(port.paused(), "a bare host claimed to be paused")
	assert_false(port.touch(), "a bare host claimed touch")
	assert_eq(port.chrome_scale(), 1.0, "a bare host invented a chrome scale")
	assert_null(port.hud_layer(), "a bare host invented a hud layer")
	assert_false(port.hud_visible(), "a missing hud layer read as shown")
	port.set_hud_visible(true)
	assert_null(port.select_layer(), "a bare host invented a select layer")
	port.set_select_visible(true)
	assert_false(port.select_open(), "a bare host claimed the select was open")
	port.clear_select()
	port.set_paused(true)


func test_a_freed_host_is_not_alive() -> void:
	var node := Node.new()
	add_child(node)
	var port := HudPort.new(node)
	assert_true(port.alive(), "a node host was not alive")
	remove_child(node)
	node.free()
	assert_false(port.alive(), "a freed host still looked alive")
	assert_false(port.paused(), "a freed host still reported pause")
	assert_eq(port.chrome_scale(), 1.0, "a freed host still reported a scale")
	assert_false(port.hud_visible(), "a freed host still reported a hud")


func test_the_chrome_port_reads_and_writes_the_match_shell() -> void:
	var host := _Host.new()
	var hud := Control.new()
	var select := Control.new()
	add_child(hud)
	add_child(select)
	hud.visible = true
	select.visible = false
	host.paused = true
	host.touch = true
	host.chrome_scale = 1.5
	host.select_open = true
	host.hud_layer = hud
	host.sel_layer = select
	var port := HudPort.new(host)
	assert_true(port.paused(), "pause did not read through")
	assert_true(port.touch(), "touch did not read through")
	assert_eq(port.chrome_scale(), 1.5, "the chrome scale did not read through")
	assert_eq(port.hud_layer(), hud, "the hud layer did not read through")
	assert_true(port.hud_visible(), "a shown hud layer read as hidden")
	port.set_hud_visible(false)
	assert_false(hud.visible, "hiding the hud left the layer up")
	assert_false(port.hud_visible(), "the hud still read as shown")
	assert_eq(port.select_layer(), select, "the select layer did not read through")
	assert_true(port.select_open(), "an open select read as closed")
	port.set_select_visible(true)
	assert_true(select.visible, "showing select left the layer hidden")
	port.clear_select()
	assert_false(host.select_open, "clear select left the flag set")
	port.set_paused(false)
	assert_false(host.paused, "unpausing left the flag set")
	hud.queue_free()
	select.queue_free()


func test_the_menu_port_drives_menus_wiki_and_the_shell() -> void:
	var host := _Host.new()
	var menus := _Menus.new()
	var shell := _Shell.new()
	var wiki := RefCounted.new()
	menus.shell = shell
	host.menus = menus
	host.wiki_host = wiki
	var menu := MenuPort.new(host)
	assert_eq(menu.menus(), menus, "the menu port did not read menus")
	assert_eq(menu.wiki(), wiki, "the menu port did not read the encyclopedia")
	assert_false(menu.shell_active(), "a dark shell read as active")
	shell.on = true
	assert_true(menu.shell_active(), "an active shell read as dark")
	menu.close_menus(true)
	assert_true(menus.closed, "close did not reach the menus")
	assert_true(menus.kept, "close dropped the keep-music flag")
	menu.open_menu()
	assert_true(menus.opened, "open did not reach the menus")
	menu.ask_quit()
	assert_true(menus.quit, "quit did not reach the menus")
	menus.shell = null
	assert_false(menu.shell_active(), "a missing shell read as active")


func test_the_menu_port_stays_quiet_without_a_shell() -> void:
	var host := _Host.new()
	var menu := MenuPort.new(host)
	assert_null(menu.menus(), "an empty host invented menus")
	assert_null(menu.wiki(), "an empty host invented an encyclopedia")
	assert_false(menu.shell_active(), "an empty host claimed an active shell")
	menu.close_menus(false)
	menu.open_menu()
	menu.ask_quit()
	host.menus = RefCounted.new()
	assert_false(MenuPort.new(host).shell_active(), "menus without a shell read as active")


func test_the_match_port_shares_the_host_door() -> void:
	var dead := MatchPort.new(null)
	assert_false(dead.alive(), "a missing match host looked alive")
	assert_eq(dead.home_id(), "", "a missing match host invented a home id")
	assert_eq(dead.away_id(), "", "a missing match host invented an away id")
	var host := _Host.new()
	host.home_id = "ENG-MUN1"
	host.away_id = "ENG-MCI1"
	host.seeded = 4
	var door := MatchPort.new(host)
	assert_true(door.alive(), "the match port lost its host")
	assert_eq(door.home_id(), "ENG-MUN1", "the home id did not read through")
	assert_eq(door.away_id(), "ENG-MCI1", "the away id did not read through")
	assert_null(door.engine(), "a host without an engine invented one")
	assert_null(door.prematch(), "a host without a briefing invented one")
	door.set_teams("A", "B")
	assert_eq(host.home_id, "A", "set teams did not write the home id")
	assert_eq(host.away_id, "B", "set teams did not write the away id")
	assert_gt(host.seeded, 4, "set teams did not bump the seed")
	var bare := MatchPort.new(RefCounted.new())
	assert_true(bare.alive(), "a bare match host looked dead")
	assert_eq(bare.home_id(), "", "a bare match host invented a home id")
	bare.set_teams("A", "B")
	assert_false(bare.match_started(), "a bare match host claimed a started match")


class _Host extends RefCounted:
	var paused := false
	var touch := false
	var chrome_scale := 1.0
	var select_open := false
	var hud_layer: Object = null
	var sel_layer: Object = null
	var menus: Object = null
	var wiki_host: Object = null
	var home_id := ""
	var away_id := ""
	var seeded := 0


class _Menus extends RefCounted:
	var shell: Object = null
	var closed := false
	var opened := false
	var quit := false
	var kept := false

	func close(keep_music: bool = false) -> void:
		closed = true
		kept = keep_music

	func open_menu() -> void:
		opened = true

	func ask_quit() -> void:
		quit = true


class _Shell extends RefCounted:
	var on := false

	func active() -> bool:
		return on
