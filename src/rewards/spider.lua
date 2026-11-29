-- Granny Skitterwick's rewards: Silkline (swing on webs: hold to hang
-- on, let go to fly, tap to zip, hit a creature to yank it to you),
-- Wallcrawler Grips (walk into a wall to climb it, sneak to cling).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local tex, tt = hb.item_tex, hb.item_tt

local SILKLINE = M .. "silkline"
local GRIPS = M .. "wallcrawler_grips"
core.register_alias(M .. "wallcrawler_charm", GRIPS)
local SILK = "mcla_hidden_bosses_silk.png"

------------------------------------------------------------------------
-- Staying safe: no fall damage (or being squeezed into a wall) while you
-- swing, and after letting go until you've landed; a moment's grace
-- after climbing.
------------------------------------------------------------------------

local safe_until = {} -- name -> time (us): grips
local swinging = {}   -- name -> rig ObjectRef
local airborne = {}   -- name -> time (us): let go of a web, not landed yet
local landed_for = {}

local function keep_safe(player, seconds)
	local name = player:get_player_name()
	safe_until[name] = math.max(safe_until[name] or 0, core.get_us_time() + seconds * 1e6)
end

local WEB_SAFE = {fall = true, in_wall = true, fly_into_wall = true}

mcl_damage.register_modifier(function(obj, damage, reason)
	if not obj:is_player() then
		return damage
	end
	local name = obj:get_player_name()
	local now = core.get_us_time()
	if WEB_SAFE[reason.type] then
		local rig = swinging[name]
		if (rig and rig:is_valid()) or (airborne[name] and now < airborne[name]) then
			return 0
		end
	end
	if reason.type == "fall" and safe_until[name] and now < safe_until[name] then
		return 0
	end
	return damage
end, 95)

-- Let-go players stay safe until they have been on the ground (or in
-- water, or on a ladder) for a moment.
core.register_globalstep(function(dtime)
	local now = core.get_us_time()
	for name, expires in pairs(airborne) do
		local player = core.get_player_by_name(name)
		if not player or now > expires then
			airborne[name] = nil
			landed_for[name] = nil
		elseif not player:get_attach() then
			local pos = player:get_pos()
			local here = core.get_node(pos)
			local hdef = core.registered_nodes[here.name] or {}
			local grounded = (hb.solid(core.get_node(vector.offset(pos, 0, -0.2, 0)))
					and math.abs(player:get_velocity().y) < 0.5)
				or core.get_item_group(here.name, "liquid") > 0 or hdef.climbable
			if grounded then
				landed_for[name] = (landed_for[name] or 0) + dtime
				if landed_for[name] > 0.6 then
					airborne[name] = nil
					landed_for[name] = nil
				end
			else
				landed_for[name] = 0
			end
		end
	end
end)

------------------------------------------------------------------------
-- Silkline: swinging on webs.
--
-- The swinging player rides an invisible rig that the server moves on
-- the end of the line, like a pendulum. (Pushing the player's own
-- velocity every step fights the client's movement prediction and
-- judders.) Gravity swings you down and through; the line stops you
-- going further from where it sticks than its length.
------------------------------------------------------------------------

local RIG = M .. "web_rig"
local STRAND = M .. "web_strand"
local RANGE = 48
local TAP = 0.25 -- let go sooner than this and it zips you there instead
local ZIP_SPEED = 26
local MAX_SPEED = 40
local PUMP = 12 -- m/s^2 from holding forward
local REEL_IN, LET_OUT = 14, 8
local MIN_LEN, MAX_LEN = 2, 60
local HAND = 1.25 -- the line leaves you this high above your feet
local GRAVITY = tonumber(core.settings:get("movement_gravity")) or 9.81
local STRAND_TEX = "[fill:1x1:#f2f2ec"

-- (A function of its own so the self-test can stand in for the keys.)
function hb.web_controls(player)
	return player:get_player_control()
end

local function holding(player, button)
	local c = hb.web_controls(player)
	if button == "dig" then
		return c.dig or c.LMB
	end
	return c.place or c.RMB
end

-- A brief line of silk, for webs that don't stay.
local function silk_flash(from, to)
	local d = vector.subtract(to, from)
	local n = math.min(40, math.floor(vector.length(d) * 1.5))
	for i = 1, n do
		core.add_particle({
			pos = vector.add(from, vector.multiply(d, i / (n + 1))),
			expirationtime = 0.25, size = 1.2, texture = SILK, glow = 6,
		})
	end
end

core.register_entity(STRAND, {
	initial_properties = {
		visual = "cube",
		textures = {STRAND_TEX, STRAND_TEX, STRAND_TEX, STRAND_TEX, STRAND_TEX, STRAND_TEX},
		visual_size = {x = 0.035, y = 0.035, z = 1},
		physical = false,
		pointable = false,
		static_save = false,
		glow = 6,
		backface_culling = false,
	},
	on_step = function(self)
		if not (self.rig and self.rig:is_valid()) then
			self.object:remove()
		end
	end,
})

-- The line leaves from your right wrist.
local function wrist(player, pos)
	local yaw = player and player:get_look_horizontal() or 0
	local right = vector.new(math.cos(yaw), 0, math.sin(yaw))
	local fwd = vector.new(-math.sin(yaw), 0, math.cos(yaw))
	return vector.add(vector.offset(pos, 0, HAND, 0), vector.add(vector.multiply(right, 0.38), vector.multiply(fwd, 0.25)))
end

local function update_strand(ent)
	local strand = ent.strand
	local pos = ent.object:get_pos()
	if not strand or not strand:is_valid() or not pos then
		return
	end
	local hand = wrist(ent.player_name and core.get_player_by_name(ent.player_name), pos)
	local d = vector.subtract(ent.anchor, hand)
	local len = vector.length(d)
	if len < 0.05 then
		return
	end
	strand:set_pos(vector.add(hand, vector.multiply(d, 0.5)))
	strand:set_rotation(vector.dir_to_rotation(d))
	strand:set_properties({visual_size = {x = 0.035, y = 0.035, z = len}})
end

-- Lets go of the line. With `keep_speed` the player flies on with the
-- speed they had.
local function finish(ent, keep_speed)
	local name = ent.player_name
	local v = ent.object:get_velocity() or vector.zero()
	if ent.strand and ent.strand:is_valid() then
		ent.strand:remove()
	end
	ent.strand = nil
	if name and swinging[name] == ent.object then
		swinging[name] = nil
	end
	local player = name and core.get_player_by_name(name)
	if player then
		airborne[name] = core.get_us_time() + 20e6
		landed_for[name] = 0
		if player:get_attach() == ent.object then
			player:set_detach()
			-- Otherwise the client puts you back where you first grabbed
			-- the web.
			local pos = ent.object:get_pos()
			if pos then
				player:set_pos(pos)
			end
		end
		if keep_speed and vector.length(v) > 0.1 then
			-- After the detach has reached the client.
			core.after(0, function()
				if player:is_valid() and not player:get_attach() then
					player:add_velocity(v)
				end
			end)
		end
	end
	ent.player_name = nil
	ent.object:remove()
end

-- Where a zip ends: in front of a wall with your hands at the web, on
-- top of a floor, or hanging under a ceiling.
local function zip_target(anchor, normal)
	if normal.y > 0.5 then
		return vector.offset(anchor, 0, 0.05, 0)
	elseif normal.y < -0.5 then
		return vector.offset(anchor, 0, -1.9, 0)
	end
	return vector.add(vector.offset(anchor, 0, -HAND, 0), vector.multiply(normal, 0.6))
end

local function swing_step(ent, player, dtime, pos, v)
	local c = hb.web_controls(player)
	if c.jump then
		ent.len = math.max(MIN_LEN, ent.len - REEL_IN * dtime)
	end
	if c.sneak then
		ent.len = math.min(MAX_LEN, ent.len + LET_OUT * dtime)
	end
	local hand = vector.offset(pos, 0, HAND, 0)
	local r = vector.subtract(hand, ent.anchor)
	local d = vector.length(r)
	local n = d > 0.01 and vector.divide(r, d) or vector.new(0, -1, 0)
	if c.up then
		-- Pump the swing toward where you look, as far as the line allows.
		local look = player:get_look_dir()
		local tang = vector.subtract(look, vector.multiply(n, vector.dot(look, n)))
		if vector.length(tang) > 0.05 then
			v = vector.add(v, vector.multiply(vector.normalize(tang), PUMP * dtime))
		end
	end
	if d > ent.len then
		-- The line is taut: no moving away from the anchor, and a firm tug
		-- back to its length.
		local out = vector.dot(v, n)
		if out > 0 then
			v = vector.subtract(v, vector.multiply(n, out))
		end
		v = vector.subtract(v, vector.multiply(n, math.min((d - ent.len) * 6, 25)))
	end
	local speed = vector.length(v)
	if speed > MAX_SPEED then
		v = vector.multiply(v, MAX_SPEED / speed)
	end
	return v
end

core.register_entity(RIG, {
	initial_properties = {
		physical = true,
		collide_with_objects = false,
		collisionbox = {-0.3, 0, -0.3, 0.3, 1.7, 0.3},
		-- Transparent rather than invisible: an invisible parent hides the
		-- player riding it.
		visual = "sprite",
		textures = {"blank.png"},
		pointable = false,
		static_save = false,
	},
	on_step = function(self, dtime, moveresult)
		local player = self.player_name and core.get_player_by_name(self.player_name)
		if not player or player:get_hp() <= 0 or player:get_attach() ~= self.object then
			finish(self, false)
			return
		end
		self.t = self.t + dtime
		local pos = self.object:get_pos()
		local v = self.object:get_velocity()
		if self.mode == "swing" and not holding(player, self.button) then
			if self.t >= TAP then
				finish(self, true)
				return
			end
			-- A quick tap: zip over to the web instead.
			self.mode = "zip"
			self.zip_t = 0
			self.zip_to = zip_target(self.anchor, self.normal)
			self.object:set_acceleration(vector.zero())
		end
		if self.mode == "zip" then
			self.zip_t = self.zip_t + dtime
			local to = vector.subtract(self.zip_to, pos)
			local dist = vector.length(to)
			local stuck = self.zip_t > 0.3 and vector.length(v) < 1.5
			if dist < 0.8 or stuck or self.zip_t > 2 then
				-- Arrive with a little hop, to get up onto a ledge.
				self.object:set_velocity(vector.new(0, 5, 0))
				finish(self, true)
				return
			end
			self.object:set_velocity(vector.multiply(to, math.min(ZIP_SPEED, 4 + dist * 5) / dist))
		else
			self.object:set_velocity(swing_step(self, player, dtime, pos, v))
		end
		update_strand(self)
	end,
	on_deactivate = function(self)
		if self.player_name then
			finish(self, false)
		end
	end,
})

-- Height of the ground under `pos` (nil if there's none within reach).
local function ground_below(pos)
	local from = vector.offset(pos, 0, -0.1, 0)
	for pointed in core.raycast(from, vector.offset(from, 0, -RANGE, 0), false, true) do
		if pointed.type == "node" then
			local node = core.get_node(pointed.under)
			if hb.solid(node) or core.get_item_group(node.name, "liquid") > 0 then
				return pointed.under.y + 0.5
			end
		end
	end
	return nil
end

local function start_swing(player, anchor, normal, button)
	local name = player:get_player_name()
	local pos = player:get_pos()
	local rig = core.add_entity(pos, RIG)
	local ent = rig and rig:get_luaentity()
	if not ent then
		return
	end
	ent.player_name = name
	ent.anchor = anchor
	ent.normal = normal
	ent.button = button
	ent.t = 0
	ent.mode = "swing"
	-- A little shorter than the gap, so the swing starts straight away,
	-- and short enough to clear the ground under the web (it hauls you up).
	local len = vector.distance(vector.offset(pos, 0, HAND, 0), anchor) * 0.9
	local floor = ground_below(anchor)
	if floor then
		len = math.min(len, anchor.y - floor - HAND - 1)
	end
	ent.len = math.max(MIN_LEN, len)
	rig:set_velocity(player:get_velocity())
	rig:set_acceleration(vector.new(0, -GRAVITY, 0))
	player:set_attach(rig, "", vector.zero(), vector.zero())
	swinging[name] = rig
	airborne[name] = nil
	local strand = core.add_entity(vector.offset(pos, 0, HAND, 0), STRAND)
	local sent = strand and strand:get_luaentity()
	if sent then
		sent.rig = rig
		ent.strand = strand
		update_strand(ent)
	end
end

-- Webs that hit a creature or a dropped item yank it over to you.
local function yank(obj, user)
	local up, op = user:get_pos(), obj:get_pos()
	local dir = vector.direction(op, up)
	local dist = vector.distance(op, up)
	local ent = obj:get_luaentity()
	local f = 1 - math.min((ent and ent.knockback_resistance) or 0, 1)
	local speed = math.min(22, 4 + dist * 1.4) * f
	obj:add_velocity(vector.new(dir.x * speed, (4 + dist * 0.15) * f, dir.z * speed))
end

local function yankable(obj, user)
	if obj == user then
		return false
	end
	if obj:is_player() then
		return obj:get_hp() > 0
	end
	local ent = obj:get_luaentity()
	return ent ~= nil and ((ent.is_mob and not ent.dead) or ent.name == "__builtin:item")
end

local last_cast = {}

local function cast(itemstack, user, button)
	if not user or not user:is_player() then
		return itemstack
	end
	local name = user:get_player_name()
	local rig = swinging[name]
	local current = rig and rig:is_valid() and rig:get_luaentity()
	if current then
		if holding(user, current.button) then
			-- Still hanging on (a held button repeats).
			return itemstack
		end
		finish(current, true)
	end
	local now = core.get_us_time()
	if (last_cast[name] or 0) + 150000 > now then
		return itemstack
	end
	last_cast[name] = now
	local eye = vector.offset(user:get_pos(), 0, user:get_properties().eye_height or 1.5, 0)
	local dir = user:get_look_dir()
	local hand = vector.offset(user:get_pos(), 0, HAND, 0)
	hb.sound("mcl_bows_bow_shoot", eye, 0.4, 1.8, 12)
	for pointed in core.raycast(eye, vector.add(eye, vector.multiply(dir, RANGE)), true, false) do
		if pointed.type == "object" then
			if yankable(pointed.ref, user) then
				local at = pointed.intersection_point or pointed.ref:get_pos()
				silk_flash(hand, at)
				yank(pointed.ref, user)
				hb.sound("mobs_mc_spider_attack", at, 0.6, 1.4, 16)
				return itemstack
			end
		elseif pointed.type == "node" and hb.solid(core.get_node(pointed.under)) then
			local anchor = pointed.intersection_point or pointed.under
			local normal = pointed.intersection_normal or vector.new(0, 1, 0)
			hb.sound("mobs_mc_spider_attack", anchor, 0.6, 1.6, 16)
			start_swing(user, anchor, normal, button)
			return itemstack
		end
	end
	silk_flash(hand, vector.add(eye, vector.multiply(dir, RANGE)))
	hb.actionbar(user, S("The web finds nothing to stick to."), "gray")
	return itemstack
end

core.register_tool(SILKLINE, {
	description = S("Silkline") .. "\n"
		.. tt(S("Use: shoot a web; hold to swing on it, let go to fly")) .. "\n"
		.. tt(S("Tap to zip to the spot; hit a creature to yank it to you")) .. "\n"
		.. tt(S("Swinging: forward pumps, jump reels in, sneak lets out line")) .. "\n"
		.. tt(S("No fall damage until you land")),
	_doc_items_longdesc = S("A spinneret from Granny Skitterwick. Its silk is stronger than steel, and it sticks to anything solid."),
	_doc_items_usagehelp = S("Aim at a block high up and hold the use (or place) key: you swing on the web. Let go to fly on with your speed, and shoot the next web before you land. Tap the key instead to zip straight to the spot. While swinging, hold forward to pump the swing, jump to reel in and sneak to let out line."),
	inventory_image = tex("silkline"),
	stack_max = 1,
	groups = {tool = 1, hb_reward = 1},
	on_use = function(itemstack, user)
		return cast(itemstack, user, "dig")
	end,
	on_secondary_use = function(itemstack, user)
		return cast(itemstack, user, "place")
	end,
	on_place = function(itemstack, user, pointed)
		local rc = mcl_util.call_on_rightclick(itemstack, user, pointed)
		return rc or cast(itemstack, user, "place")
	end,
})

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
	local rig = swinging[name]
	local ent = rig and rig:is_valid() and rig:get_luaentity()
	if ent then
		finish(ent, false)
	end
	swinging[name] = nil
	airborne[name] = nil
	landed_for[name] = nil
	safe_until[name] = nil
	last_cast[name] = nil
end)
