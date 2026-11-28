-- The Frostmaw's rewards: Frostwalker Pelt (water freezes under you, no
-- freezing damage), Frostbite Cleaver (slowing blade, frost breath).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local C = core.colorize
local tex, tt = hb.item_tex, hb.item_tt

local SNOW = "weather_pack_snow_snowflake1.png"
local PELT = M .. "frostwalker_pelt"
local CLEAVER = M .. "frostbite_cleaver"

------------------------------------------------------------------------
-- Frostwalker Pelt.
------------------------------------------------------------------------

core.register_craftitem(PELT, {
	description = S("Frostwalker Pelt") .. "\n"
		.. tt(S("While carried: water freezes under your feet")) .. "\n"
		.. tt(S("The cold can't hurt you")),
	_doc_items_longdesc = S("The Frostmaw's thick white hide. Lakes freeze over to let its wearer pass."),
	inventory_image = tex("frostwalker_pelt"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

local function freeze_around(pos, radius)
	local c = vector.round(pos)
	local found = core.find_nodes_in_area_under_air(vector.offset(c, -radius, 0, -radius),
		vector.offset(c, radius, 0, radius), "mcl_core:water_source")
	for _, p in ipairs(found) do
		if vector.distance(c, p) <= radius then
			core.set_node(p, {name = "mcl_core:frosted_ice_0"})
		end
	end
end

-- Like the Frost Walker enchantment (radius 3), from the inventory.
if rawget(_G, "mcl_walkover") and mcl_walkover.register_global then
	mcl_walkover.register_global(function(pos, _, player)
		if player and player:is_player() and hb.carrying(player, PELT) then
			freeze_around(pos, 3)
		end
	end)
end

-- Stepping off a ledge onto open water: freeze the surface under you.
local pelt_timer = 0
core.register_globalstep(function(dtime)
	pelt_timer = pelt_timer + dtime
	if pelt_timer < 0.2 then
		return
	end
	pelt_timer = 0
	for _, player in ipairs(core.get_connected_players()) do
		if hb.carrying(player, PELT) and not player:get_player_control().sneak then
			local pos = player:get_pos()
			local below = core.get_node(vector.offset(pos, 0, -0.6, 0))
			if below.name == "mcl_core:water_source" then
				freeze_around(vector.offset(pos, 0, -0.6, 0), 2)
			end
		end
	end
end)

mcl_damage.register_modifier(function(obj, damage, reason)
	if reason.type == "freeze" and obj:is_player() and hb.carries(obj, PELT) then
		return 0
	end
	return damage
end, 90)

------------------------------------------------------------------------
-- Frostbite Cleaver.
------------------------------------------------------------------------

local function frost_breath(itemstack, user)
	if not hb.ready_to_use(itemstack, user) then
		return itemstack
	end
	local eye = vector.offset(user:get_pos(), 0, user:get_properties().eye_height or 1.5, 0)
	local look = user:get_look_dir()
	local dir = vector.normalize(vector.new(look.x, 0, look.z))
	core.add_particlespawner({
		amount = 60, time = 0.4,
		pos = {min = vector.offset(eye, -0.2, -0.3, -0.2), max = vector.offset(eye, 0.2, 0, 0.2)},
		vel = {min = vector.new(look.x * 9 - 2, look.y * 9 - 1.5, look.z * 9 - 2),
			max = vector.new(look.x * 13 + 2, look.y * 13 + 1, look.z * 13 + 2)},
		exptime = {min = 0.4, max = 0.7},
		size = {min = 1.5, max = 3},
		texture = SNOW,
		glow = 4,
	})
	hb.sound("mobs_mc_bear_growl", user, 0.6, 1.4, 16)
	for _, obj in ipairs(hb.victims_near(eye, 8, user, true)) do
		if hb.in_cone(eye, dir, obj:get_pos(), math.rad(32), 8) and obj ~= user then
			hb.hurt(obj, 4, user, "freeze")
			hb.effect(obj, "slowness", 3, 4)
			if mcl_burning.is_burning(obj) then
				mcl_burning.extinguish(obj)
			end
		end
	end
	freeze_around(vector.add(user:get_pos(), vector.multiply(dir, 4)), 3)
	return hb.recharge(itemstack, user, 8)
end

local _, on_secondary_use, on_place = hb.use_handlers(frost_breath)

core.register_tool(CLEAVER, {
	description = S("Frostbite Cleaver") .. "\n"
		.. tt(S("Hits slow what they strike")) .. "\n"
		.. tt(S("Place key: breathe a cone of frost")) .. "\n"
		.. C("#aaaaaa", S("Frost breath recharges in 8 seconds")),
	_doc_items_longdesc = S("Forged around one of the Frostmaw's claws. Its edge is colder than ice."),
	inventory_image = tex("frostbite_cleaver"),
	wield_image = tex("frostbite_cleaver"),
	wield_scale = mcl_vars.tool_wield_scale,
	stack_max = 1,
	groups = {weapon = 1, tool = 1, enchantability = 10, hb_reward = 1},
	tool_capabilities = {
		full_punch_interval = 1.0,
		max_drop_level = 5,
		damage_groups = {fleshy = 9},
		punch_attack_uses = 0,
	},
	_mcl_toollike_wield = true,
	on_secondary_use = on_secondary_use,
	on_place = on_place,
})
hb.rechargeable[CLEAVER] = true

hb.on_weapon_hit(CLEAVER, function(_, target)
	hb.effect(target, "slowness", 2, 3)
	local p = target:get_pos()
	if p then
		hb.burst(vector.offset(p, 0, 1, 0), {texture = SNOW, amount = 8, radius = 0.5, speed = 1.5, size = 2, life = 0.8})
	end
end)
