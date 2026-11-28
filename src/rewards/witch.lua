-- Old Mother Hex's rewards: Bottomless Brew (a random helpful potion that
-- refills itself), Hexbane Talisman (harmful effects can't take hold).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local C = core.colorize
local tex, tt = hb.item_tex, hb.item_tt

local BREW = M .. "bottomless_brew"
local TALISMAN = M .. "hexbane_talisman"

------------------------------------------------------------------------
-- Bottomless Brew.
------------------------------------------------------------------------

local BLESSINGS = {
	{"swiftness", 2, 90, S("Swiftness II")},
	{"strength", 1, 90, S("Strength")},
	{"regeneration", 1, 30, S("Regeneration")},
	{"fire_resistance", 1, 90, S("Fire Resistance")},
	{"night_vision", 1, 90, S("Night Vision")},
	{"water_breathing", 1, 90, S("Water Breathing")},
	{"leaping", 2, 90, S("Leaping II")},
	{"haste", 2, 90, S("Haste II")},
	{"resistance", 1, 90, S("Resistance")},
	{"absorption", 2, 90, S("Absorption II")},
}

local function drink(itemstack, user)
	if not hb.ready_to_use(itemstack, user) then
		return itemstack
	end
	local b = BLESSINGS[math.random(#BLESSINGS)]
	hb.effect(user, b[1], b[2], b[3])
	hb.sound("mcl_potions_drinking", user, 1, 1, 12)
	hb.burst(vector.offset(user:get_pos(), 0, 1, 0), {texture = "mcl_particles_effect.png^[colorize:#7b2fbe:200",
		amount = 16, radius = 0.4, speed = 1, up = 2, size = 2})
	hb.actionbar(user, S("The brew tastes of @1.", b[4]), "light_purple")
	return hb.recharge(itemstack, user, 45)
end

local on_use, on_secondary_use, on_place = hb.use_handlers(drink)

core.register_tool(BREW, {
	description = S("Bottomless Brew") .. "\n"
		.. tt(S("Use: drink a random helpful potion (90 s)")) .. "\n"
		.. C("#aaaaaa", S("Refills in 45 seconds")),
	_doc_items_longdesc = S("Old Mother Hex's favourite flask. Nobody knows what's in it, least of all the drinker, but it's always good."),
	inventory_image = tex("bottomless_brew"),
	stack_max = 1,
	groups = {tool = 1, hb_reward = 1},
	on_use = on_use,
	on_secondary_use = on_secondary_use,
	on_place = on_place,
})
hb.rechargeable[BREW] = true

------------------------------------------------------------------------
-- Hexbane Talisman.
------------------------------------------------------------------------

core.register_craftitem(TALISMAN, {
	description = S("Hexbane Talisman") .. "\n"
		.. tt(S("While carried: poison, withering, slowness, weakness, nausea, blindness, darkness, hunger and levitation can't touch you")),
	_doc_items_longdesc = S("Old Mother Hex wore it against other witches' curses. It works on everything else too."),
	inventory_image = tex("hexbane_talisman"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

local HEXES = {"poison", "withering", "slowness", "weakness", "nausea", "blindness",
	"darkness", "hunger", "levitation", "fatigue", "bad_luck"}

local timer = 0
core.register_globalstep(function(dtime)
	timer = timer + dtime
	if timer < 0.25 then
		return
	end
	timer = 0
	for _, player in ipairs(core.get_connected_players()) do
		if hb.carrying(player, TALISMAN) then
			for _, effect in ipairs(HEXES) do
				if mcl_potions.has_effect(player, effect) then
					mcl_potions.clear_effect(player, effect)
				end
			end
		end
	end
end)
