extends RefCounted

## Optional GodotSteam bridge. The regular Godot executable has no Steam
## classes. A Steam distribution supplies its own App ID, GodotSteam and
## SteamMultiplayerPeer, with steam/initialization/initialize_on_startup.
signal requested(lobby: int)
signal opened
signal admitted(owner: int, code: String)
signal failed

const FIELD := "trenchcoop_v1"
const PRIVATE := 0
var available := false
var lobby := 0
var _api: Object
var _joining := 0
var _creating := false
var _key := ""
var _deadline := 0
var _callbacks := false


func setup() -> void:
	if not Engine.has_singleton("Steam") or not ClassDB.can_instantiate("SteamMultiplayerPeer"):
		return
	if not ProjectSettings.get_setting("steam/initialization/initialize_on_startup",false):
		return
	var service := Engine.get_singleton("Steam")
	if not attach(service):
		return
	_callbacks = not ProjectSettings.get_setting("steam/initialization/embed_callbacks",false)
	if service.has_method("initRelayNetworkAccess"):
		service.call("initRelayNetworkAccess")


func attach(service: Object) -> bool:
	for method in ["getSteamID","getAppID","createLobby","leaveLobby","joinLobby","getLobbyOwner",
			"getLobbyData","setLobbyData","setLobbyJoinable","activateGameOverlayInviteDialog"]:
		if not service.has_method(method):
			return false
	for event in ["join_requested","lobby_joined","lobby_created"]:
		if not service.has_signal(event):
			return false
	if int(service.call("getAppID")) <= 0 or int(service.call("getSteamID")) <= 0:
		return false
	_api = service
	_api.connect("join_requested",_on_request)
	_api.connect("lobby_created",_on_created)
	_api.connect("lobby_joined",_on_joined)
	available = true
	return true


static func launch_lobby(args: PackedStringArray) -> int:
	var i := args.find("+connect_lobby")
	if i < 0 or i+1 >= args.size():
		return 0
	var key := args[i+1]
	if not key.is_valid_int() or str(key.to_int()) != key:
		return 0
	return maxi(0,key.to_int())


func poll() -> void:
	if _callbacks and _api.has_method("run_callbacks"):
		_api.call("run_callbacks")
	if _deadline != 0 and Time.get_ticks_msec() >= _deadline:
		close()
		failed.emit()


func _on_request(id: int, _inviter: int) -> void:
	if id > 0:
		requested.emit(id)


func make_peer(owner := 0) -> MultiplayerPeer:
	if not available:
		return null
	var peer := ClassDB.instantiate("SteamMultiplayerPeer") as MultiplayerPeer
	if peer == null or not peer.has_method("create_client") or not peer.has_method("create_host"):
		return null
	var err: int = peer.call("create_host",0) if owner == 0 else peer.call("create_client",owner,0)
	if err != OK:
		peer.close()
		return null
	return peer


func host(code: String) -> void:
	_key = code
	_creating = true
	_deadline = Time.get_ticks_msec()+12000
	_api.call("createLobby",PRIVATE,3)


func join(id: int) -> void:
	_joining = id
	_deadline = Time.get_ticks_msec()+12000
	_api.call("joinLobby",id)


func _on_created(result: int, id: int) -> void:
	if not _creating:
		if result == 1 and id > 0 and id != lobby:
			_api.call("leaveLobby",id)
		return
	_creating = false
	_deadline = 0
	if result != 1 or id <= 0:
		failed.emit()
		return
	lobby = id
	if not _api.call("setLobbyData",id,FIELD,_key):
		close()
		failed.emit()
		return
	opened.emit()


func _on_joined(id: int, _permissions: int, _locked: bool, result: int) -> void:
	if id != _joining or id <= 0:
		if not _creating and result == 1 and id > 0 and id != lobby:
			_api.call("leaveLobby",id)
		return
	_deadline = 0
	_joining = 0
	if result != 1:
		failed.emit()
		return
	lobby = id
	var owner := int(_api.call("getLobbyOwner",id))
	var code := str(_api.call("getLobbyData",id,FIELD))
	if owner <= 0 or owner == int(_api.call("getSteamID")) or code.length() != 6:
		close()
		failed.emit()
		return
	admitted.emit(owner,code)


func set_joinable(allowed: bool) -> void:
	if lobby and not _key.is_empty():
		_api.call("setLobbyJoinable",lobby,allowed)


func invite() -> void:
	if lobby and not _key.is_empty():
		# The player chooses their friends in the Steam overlay.
		_api.call("activateGameOverlayInviteDialog",lobby)


func close() -> void:
	_deadline = 0
	_joining = 0
	_creating = false
	_key = ""
	if lobby:
		_api.call("leaveLobby",lobby)
		lobby = 0
