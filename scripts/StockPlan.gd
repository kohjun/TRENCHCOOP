extends RefCounted

## One shared physical plan for the generators, display cases, plates and reach.
## The three rows are numbered upwards, columns from the aisle viewer's left.
const ZONES := ["fridge","center","drinks"]
const TIERS := ["low","mid","high"]
const NUM_BAYS := 6
const PER_BAY := 12
const ROW_Y := [.41,1.13,1.85]
const ROW_STEP := [.16,0.,-.16]
const KINDS := ["extra","target","trap_sound","trap_tactile","trap_appearance"]
enum Kind { EXTRA, TARGET, SOUND, TOUCH, LOOK }


static func pitch(bay: int) -> float:
	return .72 if bay < 2 else .64


static func plate_center(bay: int) -> Vector3:
	var side := -1. if bay % 2 == 0 else 1.
	if bay < 2:
		return Vector3(-4.5 + side*1.48, .1, -7.90)
	return Vector3(-2.50 if bay < 4 else 3.30, .1, -4.1+side*1.28)


static func plate_size(bay: int) -> Vector2:
	return Vector2(2.88,1.12) if bay < 2 else Vector2(2.52,2.10)


static func on_plate(point: Vector3,bay: int) -> bool:
	var local := point - plate_center(bay)
	var extent := plate_size(bay)*.5
	if bay < 2:
		return absf(local.x) <= extent.x and absf(local.z) <= extent.y
	return absf(local.z) <= extent.x and absf(local.x) <= extent.y


static func stand(bay: int, col: int) -> Vector3:
	return plate_center(bay) + (Vector3.RIGHT if bay < 2 else Vector3.BACK)*pitch(bay)*(col-1.5)


static func slot(bay: int,row: int,col: int) -> Vector3:
	var pos := stand(bay,col)
	pos.y = ROW_Y[row]
	if bay < 2:
		pos.z = -9.16 + ROW_STEP[row]
	else:
		pos.x += 1.89 - ROW_STEP[row]
	return pos


static func _shuffle(entries: Array, rng: RandomNumberGenerator) -> void:
	# Never consume the global random stream: the host and both guests rebuild
	# the same neutral shelf addresses from a single layout seed.
	for i in range(entries.size()-1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: int = entries[i]
		entries[i] = entries[j]
		entries[j] = tmp


# Each package line has four genuinely different recipes. One row per line,
# two bays per department. Keep the physical SKU separate from this run's clues.
const Grocery = preload("res://scripts/GroceryCatalog.gd")
const CATALOG = Grocery.ITEMS
const PAIRS = Grocery.CLOSE_PAIRS
const Wrap = preload("res://scripts/WrapCatalog.gd")
# One recipe per brand is on Head's list. For each row the first two
# variants are the listed flavor and its neighbor. Both feel identical.
# Each of the four tactile codes occurs three times in the bay. Only one
# listed recipe in each of three bays can match the requested feel.
const TOUCH_GRID := [[0,0,1,3], [1,1,2,3], [2,2,0,3]]


# A print run is independent of the permanent flavor/souvenir ID. The two
# low bits select the added ingredient (side) and batch (back) respectively.
static func lot(run: int) -> int:
	return Wrap.LOTS[run >> 2][run & 1]


static func recipe(run: int) -> String:
	var brand := run >> 2
	return "%s/%s/%02d" % [CATALOG[brand*4].brand,Wrap.EXTRAS[brand][(run >> 1) & 1],lot(run)]


static func print_path(run: int, face: String) -> String:
	var option := (run & 1) if face == "back" else ((run >> 1) & 1)
	return "res://assets/wraps/%s_%02d_%d.png" % [face,run >> 2,option]


static func draw_sku(rng: RandomNumberGenerator) -> int:
	return rng.randi_range(0,CATALOG.size()-1)


static func _touch_groups(rng: RandomNumberGenerator,touch: int) -> Array:
	# Each of the three plausible racks has two listed flavors that miss
	# by a single sensation. Their distribution cannot reveal the right rack.
	# Pair each with its complement so all eight feels occur nine times.
	var groups := []
	for pair in 3:
		var bits := [1,2,4]
		_shuffle(bits,rng)
		var first := [touch,touch ^ bits[0],touch ^ bits[1]]
		var pool := range(8)
		for code in first:
			pool.erase(code)
		_shuffle(pool,rng)
		first.append(pool.pop_back())
		if pair == 0:
			# Reserve the third single-property miss for another visible twin.
			var spare: int = touch ^ bits[2]
			if first[3] == spare:
				first[3] = pool[2]
			else:
				pool[pool.find(spare)] = pool[2]
			pool[2] = spare
		groups.append(first)
		groups.append(pool)
	return groups


static func partner(sku: int) -> int:
	var line := floori(sku/4.)
	var pair: Array = PAIRS[line]
	var local := sku%4
	var total: int = pair[0]+pair[1]
	return line*4 + (total-local if local in pair else 6-total-local)


static func _flavors(family: int, requested: int, rng: RandomNumberGenerator) -> Array:
	var pool := range(family*4,family*4+4)
	_shuffle(pool,rng)
	var first: int = requested if requested in pool else pool[0]
	var second := partner(first)
	pool.erase(first)
	pool.erase(second)
	return [first,second,pool[0],pool[1]]


# Both plates must have a package that passes the other two checks.
# Use a deterministic subsequence so every peer sees the same two bays.
static func rehearsal(rng: RandomNumberGenerator) -> Dictionary:
	var first := rng.seed
	for attempt in 257:
		# Seed 4 is the tested fallback for a pathological stream.
		rng.seed = first + attempt if attempt < 256 else 4
		if draw_sku(rng) >= 2*PER_BAY:
			continue
		rng.seed = first + attempt if attempt < 256 else 4
		var plan := roll(rng,true)
		plan.items.resize(2*PER_BAY)
		if not plan.items.any(func(p): return p.kind == Kind.SOUND):
			continue
		plan.lists.resize(2)
		return plan
	assert(false,"No valid practice order")
	return {}


static func roll(rng: RandomNumberGenerator, training := false) -> Dictionary:
	# The route planner uses the first draw to choose three different aisles.
	var requested := draw_sku(rng)
	# Use a separate stream so the existing rack assignments, routes and
	# physical slots stay reproducible when the artwork changes.
	var press := RandomNumberGenerator.new()
	press.seed = rng.state
	var families := []
	for zone in 3:
		var department := range(zone*6,zone*6+6)
		_shuffle(department,rng)
		families.append_array(department)
	var shelf := families.find(floori(requested/4.))
	var target_bay := floori(shelf/3.)
	var bays := range(NUM_BAYS)
	bays.erase(target_bay)
	_shuffle(bays,rng)
	bays.push_front(target_bay)
	# Every rack carries all six packing sounds, twice each. The sound
	# follows a pair of products, never a location or the pressure mat.
	var sounds := range(6)
	_shuffle(sounds,rng)
	var accent := RandomNumberGenerator.new()
	accent.seed = press.state
	# Logical twin pairs are row * 2 + pair. Three sound matches pass
	# sight (0,2,4), three pass touch (both twins of 0, one of 5).
	var match_pairs := [0,2,5,4,1,3]
	if training and bays[2] < 2:
		match_pairs[2] = 2
	var lists := []
	lists.resize(NUM_BAYS)
	var touch := rng.randi_range(0,7)
	var groups := _touch_groups(rng,touch)
	var items := []
	items.resize(CATALOG.size())
	for i in NUM_BAYS:
		var bay: int = bays[i]
		var feels: Array = groups[(i%3)*2 + (1 if i>=3 else 0)]
		var packing := sounds.slice(1)
		_shuffle(packing,accent)
		packing.insert(match_pairs[i],sounds[0])
		var sheet := []
		var rows := [0,1,2]
		_shuffle(rows,rng)
		if i == 0:
			rows.erase(shelf%3)
			rows.push_front(shelf%3)
		for r in 3:
			var row: int = rows[r]
			var family: int = families[bay*3+row]
			# Neighboring editions of the same brand are sold in pairs. Shuffle
			# both pairs and both sides independently of the order.
			var variants := _flavors(family,requested,rng)
			var run := family*4 + press.randi_range(0,3)
			var difference := 1 << press.randi_range(0,1)
			var runs := [run,run ^ difference,run ^ (3-difference),run ^ 3]
			sheet.append(run)
			var left := [0,1]
			var right := [2,3]
			_shuffle(left,rng)
			_shuffle(right,rng)
			var cols := left+right if rng.randi_range(0,1) else right+left

			for k in 4:
				var sense: int = feels[TOUCH_GRID[r][k]]
				var insert: int = packing[r*2+(k >> 1)]
				var kind := Kind.EXTRA
				if k == 0 and sense == touch:
					kind = Kind.TARGET if insert == sounds[0] else Kind.SOUND
				elif insert == sounds[0] and k == 0:
					kind = Kind.TOUCH
				elif insert == sounds[0] and sense == touch:
					kind = Kind.LOOK
				items[bay*PER_BAY+row*4+cols[k]] = {
					"sku":variants[k],"print_run":runs[k],"feel":sense,"kind":kind,
					"echo_id":insert}
		# The order of coupons must not reveal a row or the correct product.
		_shuffle(sheet,rng)
		lists[bay] = sheet
	return {"items":items,"lists":lists}
