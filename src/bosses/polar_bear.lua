-- Wintergrump the Shiverbear (polar bear).
-- Fights: digs in and flings a spray of snow that freezes and slows,
-- slams the ice so a line of broken chunks heaves up toward you, and when
-- enraged lobs chunks of packed ice high into the air to rain down. It
-- turns slowly.
-- Weakness: its thick hide and fat guard its front (30% damage); blows
-- from behind hit for 220%, and four quick ones stagger it (3.5 s, 220%).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local SNOW = "weather_pack_snow_snowflake1.png"
local SNOW2 = "weather_pack_snow_snowflake2.png"
local ICE = "mcl_core_ice_packed.png"

local function turn_rate(self)
	return self._hb_phase >= 2 and 2.0 or 1.4
end

local function from_behind(self, reason)
	local bp = hb.blow_pos(reason)
	if not bp then
		return false
	end
	local pos = self.object:get_pos()
	local facing = hb.yaw_to_dir(self:get_yaw())
	local to = hb.hdir(pos, bp)
	return facing.x * to.x + facing.z * to.z < -0.3
end

-- Flings snow from its front paws, like a dog digging: powder snow
-- freezes whoever it buries.
local snow_spray = {
	name = "snow_spray",
	cooldown = 9,
	range = {0, 12},
	weight = 4,
	max_time = 4,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_bear_growl", pos, 2, 0.4, 48)
		a.data.dir = hb.yaw_to_dir(self:get_yaw())
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		local d = a.data
		if target and target:is_valid() then
			d.dir = hb.steer(d.dir, hb.hdir(pos, target:get_pos()), 0.5 * dtime)
			self:set_yaw(hb.dir_to_yaw(d.dir))
		end
		if a.t < 0.6 then
			return false
		end
		local mouth = hb.mouth_pos(self, pos, 0.15)
		d.fx = (d.fx or 0) - dtime
		if d.fx <= 0 then
			d.fx = 0.1
			core.add_particlespawner({
				amount = 14, time = 0.1,
				pos = {min = vector.offset(mouth, -0.3, -0.3, -0.3), max = vector.offset(mouth, 0.3, 0.3, 0.3)},
				vel = {min = vector.new(d.dir.x * 9 - 2.5, 2, d.dir.z * 9 - 2.5),
					max = vector.new(d.dir.x * 13 + 2.5, 6, d.dir.z * 13 + 2.5)},
				acc = vector.new(0, -9, 0),
				exptime = {min = 0.6, max = 0.9},
				size = {min = 2, max = 4},
				texture = math.random() < 0.5 and SNOW or SNOW2,
			})
			if math.floor(a.t * 10) % 3 == 0 then
				hb.sound("pedology_snow_soft_footstep", mouth, 1, 0.6, 24)
			end
		end
		d.tick = (d.tick or 0) - dtime
		if d.tick <= 0 then
			d.tick = 0.4
			for _, obj in ipairs(hb.victims_near(mouth, 11, self.object, true)) do
				if hb.in_cone(mouth, d.dir, obj:get_pos(), math.rad(30), 11) then
					hb.hurt(obj, 2.5, self.object, "freeze")
					hb.effect(obj, "slowness", 2, 3)
				end
			end
		end
		return a.t > 3.4
	end,
}

local glacier_slam = {
	name = "glacier_slam",
	cooldown = 11,
	range = {0, 20},
	weight = 3,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_bear_attack", pos, 2, 0.4, 48)
		a.data.dir = hb.hdir(pos, target:get_pos())
		a.data.hit = {}
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		local d = a.data
		if a.t < 0.8 then
			self:set_yaw(hb.dir_to_yaw(d.dir))
			return false
		end
		if not d.slammed then
			d.slammed = true
			hb.sound("tnt_explode", pos, 0.7, 0.5, 48)
			hb.ring(pos, self._hb_half + 2, ICE, {size = 3, spread = 3})
			d.origin = vector.add(pos, vector.multiply(d.dir, self._hb_half))
		end
		local reach = (a.t - 0.8) * 14
		local front = vector.add(d.origin, vector.multiply(d.dir, reach))
		d.fx = (d.fx or 0) - dtime
		if d.fx <= 0 then
			d.fx = 0.05
			hb.burst(front, {texture = ICE, amount = 8, radius = 0.9, y1 = 0.3, speed = 1.5, up = 7, size = 3, life = 0.7, gravity = -14})
			hb.burst(front, {texture = SNOW, amount = 4, radius = 0.9, speed = 1, up = 3, size = 2, life = 0.6})
		end
		for _, obj in ipairs(hb.victims_near(front, 2, self.object, true)) do
			if not d.hit[obj] and math.abs(obj:get_pos().y - front.y) < 2 then
				d.hit[obj] = true
				hb.hurt(obj, 9, self.object)
				obj:add_velocity(vector.new(d.dir.x * 3, 11, d.dir.z * 3))
				hb.effect(obj, "slowness", 1, 3)
			end
		end
		return reach > 20
	end,
}

hb.register_projectile("ice_chunk", {
	visual = "wielditem",
	textures = {"mcl_core:packed_ice"},
	visual_size = {x = 0.4, y = 0.4},
	gravity = 24,
	lifetime = 5,
	spin = 5,
	on_hit_object = function(self, obj, pos)
		hb.hurt(obj, 6, self.owner)
		hb.effect(obj, "slowness", 2, 2)
		hb.burst(pos, {texture = ICE, amount = 8, radius = 0.3, speed = 3, size = 1.5})
		hb.sound("default_break_glass", pos, 0.6, 1.2, 24)
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		hb.burst(hit, {texture = ICE, amount = 10, radius = 0.3, speed = 3, up = 3, size = 1.5})
		hb.sound("default_break_glass", hit, 0.5, 1.3, 24)
		return true
	end,
})

-- Scoops up packed ice and lobs it high; the chunks rain down around you.
local ice_toss = {
	name = "ice_toss",
	cooldown = 16,
	range = {0, 30},
	phase = 2,
	weight = 3,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_bear_growl", pos, 2, 0.3, 64)
		for _, player in ipairs(hb.players_near(pos, 40)) do
			hb.actionbar(player, S("Wintergrump hurls ice into the air... look up!"), "aqua")
		end
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local d = a.data
		d.next = (d.next or 0.4) - dtime
		if d.next <= 0 then
			d.next = 0.25
			local tpos = target:get_pos()
			local spot = vector.offset(tpos, (math.random() - 0.5) * 7, 0, (math.random() - 0.5) * 7)
			local from = hb.mouth_pos(self, pos, 0.5)
			hb.burst(from, {texture = ICE, amount = 4, radius = 0.4, speed = 1, size = 2, life = 0.5})
			-- A high lob that takes about 1.6 s to come down.
			hb.launch("ice_chunk", from, hb.ballistic(from, spot, 1.6, 24), self.object)
			if math.random() < 0.4 then
				hb.sound("mobs_mc_bear_attack", pos, 1, 0.6, 32)
			end
		end
		return a.t > 3.2
	end,
}

hb.register_boss("polar_bear", {
	animal = "mobs_mc:polar_bear",
	title = S("Wintergrump the Shiverbear"),
	short = S("Wintergrump"),
	subtitle = S("Grumpy since the last thaw."),
	hint = S("Its thick hide guards its front... get behind Wintergrump!"),
	bar_color = "white",
	egg_colors = {"#f2f2f2", "#7fc4ff"},
	scale = 2.6,
	hp = 340,
	damage = 9,
	reach = 2.2,
	speed = 4.5,
	speed_enraged = 5.5,
	melee_interval = 1.3,
	melee_knockback = 10,
	armor = 0.3,
	stun_multiplier = 2.2,
	pitch = 0.5,
	roar = "mobs_mc_bear_growl",
	roar_pitch = 0.35,
	awaken_particle = SNOW,
	abilities = {snow_spray, glacier_slam, ice_toss},
	chase = function(self, rt, target, pos, dtime)
		hb.steer_chase(self, rt, target, pos, dtime, turn_rate(self))
	end,
	damage_multiplier = function(self, reason)
		if not from_behind(self, reason) then
			return 0.3
		end
		local rt = hb.rt(self)
		local now = core.get_us_time() / 1e6
		local kept = {}
		for _, t in ipairs(rt.back_hits or {}) do
			if now - t < 6 then
				kept[#kept + 1] = t
			end
		end
		kept[#kept + 1] = now
		rt.back_hits = kept
		local p = hb.reason_player(reason)
		if #kept >= 4 and not hb.stunned(self) then
			rt.back_hits = {}
			core.after(0, function()
				if self.object:is_valid() and self._hb_state == "fight" then
					hb.stun(self, 3.5, S("Wintergrump staggers!"))
				end
			end)
		elseif p then
			hb.actionbar(p, S("Weak spot!"), "green")
		end
		return 2.2
	end,
	loot = {
		{"mcl_fishing:salmon_raw", 4, 8},
		{"mcl_fishing:fish_raw", 4, 8},
		{"mcl_core:packed_ice", 4, 8},
	},
	rewards = function()
		return {M .. "frostwalker_pelt", M .. "bearclaw_cleaver"}
	end,
	xp = 130,
})
