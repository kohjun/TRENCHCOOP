extends Node

# Runs offline. The only socket is an ENet host bound to 127.0.0.1.
const Route = preload("res://scripts/InternetInvite.gd")
const Bridge = preload("res://scripts/SteamRooms.gd")
var failed := false
var calls := 0
var received := []


class FakeRouter:
	var calls := []
	var address := "8.8.4.4"
	var refused := false

	func is_valid_gateway() -> bool:
		return true

	func query_external_address() -> String:
		return address

	func add_port_mapping(external: int, internal: int, _name: String, protocol: String, duration: int) -> int:
		calls.append(["add",external,internal,protocol,duration])
		return 1 if refused else 0

	func delete_port_mapping(external: int, protocol: String) -> int:
		calls.append(["delete",external,protocol])
		return 0


# Match GodotSteam's external method names verbatim.
# gdlint: disable=function-name
class FakeSteam:
	signal join_requested(id: int, user: int)
	signal lobby_created(result: int, id: int)
	signal lobby_joined(id: int, permissions: int, locked: bool, result: int)
	var actions := []
	var data := ""

	func getSteamID() -> int:
		return 90

	func getAppID() -> int:
		return 1

	func createLobby(visibility: int, count: int) -> void:
		actions.append(["new",visibility,count])
		lobby_created.emit(1,99)
		lobby_joined.emit(99,0,false,1)

	func setLobbyData(id: int, key: String, code: String) -> bool:
		data = code
		return id == 99 and key == Bridge.FIELD

	func getLobbyData(_id: int, _key: String) -> String:
		return data

	func getLobbyOwner(_id: int) -> int:
		return 18

	func joinLobby(id: int) -> void:
		lobby_joined.emit(id,0,false,1)

	func setLobbyJoinable(id: int, value: bool) -> void:
		actions.append(["open",id,value])

	func leaveLobby(id: int) -> void:
		actions.append(["leave",id])

	func activateGameOverlayInviteDialog(id: int) -> void:
		actions.append(["overlay",id])
# gdlint: enable=function-name


func check(value: bool, key: String) -> void:
	calls += 1
	if not value:
		failed = true
		push_error("FAIL " + key)


func drain(route) -> void:
	var deadline := Time.get_ticks_msec() + 3000
	while route._worker != null and Time.get_ticks_msec() < deadline:
		route.poll()
		OS.delay_msec(1)
	check(route._worker == null,"worker finished")


func _ready() -> void:
	if DisplayServer.get_name() != "headless" or not NetworkManager._loopback:
		get_tree().quit(1)
		return
	var net := NetworkManager
	check(not net.steam.available and net.host_game(36821,"Host",0,true) == ERR_UNAVAILABLE,"no Steam dependency")
	check(net.host_game(36821,"Host") == OK,"ENet fallback")
	check(net.open_internet() == ERR_UNAVAILABLE,"offline session may not change real router")
	for bad in ["", "::1","0.0.0.0","127.0.0.1","100.77.0.3","192.168.1.1","10.2.3.4","172.20.4.6","192.0.2.4","225.1.2.3"]:
		check(not Route.usable_ipv4(bad),"public guard " + bad)
	var route := net.internet
	var fake := FakeRouter.new()
	var discovery := func(): return fake
	check(route.request(36821,discovery)==OK and route.request(36821,discovery)==ERR_BUSY,"one request")
	drain(route)
	var port := route.port
	check(fake.calls==[["add",port,36821,"UDP",3600]],"only temporary game port")
	check(net.internet_invite()=="TC1|8.8.4.4|%d|%s" % [port,net.room_code],"external invite")
	check(net.invite_string()=="TC1|127.0.0.1|36821|"+net.room_code,"LAN invite retained")
	route._next_renewal = 0
	route.poll()
	drain(route)
	check(fake.calls.size()==2 and fake.calls[0]==fake.calls[1],"renew same lease")
	net.leave_session()
	drain(route)
	check(route.state==Route.State.OFF and fake.calls.back()==["delete",port,"UDP"],"release on leave")
	check(net.internet_invite().is_empty(),"expired invitation")
	var previous := "TC1|127.0.0.1|36821|ABC123"
	check(net.join_game(previous)==OK,"local guest attempt")
	net._on_connection_failed()
	check(net.is_solo and net.retry_invite==previous,"offer explicit retry on timeout")
	net.leave_session()
	check(net.retry_invite.is_empty(),"forget guest credentials on exit")
	route.request(36821,discovery)
	route.finish()
	check(fake.calls.size()==5 and fake.calls.back()[0]=="delete","cancel during discovery")
	fake.address = "100.64.1.3"
	route.request(36821,discovery)
	drain(route)
	check(route.message=="address" and fake.calls.size()==5,"no forwarding behind carrier NAT")
	fake.address = "8.8.4.4"
	fake.refused = true
	route.request(36821,discovery)
	drain(route)
	route.finish()
	check(fake.calls.size()==6 and fake.calls.back()[0]=="add","never remove refused mapping")
	route.request(36821,func(): return null)
	drain(route)
	check(route.message=="router","no compatible device")
	var bridge := Bridge.new()
	var service := FakeSteam.new()
	check(bridge.attach(service),"optional bridge API")
	bridge.requested.connect(func(id): received.append(id))
	bridge.admitted.connect(func(owner,code): received.append([owner,code]))
	bridge.host("ABC123")
	bridge.invite()
	bridge.set_joinable(false)
	bridge.close()
	check(service.actions==[["new",0,3],["overlay",99],["open",99,false],["leave",99]],"private lobby lifecycle")
	service.join_requested.emit(99,18)
	bridge.join(99)
	check(received == [99,[18,"ABC123"]],"overlay request and private lobby metadata")
	bridge.close()
	check(bridge.launch_lobby(PackedStringArray(["+connect_lobby","99"]))==99,"cold launch")
	check(bridge.launch_lobby(PackedStringArray(["+connect_lobby","-2"]))==0,"invalid lobby")
	bridge.close()
	service.lobby_joined.emit(99,0,false,1)
	check(bridge.lobby==0 and received.size()==2,"ignore late Steam callbacks")
	if not failed:
		print("PASS OnlineInvites checks=",calls," mock Steam and router, local ENet only")
	get_tree().quit(1 if failed else 0)
