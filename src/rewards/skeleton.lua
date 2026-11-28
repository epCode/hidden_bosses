-- The Bone Sovereign's rewards: Sovereign's Quiver (every bow or
-- crossbow shot fires two extra arrows), Ossuary Staff (raise a wall of
-- bone for a few seconds).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local C = core.colorize
local tex, tt = hb.item_tex, hb.item_tt

local QUIVER = M .. "sovereign_quiver"
local STAFF = M .. "ossuary_staff"
local WALL = M .. "bone_wall"
local WALL_TIME = 12

------------------------------------------------------------------------
-- Sovereign's Quiver.
------------------------------------------------------------------------

core.register_craftitem(QUIVER, {
	description = S("Sovereign's Quiver") .. "\n"
		.. tt(S("While carried: every bow and crossbow shot fires two extra arrows")),
	_doc_items_longdesc = S("The Bone Sovereign's quiver never empties. The extra arrows crumble to dust where they land."),
	inventory_image = tex("sovereign_quiver"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

local function rotate_y(v, a)
	local c, s = math.cos(a), math.sin(a)
	return vector.new(v.x * c - v.z * s, v.y, v.x * s + v.z * c)
end

local SPREAD = math.rad(8)

-- Wraps a mcl_bows shooting function; the extras can't be picked up.
local function with_volley(orig)
	return function(arrow_item, pos, dir, yaw, shooter, ...)
		local obj = orig(arrow_item, pos, dir, yaw, shooter, ...)
		if shooter and type(shooter) ~= "string" and shooter.is_player and shooter:is_player()
			and hb.carrying(shooter, QUIVER) then
			local args = {...}
			-- args: power/speed, damage, is_critical, bow_stack, collectable
			for _, a in ipairs({-SPREAD, SPREAD}) do
				orig(arrow_item, pos, rotate_y(dir, a), yaw - a, shooter, args[1], args[2], args[3], args[4], false)
			end
		end
		return obj
	end
end

core.register_on_mods_loaded(function()
	local bows = rawget(_G, "mcl_bows")
	if not bows then
		return
	end
	if bows.shoot_arrow then
		bows.shoot_arrow = with_volley(bows.shoot_arrow)
	end
	if bows.shoot_arrow_crossbow then
		bows.shoot_arrow_crossbow = with_volley(bows.shoot_arrow_crossbow)
	end
end)

------------------------------------------------------------------------
-- Ossuary Staff.
------------------------------------------------------------------------

core.register_node(WALL, {
	description = S("Bone Wall"),
	tiles = {"mcl_core_bone_block_top.png", "mcl_core_bone_block_top.png", "mcl_core_bone_block_side.png"},
	paramtype2 = "facedir",
	groups = {pickaxey = 1, not_in_creative_inventory = 1},
	drop = "",
	sounds = rawget(_G, "mcl_sounds") and mcl_sounds.node_sound_stone_defaults() or nil,
	-- Too hard for a boss to smash (a charging Behemoth stuns itself).
	_mcl_hardness = 4,
	_mcl_blast_resistance = 6,
	on_construct = function(pos)
		core.get_node_timer(pos):start(WALL_TIME)
	end,
	on_timer = function(pos)
		hb.burst(pos, {texture = "mcl_particles_bonemeal.png", amount = 6, radius = 0.5, speed = 1, size = 2})
		core.remove_node(pos)
		return false
	end,
})

local function raise_wall(itemstack, user)
	if not hb.ready_to_use(itemstack, user) then
		return itemstack
	end
	local name = user:get_player_name()
	local look = user:get_look_dir()
	local fwd = vector.new(look.x, 0, look.z)
	if vector.length(fwd) < 0.1 then
		fwd = vector.new(0, 0, 1)
	end
	fwd = vector.normalize(fwd)
	-- Snap to the main axis so the wall is straight.
	if math.abs(fwd.x) > math.abs(fwd.z) then
		fwd = vector.new(fwd.x > 0 and 1 or -1, 0, 0)
	else
		fwd = vector.new(0, 0, fwd.z > 0 and 1 or -1)
	end
	local side = vector.new(-fwd.z, 0, fwd.x)
	local base = vector.round(vector.add(user:get_pos(), vector.multiply(fwd, 3)))
	local placed = 0
	for w = -2, 2 do
		for h = 0, 2 do
			local p = vector.add(vector.add(base, vector.multiply(side, w)), vector.new(0, h, 0))
			local node = core.get_node(p)
			local def = core.registered_nodes[node.name]
			if def and (node.name == "air" or (def.buildable_to and def.liquidtype == "none"))
				and not core.is_protected(p, name) then
				core.set_node(p, {name = WALL})
				placed = placed + 1
			end
		end
	end
	if placed == 0 then
		hb.actionbar(user, S("There's no room for a wall here."), "gray")
		return itemstack
	end
	hb.sound("mobs_mc_skeleton_hurt", base, 1.5, 0.5, 32)
	hb.burst(base, {texture = "mcl_particles_bonemeal.png", amount = 30, radius = 2.5, y1 = 3, speed = 1, up = 3, size = 2})
	return hb.recharge(itemstack, user, 20)
end

local on_use, on_secondary_use, on_place = hb.use_handlers(raise_wall)

core.register_tool(STAFF, {
	description = S("Ossuary Staff") .. "\n"
		.. tt(S("Use: raise a wall of bone in front of you for 12 seconds")) .. "\n"
		.. C("#aaaaaa", S("Recharges in 20 seconds")),
	_doc_items_longdesc = S("The Bone Sovereign's sceptre. The dead rise to shield whoever holds it."),
	inventory_image = tex("ossuary_staff"),
	wield_image = tex("ossuary_staff"),
	wield_scale = mcl_vars.tool_wield_scale,
	stack_max = 1,
	groups = {tool = 1, hb_reward = 1},
	on_use = on_use,
	on_secondary_use = on_secondary_use,
	on_place = on_place,
})
hb.rechargeable[STAFF] = true
