-- The Voidwalker's rewards: Void Pearl (blink to where you look, again
-- and again), Phase Shard (arrows and other missiles often pass through
-- you as you blink aside).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local C = core.colorize
local tex, tt = hb.item_tex, hb.item_tt

local PEARL = M .. "void_pearl"
local SHARD = M .. "phase_shard"
local RANGE = 40

local function void_fx(pos)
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
-- Void Pearl.
------------------------------------------------------------------------

local function blink(itemstack, user)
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
		hb.actionbar(user, S("Nowhere to blink to."), "gray")
		return itemstack
	end
	local from = user:get_pos()
	void_fx(from)
	hb.sound("mobs_mc_enderman_teleport_src", from, 0.8, 1.2, 16)
	user:set_pos(dest)
	user:set_velocity(vector.zero())
	void_fx(dest)
	hb.sound("mobs_mc_enderman_teleport_dst", dest, 0.8, 1.2, 16)
	return hb.recharge(itemstack, user, 5)
end

local on_use, on_secondary_use, on_place = hb.use_handlers(blink)

core.register_tool(PEARL, {
	description = S("Void Pearl") .. "\n"
		.. tt(S("Use: blink to the spot you look at (40 nodes), without harm")) .. "\n"
		.. C("#aaaaaa", S("Recharges in 5 seconds")),
	_doc_items_longdesc = S("The Voidwalker's heart, a pearl that never breaks. It carries you through the void in an eye-blink."),
	inventory_image = tex("void_pearl"),
	stack_max = 1,
	groups = {tool = 1, hb_reward = 1},
	on_use = on_use,
	on_secondary_use = on_secondary_use,
	on_place = on_place,
})
hb.rechargeable[PEARL] = true

------------------------------------------------------------------------
-- Phase Shard.
------------------------------------------------------------------------

core.register_craftitem(SHARD, {
	description = S("Phase Shard") .. "\n"
		.. tt(S("While carried: arrows and other missiles miss you half the time")),
	_doc_items_longdesc = S("A sliver of the Voidwalker. Whoever carries it is never quite where they seem to be."),
	inventory_image = tex("phase_shard"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

local function sidestep(player, from)
	local pos = player:get_pos()
	local away = from and hb.hdir(from, pos) or vector.new(1, 0, 0)
	local side = vector.new(-away.z, 0, away.x)
	if math.random() < 0.5 then
		side = vector.multiply(side, -1)
	end
	for _, d in ipairs({1.5, 1}) do
		local p = vector.add(pos, vector.multiply(side, d))
		if fits(vector.round(vector.offset(p, 0, 0.5, 0))) then
			void_fx(pos)
			player:set_pos(p)
			return
		end
	end
	void_fx(pos)
end

-- Runs early, before armor (lower priority = sooner).
mcl_damage.register_modifier(function(obj, damage, reason)
	if not obj:is_player() or not hb.is_projectile(reason) then
		return damage
	end
	if not hb.carries(obj, SHARD) or math.random() >= 0.5 then
		return damage
	end
	local d = reason.direct
	local from = d and d:is_valid() and d:get_pos() or nil
	core.after(0, function()
		if obj:is_valid() then
			sidestep(obj, from)
		end
	end)
	hb.sound("mobs_mc_enderman_teleport_dst", obj:get_pos(), 0.5, 1.5, 12)
	return 0
end, -10)
