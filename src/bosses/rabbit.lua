-- King Thumper (rabbit).
-- Fights: chases in huge bounding hops, thumps the ground in quakes that
-- only hit grounded players, and burrows: a mound of earth races toward
-- the target and the King erupts beneath them. Enraged, it calls killer
-- bunnies.
-- Weakness: it takes 45% damage and spends a lot of time underground.
-- Hit the moving mound with a shovel to dig it out early: it pops up
-- dazed, taking 300% damage.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local DIRT = "default_dirt.png^[resize:4x4"
local MOUND = hb.modname .. ":mound"

-- The mound marks a burrowing King. Shovel it to dig him out.
core.register_entity(MOUND, {
	initial_properties = {
		physical = false,
		pointable = true,
		visual = "cube",
		textures = {
			"default_dirt.png", "default_dirt.png", "default_dirt.png",
			"default_dirt.png", "default_dirt.png", "default_dirt.png",
		},
		visual_size = {x = 2.2, y = 0.6, z = 2.2},
		collisionbox = {-1.1, -0.3, -1.1, 1.1, 0.3, 1.1},
		selectionbox = {-1.1, -0.3, -1.1, 1.1, 0.3, 1.1},
		static_save = false,
	},
	on_activate = function(self)
		self.object:set_armor_groups({immortal = 1, punch_operable = 1})
	end,
	on_step = function(self)
		local boss = self.boss
		if not boss or not boss.object:is_valid() or not boss._hb_burrowed then
			self.object:remove()
		end
	end,
	on_punch = function(self, puncher)
		local boss = self.boss
		if not boss or not boss.object:is_valid() or not puncher or not puncher:is_player() then
			return true
		end
		local stack = puncher:get_wielded_item()
		if core.get_item_group(stack:get_name(), "shovel") > 0 then
			boss._hb_dug_out = puncher:get_player_name()
			if not core.is_creative_enabled(puncher:get_player_name()) then
				stack:add_wear(math.floor(65535 / 250))
				puncher:set_wielded_item(stack)
			end
		else
			hb.sound("default_dig_crumbly", self.object:get_pos(), 1, 0.6, 16)
			hb.hint(puncher, "rabbit_mound", S("It's deep in the earth... dig it out with a shovel!"))
		end
		return true
	end,
})

local function set_burrowed(self, on)
	self._hb_burrowed = on or nil
	self.object:set_properties({
		is_visible = not on,
		pointable = not on,
		physical = not on,
	})
	local rt = hb.rt(self)
	if on then
		local m = core.add_entity(self.object:get_pos(), MOUND)
		if m then
			m:get_luaentity().boss = self
			local s = self._hb_half
			m:set_properties({
				visual_size = {x = s * 2.2, y = 0.6, z = s * 2.2},
				selectionbox = {-s * 1.1, -0.3, -s * 1.1, s * 1.1, 0.3, s * 1.1},
			})
			rt.mound = m
		end
	else
		if rt.mound and rt.mound:is_valid() then
			rt.mound:remove()
		end
		rt.mound = nil
	end
end

-- Surface height under (x, z), searching a few nodes up and down.
local function surface_y(pos)
	local base = math.floor(pos.y + 0.5)
	for dy = 3, -6, -1 do
		local p = vector.new(math.floor(pos.x + 0.5), base + dy, math.floor(pos.z + 0.5))
		local node = core.get_node_or_nil(p)
		local above = core.get_node_or_nil(vector.offset(p, 0, 1, 0))
		if node and above and hb.solid(node) and not hb.solid(above) then
			return p.y + 0.5
		end
	end
	return pos.y
end

local WARREN_MOB = "mobs_mc:killer_bunny"

local function hop(self, rt, dir, hspeed, vy)
	hb.drive(self, dir.x * hspeed, dir.z * hspeed, vy)
	rt.hop = {x = dir.x * hspeed, z = dir.z * hspeed, t = 0}
	self._current_animation = nil
	self:set_animation("jump")
end

-- Bounding chase: leap toward the target, bite on arrival.
local function hop_chase(self, rt, target, pos, dtime)
	local spec = self._hb_spec
	local tpos = target:get_pos()
	local mr = rt.moveresult
	local grounded = mr and mr.touching_ground
	if rt.hop then
		rt.hop.t = rt.hop.t + dtime
		if rt.hop.t > 0.25 and grounded then
			rt.hop = nil
			hb.hold(self)
			hb.burst(pos, {texture = DIRT, amount = 6, radius = self._hb_half, speed = 2, up = 2, size = 2})
			rt.hop_cd = self._hb_phase >= 2 and 0.25 or 0.45
		else
			rt.forced = {x = rt.hop.x, z = rt.hop.z}
		end
	else
		hb.hold(self)
		hb.face(self, tpos)
		rt.hop_cd = (rt.hop_cd or 0) - dtime
		local edge = hb.edge_dist(self, pos, tpos)
		if grounded and rt.hop_cd <= 0 and edge > spec.reach then
			local dir = hb.hdir(pos, tpos)
			hop(self, rt, dir, math.min(self._hb_speed * 1.6, edge * 1.6 + 2), 10)
		end
	end
	if hb.edge_dist(self, pos, tpos) <= spec.reach and (self._hb_melee_cd or 0) <= 0
		and math.abs(tpos.y - pos.y) < 3 then
		hb.melee(self, target, pos)
	end
	rt.wants_move = rt.hop ~= nil
	hb.unstick(self, rt, pos, dtime, target)
end

local function quake(self, pos, radius, damage)
	hb.sound("mesecons_noteblock_bass_drum", pos, 2, 0.5, 40)
	hb.ring(pos, radius, DIRT, {size = 3, spread = 5, up = 3})
	for _, obj in ipairs(hb.victims_near(pos, radius, self.object, true)) do
		if hb.on_ground(obj) and math.abs(obj:get_pos().y - pos.y) < 2.5 then
			hb.hurt(obj, damage, self.object)
			hb.knockback(obj, pos, 4, 7)
		end
	end
end

local thump = {
	name = "thump",
	cooldown = 8,
	range = {0, 11},
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		a.data.thumps = 0
		a.data.next = 0.3
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		local d = a.data
		if a.t >= d.next and d.thumps < 3 then
			d.thumps = d.thumps + 1
			d.next = a.t + 0.45
			hb.drive(self, 0, 0, 6)
			self._current_animation = nil
			self:set_animation("jump")
			core.after(0.3, function()
				if self.object:is_valid() and self._hb_state == "fight" then
					quake(self, self.object:get_pos(), 6 + self._hb_half, 4)
				end
			end)
		end
		return d.thumps >= 3 and a.t > d.next
	end,
}

local function erupt(self, pos, dazed)
	set_burrowed(self, false)
	local y = surface_y(pos)
	self.object:set_pos(vector.new(pos.x, y + 0.05, pos.z))
	hb.burst(pos, {texture = DIRT, amount = 50, radius = self._hb_half, speed = 6, up = 9, size = 3})
	hb.sound("mobs_mc_zombie_door_break", pos, 1.2, 0.5, 40)
	if dazed then
		hb.stun(self, 5, S("Dug out! King Thumper is dazed!"))
		self.object:add_velocity(vector.new(0, 8, 0))
		return
	end
	self.object:add_velocity(vector.new(0, 12, 0))
	for _, obj in ipairs(hb.victims_near(pos, self._hb_half + 1.8, self.object, true)) do
		hb.hurt(obj, 12, self.object)
		hb.knockback(obj, pos, 4, 15)
	end
end

local burrow = {
	name = "burrow",
	cooldown = 13,
	range = {3, 30},
	weight = 3,
	max_time = 12,
	start = function(self, a, target, pos)
		hb.hold(self)
		a.data.stage = "dig"
		hb.sound("default_dig_crumbly", pos, 2, 0.5, 32)
	end,
	step = function(self, a, dtime, pos, target)
		local d = a.data
		if d.stage == "dig" then
			hb.hold(self)
			hb.burst(pos, {texture = DIRT, amount = 6, radius = self._hb_half, speed = 3, up = 4, size = 2})
			if a.t > 0.8 then
				d.stage = "tunnel"
				d.tt = a.t
				self._hb_dug_out = nil
				set_burrowed(self, true)
			end
			return false
		end
		if d.stage == "tunnel" then
			if not target or not target:is_valid() or self._hb_dug_out or a.t - d.tt > 6 then
				erupt(self, pos, self._hb_dug_out ~= nil)
				return true
			end
			local tpos = target:get_pos()
			local dir = hb.hdir(pos, tpos)
			local speed = self._hb_phase >= 2 and 8 or 6
			local y = surface_y(pos)
			hb.fly(self, vector.new(dir.x * speed, (y - pos.y) * 5, dir.z * speed))
			local rt = hb.rt(self)
			if rt.mound and rt.mound:is_valid() then
				rt.mound:set_pos(vector.new(pos.x, y + 0.2, pos.z))
			end
			hb.burst(vector.new(pos.x, y, pos.z), {texture = DIRT, amount = 4, radius = self._hb_half * 0.6, speed = 2, up = 3, size = 2})
			d.rumble = (d.rumble or 0) - dtime
			if d.rumble <= 0 then
				d.rumble = 0.5
				hb.sound("default_dig_crumbly", pos, 1, 0.4, 24)
			end
			if hb.hdist(pos, tpos) < 1.2 then
				erupt(self, pos, false)
				return true
			end
			return false
		end
		return true
	end,
	finish = function(self)
		if self._hb_burrowed then
			erupt(self, self.object:get_pos(), false)
		end
		hb.release(self)
	end,
}

local warren = {
	name = "warren",
	cooldown = 20,
	range = {0, 32},
	phase = 2,
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_rabbit_attack", pos, 2, 0.5, 48)
		if core.registered_entities[WARREN_MOB] then
			hb.summon(self, WARREN_MOB, 2, 3)
		end
	end,
	step = function(self, a)
		hb.hold(self)
		return a.t > 0.8
	end,
}

hb.register_boss("rabbit", {
	animal = "mobs_mc:rabbit",
	title = S("King Thumper"),
	subtitle = S("Something is moving under the meadow."),
	hint = S("Your blows glance off its thick fur... when it burrows, dig it out with a shovel!"),
	bar_color = "green",
	egg_colors = {"#995f40", "#ff0000"},
	scale = 5.5,
	hp = 220,
	damage = 8,
	reach = 1.6,
	speed = 7,
	speed_enraged = 8.5,
	melee_interval = 1.1,
	armor = 0.45,
	stun_multiplier = 3.0,
	pitch = 0.45,
	roar = "mobs_mc_rabbit_attack",
	roar_pitch = 0.4,
	awaken_particle = DIRT,
	abilities = {burrow, thump, warren},
	chase = hop_chase,
	on_activate = function(self)
		-- A King unloaded mid-burrow comes back up.
		self._hb_burrowed = nil
		self.object:set_properties({is_visible = true, pointable = true, physical = true})
	end,
	on_revert = function(self)
		if self._hb_burrowed then
			set_burrowed(self, false)
		end
	end,
	on_death_start = function(self)
		if self._hb_burrowed then
			set_burrowed(self, false)
		end
	end,
	loot = {
		{"mcl_mobitems:rabbit_hide", 6, 10},
		{"mcl_mobitems:cooked_rabbit", 6, 10},
		{"mcl_mobitems:rabbit_foot", 1, 2},
	},
	rewards = function()
		return {M .. "burrow_claw", M .. "lucky_foot"}
	end,
	xp = 120,
})
