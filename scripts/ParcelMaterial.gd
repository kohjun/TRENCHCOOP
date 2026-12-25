extends RefCounted

## Physical differences between permanent SKUs. The wrapping, temperature and
## load of today's delivery are applied separately from these recipe properties.
## Row = family of four, in GroceryCatalog order. The final four numbers are
## the fill of each flavour, not a function of the item's address or target.
##             shell, sound, hardness, bounce, grain, tack, viscosity, inertia, fills
const STOCK := [
	["paper",   0, .52,.38,.24,.12,.16,.61, [.92,.83,.75,.88]], # milk
	["plastic", 1, .40,.64,.13,.08,.72,.48, [.91,.77,.71,.84]], # yogurt
	["paper",   1, .78,.26,.37,.16,.95,.69, [.85,.94,.89,.79]], # ice cream
	["film",    3, .48,.51,.21,.58,.81,.44, [.83,.66,.79,.90]], # cheese
	["plastic", 1, .22,.93,.19,.20,.62,.37, [.72,.86,.77,.91]], # custard
	["foil",    3, .58,.12,.46,.31,.89,.64, [.94,.85,.76,.90]], # butter
	["foil",    3, .09,.72,.72,.09,.06,.12, [.45,.59,.34,.52]], # chips
	["paper",   2, .32,.29,.76,.16,.22,.34, [.79,.56,.68,.87]], # cereal
	["metal",   2, .96,.18,.23,.06,.14,.74, [.69,.88,.75,.58]], # biscuits
	["film",    2, .19,.86,.18,.82,.56,.45, [.52,.76,.68,.84]], # gummies
	["film",    3, .43,.24,.92,.21,.12,.18, [.81,.72,.64,.91]], # noodles
	["foil",    3, .82,.17,.44,.35,.83,.38, [.92,.86,.78,.97]], # chocolate
	["metal",   0, .86,.44,.13,.07,.10,.66, [.78,.90,.82,.72]], # soda
	["plastic", 0, .60,.71,.32,.11,.36,.69, [.88,.73,.94,.80]], # juice
	["glass",   1, .99,.09,.05,.04,.92,.96, [.67,.82,.74,.93]], # preserves
	["plastic", 0, .49,.52,.43,.10,.15,.95, [.82,.66,.77,.94]], # lemonade
	["glass",   0, .99,.07,.06,.03,.17,.87, [.79,.92,.84,.73]], # cola
	["paper",   0, .41,.56,.60,.16,.08,.41, [.87,.76,.69,.93]], # iced tea
]


static func for_sku(sku: int) -> Dictionary:
	assert(sku >= 0 and sku < STOCK.size()*4)
	var row: Array = STOCK[sku >> 2]
	var fill: float = row[8][sku & 3]
	# Full packs resist the palms. A larger air gap gives the contents more travel.
	var load := fill - .75
	return {"shell":row[0], "timbre":row[1], "fill":fill,
		"hardness":clampf(row[2]+load*.31,.04,1.),
		"rebound":clampf(row[3]+load*.18,.04,.97),
		"grit":row[4], "adhesion":row[5], "viscosity":row[6],
		"inertia":clampf(row[7]+load*.47,.06,1.)}
