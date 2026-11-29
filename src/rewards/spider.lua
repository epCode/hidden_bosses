-- Granny Skitterwick's rewards: Silkline (a grappling line that pulls you
-- to where it sticks, or pulls a creature to you), Wallcrawler Grips
-- (walk into a wall to climb it, sneak to cling).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local tex, tt = hb.item_tex, hb.item_tt

local SILKLINE = M .. "silkline"
local GRIPS = M .. "wallcrawler_grips"
core.register_alias(M .. "wallcrawler_charm", GRIPS)
local SILK = "mcla_hidden_bosses_silk.png"

-- No fall damage for a moment after grappling or climbing.
local safe_until = {}

local function keep_safe(player, seconds)
	local name = player:get_player_name()
	safe_until[name] = math.max(safe_until[name] or 0, core.get_us_time() + seconds * 1e6)
end

mcl_damage.register_modifier(function(obj, damage, reason)
	if reason.type == "fall" and obj:is_player() then
		local t = safe_until[obj:get_player_name()]
		if t and core.get_us_time() < t then
			return 0
		end
	end
	return damage
end, 95)

------------------------------------------------------------------------
-- Silkline.
------------------------------------------------------------------------

local pulling = {}

local function silk_line(from, to)
	local d = vector.subtract(to, from)
	local len = vector.length(d)
	local n = math.min(24, math.floor(len))
	for i = 1, n do
		core.add_particle({
			pos = vector.add(from, vector.multiply(d, i / (n + 1))),
			expirationtime = 0.12, size = 1.5, texture = SILK, glow = 6,
		})
	end
end

hb.register_projectile("silkline", {
	visual = "sprite",
	textures = {SILK},
	visual_size = {x = 0.4, y = 0.4},
	gravity = 2,
	lifetime = 0.9,
	on_step = function(self, dtime, pos)
		local owner = self.owner
		if owner and owner:is_valid() then
			silk_line(vector.offset(owner:get_pos(), 0, 1.2, 0), pos)
		end
		return false
	end,
	on_hit_object = function(self, obj, pos)
		local owner = self.owner
		if not owner or not owner:is_valid() then
			return true
		end
		-- Reel the creature in.
		local dir = vector.direction(obj:get_pos(), owner:get_pos())
		local ent = obj:get_luaentity()
		local resist = ent and ent.knockback_resistance or 0
		local f = 1 - math.min(resist, 1)
		obj:add_velocity(vector.new(dir.x * 16 * f, 5 * f, dir.z * 16 * f))
		hb.sound("mobs_mc_spider_attack", pos, 0.6, 1.4, 16)
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		local owner = self.owner
		if owner and owner:is_valid() and owner:is_player() then
			pulling[owner:get_player_name()] = {anchor = vector.copy(hit), t = 0}
			hb.sound("mobs_mc_spider_attack", hit, 0.6, 1.6, 16)
		end
		return true
	end,
})

core.register_globalstep(function(dtime)
	for name, st in pairs(pulling) do
		local player = core.get_player_by_name(name)
		st.t = st.t + dtime
		if not player or player:get_attach() then
			pulling[name] = nil
		else
			local pos = vector.offset(player:get_pos(), 0, 1, 0)
			local to = vector.subtract(st.anchor, pos)
			local dist = vector.length(to)
			if dist < 1.6 or st.t > 2.5 or player:get_player_control().sneak then
				pulling[name] = nil
				keep_safe(player, 1.5)
			else
				local want = vector.multiply(to, 20 / dist)
				player:add_velocity(vector.subtract(want, player:get_velocity()))
				silk_line(pos, st.anchor)
				keep_safe(player, 1.5)
			end
		end
	end
end)

local function cast(itemstack, user)
	if not hb.ready_to_use(itemstack, user) then
		return itemstack
	end
	local eye = vector.offset(user:get_pos(), 0, user:get_properties().eye_height or 1.5, 0)
	local dir = user:get_look_dir()
	pulling[user:get_player_name()] = nil
	hb.launch("silkline", vector.add(eye, vector.multiply(dir, 0.6)), vector.multiply(dir, 45), user)
	hb.sound("mcl_bows_bow_shoot", eye, 0.4, 1.8, 12)
	return hb.recharge(itemstack, user, 2)
end

local on_use, on_secondary_use, on_place = hb.use_handlers(cast)

core.register_tool(SILKLINE, {
	description = S("Silkline") .. "\n"
		.. tt(S("Use: shoot a silk line that pulls you to where it sticks")) .. "\n"
		.. tt(S("Hit a creature to reel it in; sneak to let go")),
	_doc_items_longdesc = S("A spinneret from Granny Skitterwick. Its silk is stronger than steel."),
	inventory_image = tex("silkline"),
	stack_max = 1,
	groups = {tool = 1, hb_reward = 1},
	on_use = on_use,
	on_secondary_use = on_secondary_use,
	on_place = on_place,
})
hb.rechargeable[SILKLINE] = true

------------------------------------------------------------------------
-- Wallcrawler Grips.
------------------------------------------------------------------------

core.register_craftitem(GRIPS, {
	description = S("Wallcrawler Grips") .. "\n"
		.. tt(S("While carried: walk into a wall to climb it, sneak to cling")),
	_doc_items_longdesc = S("A pair of grips bristling with hairs from Granny Skitterwick's legs. They cling to any surface, the way spiders do."),
	inventory_image = tex("wallcrawler_grips"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

local function wall_ahead(player)
	local pos = player:get_pos()
	local look = player:get_look_dir()
	local fwd = vector.new(look.x, 0, look.z)
	if vector.length(fwd) < 0.1 then
		return false
	end
	fwd = vector.multiply(vector.normalize(fwd), 0.55)
	for _, h in ipairs({0.3, 1.2}) do
		local node = core.get_node_or_nil(vector.offset(pos, fwd.x, h, fwd.z))
		if node and hb.solid(node) then
			return true
		end
	end
	return false
end

core.register_globalstep(function()
	for _, player in ipairs(core.get_connected_players()) do
		if hb.carrying(player, GRIPS) and not player:get_attach() then
			local ctrl = player:get_player_control()
			if (ctrl.up or ctrl.sneak) and wall_ahead(player) then
				local vel = player:get_velocity()
				local want = ctrl.sneak and 0 or 3.5
				if (ctrl.up and not ctrl.sneak and vel.y < want) or ctrl.sneak then
					player:add_velocity(vector.new(0, want - vel.y, 0))
				end
				keep_safe(player, 1)
			end
		end
	end
end)

core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	pulling[name] = nil
	safe_until[name] = nil
end)
