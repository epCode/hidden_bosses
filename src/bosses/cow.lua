-- Bellowmoo the Unmilkable (cow).
-- Fights: stampede charges that smash through dirt and wood, a jumping
-- stomp whose shockwave only hits grounded players, and (enraged) chained
-- stampedes plus a spray of curdled milk.
-- Weakness: its hide takes 30% damage. Charging into stone, ore, metal or
-- anything it can't break stuns it, and stunned it takes 250%.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

-- Stone-like (pickaxe) blocks stop a charge; everything else breaks.
local function charge_classify(pos, node)
	local def = core.registered_nodes[node.name]
	local groups = def and def.groups or {}
	if (groups.pickaxey or 0) > 0 or (def._mcl_hardness or 0) >= 3
		or not hb.breakable(pos, node, 100) then
		return "stop"
	end
end

local function dust(pos, dir, back)
	local p = vector.offset(pos, -dir.x * back, 0.2, -dir.z * back)
	hb.burst(p, {
		texture = "default_dirt.png^[resize:4x4", amount = 6, radius = 0.6,
		speed = 2, up = 3, size = 2, life = 0.8, gravity = -9,
	})
end

local stampede = {
	name = "stampede",
	cooldown = 9,
	range = {5, 32},
	weight = 3,
	max_time = 14,
	start = function(self, a, target, pos)
		a.data.dir = hb.hdir(pos, target:get_pos())
		a.data.stage = "windup"
		a.data.count = 0
		hb.hold(self)
		hb.sound("mobs_mc_cow_hurt", pos, 1.2, 0.35, 48)
	end,
	step = function(self, a, dtime, pos, target)
		local d = a.data
		local enraged = self._hb_phase >= 2
		if d.stage == "windup" then
			hb.hold(self)
			if target and target:is_valid() then
				d.dir = hb.hdir(pos, target:get_pos())
			end
			self:set_yaw(hb.dir_to_yaw(d.dir))
			d.dust = (d.dust or 0) - dtime
			if d.dust <= 0 then
				d.dust = 0.15
				dust(pos, d.dir, self._hb_half)
			end
			local windup = d.count == 0 and (enraged and 0.9 or 1.3) or 0.55
			if a.t - (d.stage_t or 0) >= windup then
				d.stage = "charge"
				d.charge_start = a.t
				d.hit = {}
				self:set_animation("run")
				hb.sound("mobs_mc_cow", pos, 1.5, 0.3, 64)
			end
			return false
		end
		local res = hb.charge_step(self, a, dtime, pos, target, {
			speed = enraged and 17 or 15, turn = 0.5,
			damage = 14, kb = 18, up = 8,
			classify = charge_classify,
		})
		if res == "wall" then
			local back = vector.multiply(d.dir, -6)
			hb.release(self)
			self.object:add_velocity(vector.new(back.x, 5, back.z))
			hb.sound("mobs_mc_zombie_door_break", pos, 1.5, 0.5, 48)
			hb.burst(vector.add(pos, vector.multiply(d.dir, self._hb_half + 0.5)), {
				texture = "mcl_particles_smoke.png", amount = 30, radius = 1,
				y1 = self.collisionbox[5], speed = 5, size = 4,
			})
			hb.stun(self, 5, S("Bellowmoo is stunned! Strike now!"))
			return true
		end
		if a.t - d.charge_start > 2.8 then
			d.count = d.count + 1
			if enraged and d.count < 3 then
				d.stage = "windup"
				d.stage_t = a.t
				hb.hold(self)
				return false
			end
			return true
		end
		return false
	end,
	finish = function(self)
		self:set_animation("walk")
	end,
}

local stomp = {
	name = "stomp",
	cooldown = 7,
	range = {0, 9},
	weight = 2,
	start = function(self, a, target, pos)
		hb.drive(self, 0, 0, 10)
		hb.sound("mobs_mc_cow_hurt", pos, 1.2, 0.4, 48)
	end,
	step = function(self, a, dtime, pos)
		local d = a.data
		if not d.slammed then
			hb.rt(self).forced = {x = 0, z = 0}
			local mr = hb.rt(self).moveresult
			if a.t > 0.3 and mr and mr.touching_ground then
				d.slammed = true
				d.slam_t = a.t
				local radius = 7 + self._hb_half
				hb.sound("tnt_explode", pos, 0.7, 0.5, 48)
				hb.ring(pos, radius, "mcl_particles_smoke.png", {size = 6, spread = 5})
				hb.ring(pos, radius * 0.6, "default_dirt.png^[resize:4x4", {size = 3, spread = 5, up = 3})
				for _, obj in ipairs(hb.victims_near(pos, radius, self.object, true)) do
					if hb.on_ground(obj) and math.abs(obj:get_pos().y - pos.y) < 2.5 then
						hb.hurt(obj, 8, self.object)
						hb.knockback(obj, pos, 8, 10)
					end
				end
			end
			return a.t > 2.5
		end
		return a.t - d.slam_t > 0.6
	end,
}

local milk_spray = {
	name = "milk_spray",
	cooldown = 11,
	range = {2, 12},
	phase = 2,
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_cow_milk", pos, 1.5, 0.4, 32)
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if target and target:is_valid() then
			hb.face(self, target:get_pos())
		end
		local mouth, dir = hb.mouth_pos(self, pos, 0.55)
		core.add_particlespawner({
			amount = 12, time = dtime,
			pos = {min = vector.offset(mouth, -0.3, -0.3, -0.3), max = vector.offset(mouth, 0.3, 0.3, 0.3)},
			vel = {min = vector.new(dir.x * 10 - 2, -1, dir.z * 10 - 2), max = vector.new(dir.x * 14 + 2, 2, dir.z * 14 + 2)},
			acc = {x = 0, y = -9, z = 0},
			exptime = {min = 0.6, max = 1.0},
			size = {min = 1.5, max = 3},
			texture = "mcl_particles_droplet_bottle.png^[colorize:#f4f0e0:230",
		})
		local d = a.data
		d.tick = (d.tick or 0) - dtime
		if d.tick <= 0 and a.t > 0.3 then
			d.tick = 0.4
			for _, obj in ipairs(hb.victims_near(pos, 14, self.object, false)) do
				if hb.in_cone(mouth, dir, obj:get_pos(), math.rad(35), 13) then
					hb.hurt(obj, 2, self.object)
					hb.effect(obj, "nausea", 1, 6)
					hb.effect(obj, "slowness", 2, 3)
				end
			end
		end
		return a.t > 1.8
	end,
}

hb.register_boss("cow", {
	animal = "mobs_mc:cow",
	title = S("Bellowmoo the Unmilkable"),
	short = S("Bellowmoo"),
	subtitle = S("Do not try to milk it."),
	hint = S("Your blows barely dent its hide... make it charge into stone!"),
	bar_color = "white",
	egg_colors = {"#443626", "#a1a1a1"},
	scale = 3.2,
	hp = 320,
	damage = 9,
	reach = 1.8,
	speed = 4.5,
	speed_enraged = 5.6,
	melee_interval = 1.5,
	melee_knockback = 10,
	armor = 0.3,
	stun_multiplier = 2.5,
	pitch = 0.45,
	roar = "mobs_mc_cow",
	roar_pitch = 0.3,
	abilities = {stampede, stomp, milk_spray},
	loot = {
		{"mcl_mobitems:cooked_beef", 10, 16},
		{"mcl_mobitems:leather", 8, 12},
	},
	rewards = function()
		return {M .. "behemoth_horn", M .. "everflowing_milk"}
	end,
	xp = 150,
})
