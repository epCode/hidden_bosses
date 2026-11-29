-- Gogglestare's rewards: Gogglestare's Pearl (an ender pearl too tough
-- to shatter: teleport to where you look, again and again), Ender Mitt
-- (pick blocks up whole, the way endermen carry them about).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local C = core.colorize
local tex, tt = hb.item_tex, hb.item_tt

local PEARL = M .. "lanky_pearl"
local MITT = M .. "ender_mitt"
core.register_alias(M .. "void_pearl", PEARL)
core.register_alias(M .. "phase_shard", MITT)
local RANGE = 40

-- The purple specks an enderman gives off when it teleports.
local function teleport_fx(pos)
	hb.burst(pos, {texture = "mcl_portals_particle" .. math.random(1, 5) .. ".png", amount = 24, radius = 0.4,
		y1 = 1.8, speed = 1.5, size = 2, glow = 10, gravity = 0})
end

-- Room for a player (two free nodes) at `p`?
local function fits(p)
	for dy = 0, 1 do
		local node = core.get_node_or_nil(vector.offset(p, 0, dy, 0))
		if not node or hb.solid(node) then
			return false
		end
	end
	return true
end

------------------------------------------------------------------------
-- Gogglestare's Pearl.
------------------------------------------------------------------------

local function teleport(itemstack, user)
	if not hb.ready_to_use(itemstack, user) then
		return itemstack
	end
	local eye = vector.offset(user:get_pos(), 0, user:get_properties().eye_height or 1.5, 0)
	local dir = user:get_look_dir()
	local dest
	for pointed in core.raycast(eye, vector.add(eye, vector.multiply(dir, RANGE)), false, false) do
		if pointed.type == "node" and hb.solid(core.get_node(pointed.under)) then
			local above = vector.copy(pointed.above)
			for dy = 0, 2 do
				local p = vector.offset(above, 0, dy, 0)
				if fits(p) then
					dest = vector.offset(p, 0, -0.5, 0)
					break
				end
			end
			if not dest then
				-- Hit a wall: land in front of it.
				local back = vector.round(vector.subtract(pointed.intersection_point or above, vector.multiply(dir, 0.6)))
				if fits(back) then
					dest = vector.offset(back, 0, -0.5, 0)
				end
			end
			break
		end
	end
	if not dest then
		hb.actionbar(user, S("Nowhere to teleport to."), "gray")
		return itemstack
	end
	local from = user:get_pos()
	teleport_fx(from)
	hb.sound("mobs_mc_enderman_teleport_src", from, 0.8, 1.2, 16)
	user:set_pos(dest)
	user:set_velocity(vector.zero())
	teleport_fx(dest)
	hb.sound("mobs_mc_enderman_teleport_dst", dest, 0.8, 1.2, 16)
	return hb.recharge(itemstack, user, 5)
end

local on_use, on_secondary_use, on_place = hb.use_handlers(teleport)

core.register_tool(PEARL, {
	description = S("Gogglestare's Pearl") .. "\n"
		.. tt(S("Use: teleport to the spot you look at (40 nodes), without harm")) .. "\n"
		.. C("#aaaaaa", S("Recharges in 5 seconds")),
	_doc_items_longdesc = S("An ender pearl as big as your fist, and far too tough to shatter. Look where you want to be and use it."),
	inventory_image = tex("lanky_pearl"),
	stack_max = 1,
	groups = {tool = 1, hb_reward = 1},
	on_use = on_use,
	on_secondary_use = on_secondary_use,
	on_place = on_place,
})
hb.rechargeable[PEARL] = true

------------------------------------------------------------------------
-- Ender Mitt.
------------------------------------------------------------------------

local MITT_USES = 1000
local MITT_GAP = 0.3
local MAX_HARDNESS = 10
local last_grab = {}

-- What a block gives when taken whole: its silk touch drop if it has
-- one, itself if an enderman could carry it, otherwise its usual drops.
local function whole_drops(node, def)
	local silk = def._mcl_silk_touch_drop
	if silk == true or core.get_item_group(node.name, "enderman_takable") > 0 then
		return {node.name}
	elseif type(silk) == "table" then
		return silk
	end
	return core.get_node_drops(node, "")
end

local function has_data(pos)
	local meta = core.get_meta(pos):to_table()
	if next(meta.fields or {}) then
		return true
	end
	for _, list in pairs(meta.inventory or {}) do
		for _, stack in ipairs(list) do
			if not ItemStack(stack):is_empty() then
				return true
			end
		end
	end
	return false
end

local function grab(itemstack, user, pointed)
	if not user or not user:is_player() or not pointed or pointed.type ~= "node" then
		return itemstack
	end
	local name = user:get_player_name()
	local now = core.get_us_time()
	if (last_grab[name] or 0) + MITT_GAP * 1e6 > now then
		return itemstack
	end
	last_grab[name] = now
	local pos = pointed.under
	local node = core.get_node(pos)
	local def = core.registered_nodes[node.name]
	if not def or node.name == "air" or def.liquidtype ~= "none" then
		return itemstack
	end
	if core.is_protected(pos, name) then
		core.record_protection_violation(pos, name)
		return itemstack
	end
	local hardness = def._mcl_hardness or 0
	if hardness < 0 or def.diggable == false then
		hb.actionbar(user, S("It won't budge."), "gray")
		return itemstack
	elseif hardness > MAX_HARDNESS then
		hb.actionbar(user, S("Too heavy to lift."), "gray")
		return itemstack
	elseif def.after_dig_node or has_data(pos)
		or (def.can_dig and not def.can_dig(pos, user)) then
		-- Doors, beds, chests and the like don't come away in one piece.
		hb.actionbar(user, S("That won't come away in one piece."), "gray")
		return itemstack
	end
	local drops = whole_drops(node, def)
	core.remove_node(pos)
	core.check_for_falling(pos)
	local inv = user:get_inventory()
	for _, item in ipairs(drops) do
		local left = inv:add_item("main", item)
		if not left:is_empty() then
			core.add_item(pos, left)
		end
	end
	local dug = def.sounds and def.sounds.dug
	if dug then
		core.sound_play(dug, {pos = pos, max_hear_distance = 16}, true)
	end
	hb.burst(pos, {texture = "mcl_portals_particle" .. math.random(1, 5) .. ".png", amount = 10, radius = 0.5,
		speed = 1, size = 1.5, glow = 10, gravity = 0})
	if not core.is_creative_enabled(name) then
		itemstack:add_wear_by_uses(MITT_USES)
	end
	return itemstack
end

core.register_tool(MITT, {
	description = S("Ender Mitt") .. "\n"
		.. tt(S("Punch a block to pick it up whole, like an enderman")) .. "\n"
		.. tt(S("Gives the block itself where silk touch would")),
	_doc_items_longdesc = S("A long grey glove cut to fit Gogglestare's hand. Endermen pluck up blocks and carry them about, and now so can you: glass, ice, grass and ore come away whole."),
	inventory_image = tex("ender_mitt"),
	wield_image = tex("ender_mitt"),
	stack_max = 1,
	range = 6,
	groups = {tool = 1, hb_reward = 1},
	on_use = grab,
})

core.register_on_leaveplayer(function(player)
	last_grab[player:get_player_name()] = nil
end)
