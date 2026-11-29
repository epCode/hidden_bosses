-- Henrietta Squallbeak (chicken).
-- Fights: takes to the sky, circling and bombing the target with eggs
-- that hatch feral chicks, then screeches and dive-bombs. On the ground
-- it pecks and blasts players away with a feather storm.
-- Weakness: in the air, melee barely reaches it (20%) but arrows and
-- tridents hit for 150% and strain its wings: four hits clip them and it
-- crashes down, dazed and taking 250% damage. It is also dazed for a
-- moment after every dive-bomb.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local FEATHER = "mcla_hidden_bosses_feather.png"
local STRAIN_LIMIT = 4

local CHICK = hb.register_minion("feral_chick", {
	animal = "mobs_mc:chicken",
	description = S("Feral Chick"),
	scale = 0.7,
	hp = 4,
	damage = 2,
	speed = 6,
	lifetime = 35,
	pitch = 1.6,
	def = {
		_no_fall_damage = true,
		gravity_drag = 0.6,
	},
})

hb.register_projectile("boss_egg", {
	visual = "sprite",
	textures = {"mcl_throwing_egg.png"},
	visual_size = {x = 0.6, y = 0.6},
	gravity = 20,
	lifetime = 5,
	on_hit_object = function(self, obj, pos)
		hb.hurt(obj, 3, self.owner)
		hb.knockback(obj, pos, 3, 2)
		hb.sound("mcl_throwing_egg_impact", pos, 1, 0.8, 16)
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		hb.sound("mcl_throwing_egg_impact", hit, 1, 0.7, 16)
		hb.burst(hit, {texture = "mcl_particles_bonemeal.png^[colorize:#fff4c0:200", amount = 8, radius = 0.2, speed = 2, size = 1.5})
		local owner = self.owner and self.owner:is_valid() and self.owner:get_luaentity()
		if owner and owner._hb_boss and math.random() < 0.35 then
			hb.summon(owner, CHICK, 1, owner._hb_phase >= 2 and 6 or 4, nil, vector.offset(hit, 0, 0.5, 0))
		end
		return true
	end,
})

local function clip_wings(self)
	self._hb_clipped = true
end

local skyborne = {
	name = "skyborne",
	cooldown = 13,
	range = {0, 40},
	weight = 4,
	max_time = 22,
	start = function(self, a, target, pos)
		a.data.stage = "rise"
		a.data.angle = math.random() * math.pi * 2
		self._hb_air = true
		self._hb_strain = 0
		self:set_animation("flap")
		hb.sound("mobs_mc_chicken_buck", pos, 1.5, 0.4, 64)
		for _, player in ipairs(hb.players_near(pos, 40)) do
			hb.hint(player, "chicken_sky", S("Henrietta takes to the sky! Shoot her down!"))
		end
	end,
	step = function(self, a, dtime, pos, target)
		local d = a.data
		if not target or not target:is_valid() then
			return true
		end
		local tpos = target:get_pos()
		local enraged = self._hb_phase >= 2
		if d.stage == "rise" or d.stage == "circle" then
			d.angle = d.angle + dtime * (enraged and 0.9 or 0.65)
			local r = 8
			local want = vector.new(tpos.x + math.cos(d.angle) * r, tpos.y + 8, tpos.z + math.sin(d.angle) * r)
			local v = vector.subtract(want, pos)
			local len = vector.length(v)
			if len > 0.05 then
				v = vector.multiply(v, math.min(enraged and 11 or 9, len * 2) / len)
			end
			hb.fly(self, v)
			hb.face(self, tpos)
			if len < 3 then
				d.stage = "circle"
			end
			d.egg = (d.egg or 1.5) - dtime
			if d.stage == "circle" and d.egg <= 0 then
				d.egg = enraged and 1.6 or 2.2
				local from = vector.offset(pos, 0, -0.2, 0)
				for _ = 1, enraged and 5 or 3 do
					local spot = vector.offset(tpos, (math.random() - 0.5) * 5, 0, (math.random() - 0.5) * 5)
					hb.launch("boss_egg", from, hb.ballistic(from, spot, 1.0, 20), self.object)
				end
				hb.sound("mobs_mc_chicken_lay_egg", pos, 1.5, 0.6, 40)
			end
			if a.t > (enraged and 7 or 9) then
				d.stage = "screech"
				d.st = a.t
				hb.sound("mobs_mc_chicken_hurt", pos, 2, 0.5, 64)
			end
			return false
		elseif d.stage == "screech" then
			hb.fly(self, vector.zero())
			hb.face(self, tpos)
			if math.floor(a.t * 10) % 2 == 0 then
				hb.burst(pos, {texture = FEATHER, amount = 2, radius = self._hb_half, size = 2, life = 0.6})
			end
			if a.t - d.st > 0.8 then
				d.stage = "dive"
				d.dt = a.t
				d.dir = vector.direction(pos, vector.offset(tpos, 0, 0.5, 0))
				self:set_animation("stand")
			end
			return false
		elseif d.stage == "dive" then
			hb.fly(self, vector.multiply(d.dir, 22))
			local mr = hb.rt(self).moveresult
			local close = vector.distance(pos, tpos) < self._hb_half + 1.5
			if close or (mr and (mr.touching_ground or mr.collides)) or a.t - d.dt > 2.5 then
				hb.release(self)
				self._hb_air = false
				local radius = self._hb_half + 5
				hb.sound("tnt_explode", pos, 0.8, 0.7, 48)
				hb.ring(pos, radius, "mcl_particles_smoke.png", {size = 5})
				hb.burst(pos, {texture = FEATHER, amount = 30, radius = self._hb_half, speed = 6, up = 6, size = 3})
				for _, obj in ipairs(hb.victims_near(pos, radius, self.object, true)) do
					hb.hurt(obj, 10 * math.max(0.4, 1 - vector.distance(obj:get_pos(), pos) / radius), self.object)
					hb.knockback(obj, pos, 10, 7)
				end
				hb.stun(self, 2.5, S("Henrietta crash-lands, dazed!"))
				return true
			end
			return false
		end
		return true
	end,
	finish = function(self)
		self._hb_air = false
		hb.release(self)
		self:set_animation("stand")
	end,
}

local feather_storm = {
	name = "feather_storm",
	cooldown = 9,
	range = {0, 10},
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		self:set_animation("flap")
		hb.sound("mobs_mc_chicken_buck", pos, 1.5, 0.5, 40)
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		hb.burst(vector.offset(pos, 0, self.collisionbox[5] * 0.5, 0), {
			texture = FEATHER, amount = 6, radius = self._hb_half, speed = 9, up = 3, size = 2, life = 0.8, gravity = -1,
		})
		if a.t > 0.6 and not a.data.gust then
			a.data.gust = true
			for _, obj in ipairs(hb.victims_near(pos, 11, self.object, true)) do
				hb.knockback(obj, pos, 17, 5)
				if obj:is_player() then
					hb.effect(obj, "slowness", 1, 3)
				end
			end
		end
		return a.t > 1.2
	end,
	finish = function(self)
		self:set_animation("stand")
	end,
}

hb.register_boss("chicken", {
	animal = "mobs_mc:chicken",
	title = S("Henrietta Squallbeak"),
	short = S("Henrietta"),
	subtitle = S("Which came first? She did."),
	hint = S("Feathers soften your blows... shoot it out of the sky, then strike while it's dazed!"),
	bar_color = "yellow",
	egg_colors = {"#a1a1a1", "#ff0000"},
	scale = 4.2,
	hp = 230,
	damage = 6,
	reach = 1.6,
	speed = 5,
	speed_enraged = 6,
	melee_interval = 1.0,
	armor = 0.5,
	stun_multiplier = 2.5,
	pitch = 0.45,
	roar = "mobs_mc_chicken_buck",
	roar_pitch = 0.35,
	awaken_particle = FEATHER,
	abilities = {skyborne, feather_storm},
	damage_multiplier = function(self, reason)
		if self._hb_air then
			if hb.is_projectile(reason) then
				self._hb_strain = (self._hb_strain or 0) + 1
				if self._hb_strain >= STRAIN_LIMIT then
					clip_wings(self)
				else
					local p = hb.reason_player(reason)
					if p then
						hb.actionbar(p, S("Hit! (@1/@2)", self._hb_strain, STRAIN_LIMIT), "yellow")
					end
				end
				return 1.5
			end
			return 0.2
		end
		if hb.is_projectile(reason) then
			return 1.0
		end
		return 0.5
	end,
	on_step = function(self, rt, pos)
		if self._hb_clipped then
			self._hb_clipped = nil
			self._hb_air = false
			hb.end_ability(self, true)
			hb.release(self)
			hb.burst(pos, {texture = FEATHER, amount = 40, radius = self._hb_half, speed = 5, up = 3, size = 3})
			hb.stun(self, 6, S("Wings clipped! Henrietta crashes down!"))
		end
		return false
	end,
	on_activate = function(self)
		self._hb_air = false
		self._hb_clipped = nil
	end,
	loot = {
		{"mcl_mobitems:feather", 12, 20},
		{"mcl_mobitems:cooked_chicken", 6, 10},
	},
	rewards = function()
		return {M .. "thunder_egg 12", M .. "cluckening_wing"}
	end,
	xp = 120,
})
