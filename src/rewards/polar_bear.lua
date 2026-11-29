-- Wintergrump's rewards: Frostwalker Pelt (water freezes under you like
-- Frost Walker boots, no freezing damage), Bearclaw Cleaver (a heavy
-- blade that staggers, and hits twice as hard from behind).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local tex, tt = hb.item_tex, hb.item_tt

local PELT = M .. "frostwalker_pelt"
local CLEAVER = M .. "bearclaw_cleaver"
core.register_alias(M .. "frostbite_cleaver", CLEAVER)

------------------------------------------------------------------------
-- Frostwalker Pelt.
------------------------------------------------------------------------

core.register_craftitem(PELT, {
	description = S("Frostwalker Pelt") .. "\n"
		.. tt(S("While carried: water freezes under your feet")) .. "\n"
		.. tt(S("The cold can't hurt you")),
	_doc_items_longdesc = S("Wintergrump's thick white pelt. It works like Frost Walker boots: water ices over where you step, and the cold can't get through."),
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
-- Bearclaw Cleaver.
------------------------------------------------------------------------

-- Is `attacker` behind `target` (outside the front half it faces)?
local function behind(target, attacker)
	local ent = target:get_luaentity()
	local yaw
	if target:is_player() then
		yaw = target:get_look_horizontal()
	elseif ent and ent.is_mob and ent.get_yaw then
		yaw = ent:get_yaw()
	else
		yaw = target:get_yaw()
	end
	if not yaw then
		return false
	end
	local facing = hb.yaw_to_dir(yaw)
	local to = hb.hdir(target:get_pos(), attacker:get_pos())
	return facing.x * to.x + facing.z * to.z < -0.3
end

core.register_tool(CLEAVER, {
	description = S("Bearclaw Cleaver") .. "\n"
		.. tt(S("Hits slow what they strike")) .. "\n"
		.. tt(S("Hits from behind deal double damage")),
	_doc_items_longdesc = S("A heavy cleaver set with one of Wintergrump's claws. It taught you the hard way where to stand."),
	inventory_image = tex("bearclaw_cleaver"),
	wield_image = tex("bearclaw_cleaver"),
	wield_scale = mcl_vars.tool_wield_scale,
	stack_max = 1,
	groups = {weapon = 1, tool = 1, enchantability = 10, hb_reward = 1},
	tool_capabilities = {
		full_punch_interval = 1.0,
		max_drop_level = 5,
		damage_groups = {fleshy = 9},
		punch_attack_uses = 1800,
	},
	_mcl_toollike_wield = true,
})

hb.on_weapon_hit(CLEAVER, function(player, target, damage)
	hb.effect(target, "slowness", 2, 3)
	if damage > 0 and behind(target, player) then
		hb.bonus_hit(player, target, damage)
		hb.sound("default_punch", target:get_pos(), 1, 0.6, 16)
		local p = target:is_valid() and target:get_pos()
		if p then
			hb.burst(vector.offset(p, 0, 1, 0), {texture = "mcl_particles_crit.png", amount = 10, radius = 0.5, speed = 2, size = 2, life = 0.6})
		end
		hb.actionbar(player, S("From behind!"), "green")
	end
end)
