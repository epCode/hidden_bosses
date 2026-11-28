-- The Gelatinous Monarch (slime) and the Molten Monarch (magma cube).
-- Fights: bounds after you and lands in huge slams, spits sticky globs
-- that slow (molten globs burn), sheds slimelets when struck hard, and
-- when enraged shakes loose a whole brood.
-- Weakness: cold. Its jelly soaks up blows (40%), but every snowball
-- chills it and slows it down; six chills freeze it solid for 6 s, and
-- frozen it takes 300%. Frostbite Cleaver blows chill it twice. Water
-- also cools the Molten Monarch.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local CHILL_MAX = 6
local ICY = "^[colorize:#a0d8ff:150"

local function register_slimelet(key, animal, description)
	return hb.register_minion(key, {
		animal = animal,
		description = description,
		scale = 0.6,
		hp = 4,
		damage = 2,
		speed = 5,
		lifetime = 40,
		pitch = 1.5,
	})
end

local SLIMELET = register_slimelet("slimelet", "mobs_mc:slime_small", S("Slimelet"))
local EMBERLET = register_slimelet("emberlet", "mobs_mc:magma_cube_small", S("Emberlet"))

local function molten(self)
	return self._hb_spec.molten
end

local function brood(self)
	return molten(self) and EMBERLET or SLIMELET
end

local function base_speed(self)
	local spec = self._hb_spec
	return self._hb_phase >= 2 and spec.speed_enraged or spec.speed
end

local function chill(self, amount, player)
	if self._hb_frozen then
		return
	end
	local rt = hb.rt(self)
	rt.chill = (rt.chill or 0) + amount
	rt.chill_t = 0
	local pos = self.object:get_pos()
	hb.burst(vector.offset(pos, 0, self.collisionbox[5] * 0.5, 0), {
		texture = "weather_pack_snow_snowflake1.png", amount = 12, radius = self._hb_half * 0.7, speed = 2, size = 2,
	})
	if rt.chill >= CHILL_MAX then
		rt.chill = 0
		self._hb_frozen = true
		self:add_texture_mod(ICY)
		hb.sound("default_ice_dug", pos, 2, 0.5, 32)
		core.after(0, function()
			if self.object:is_valid() and self._hb_state == "fight" then
				hb.stun(self, 6, S("Frozen solid! Shatter it!"))
			end
		end)
	elseif player then
		hb.actionbar(player, S("Chilled! (@1/@2)", rt.chill, CHILL_MAX), "aqua")
	end
end

hb.register_projectile("gel_glob", {
	visual = "sprite",
	textures = {"mcl_mobitems_slimeball.png"},
	visual_size = {x = 0.6, y = 0.6},
	gravity = 12,
	lifetime = 5,
	spin = 6,
	on_hit_object = function(self, obj, pos)
		hb.hurt(obj, 3, self.owner)
		hb.effect(obj, "slowness", 3, 4)
		if self.data.molten then
			mcl_burning.set_on_fire(obj, 3)
		end
		hb.sound("green_slime_land", pos, 1, 1.4, 16)
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		hb.burst(hit, {texture = self.data.molten and "mcl_mobitems_magma_cream.png" or "mcl_mobitems_slimeball.png",
			amount = 6, radius = 0.3, speed = 2, size = 1.5})
		return true
	end,
})

local gel_glob = {
	name = "gel_glob",
	cooldown = 5,
	range = {5, 30},
	weight = 3,
	start = function(self, a)
		hb.hold(self)
		a.data.left = self._hb_phase >= 2 and 4 or 3
		a.data.next = 0.3
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local tpos = vector.offset(target:get_pos(), 0, 0.8, 0)
		hb.face(self, tpos)
		local d = a.data
		if d.left > 0 and a.t >= d.next then
			d.left = d.left - 1
			d.next = a.t + 0.3
			local mouth = hb.mouth_pos(self, pos, 0.5)
			local aim = vector.offset(tpos, (math.random() - 0.5) * 2, 0, (math.random() - 0.5) * 2)
			local t = vector.distance(mouth, aim) / 18
			local obj = hb.launch("gel_glob", mouth, hb.ballistic(mouth, aim, t, 12), self.object, {molten = molten(self)})
			if obj and molten(self) then
				obj:set_properties({textures = {"mcl_mobitems_magma_cream.png"}, glow = 10})
			end
			hb.sound(self._hb_spec.attack_sound, pos, 1, 0.6, 32)
		end
		return d.left <= 0 and a.t > d.next
	end,
}

local function fling_brood(self, pos, n)
	local spawned = hb.summon(self, brood(self), n, 8)
	for _, obj in ipairs(hb.rt(self).minions or {}) do
		if obj:is_valid() and vector.distance(obj:get_pos(), pos) < self._hb_half + 3 then
			local dir = hb.hdir(pos, obj:get_pos())
			obj:add_velocity(vector.new(dir.x * 6, 6, dir.z * 6))
		end
	end
	return spawned
end

local split_storm = {
	name = "split_storm",
	cooldown = 15,
	range = {0, 30},
	phase = 2,
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound(self._hb_spec.attack_sound, pos, 2, 0.4, 48)
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		local s = self._hb_spec.scale
		hb.apply_scale(self, s * (1 + 0.05 * math.sin(a.t * 30)))
		if a.t > 1.0 and not a.data.done then
			a.data.done = true
			hb.apply_scale(self, s)
			fling_brood(self, pos, 4)
		end
		return a.t > 1.3
	end,
	finish = function(self)
		hb.apply_scale(self, self._hb_spec.scale)
	end,
}

local function make_spec(opts)
	local bounce = hb.leap_ability({
		name = "bounce_slam",
		cooldown = 6,
		range = {3, 22},
		weight = 4,
		windup = 0.6,
		vy = 16,
		radius = 3,
		damage = 12,
		kb = 10,
		up = 7,
		grounded_only = true,
		windup_sound = {opts.jump_sound, 2, 0.4},
		leap_sound = {opts.jump_sound, 2, 0.35},
		land_sound = {opts.land_sound, 2, 0.35},
		land_texture = opts.glob,
	})
	return {
		animal = opts.animal,
		also = opts.also,
		hostile = true,
		setting = "slime",
		molten = opts.molten,
		water_sensitive = opts.molten,
		fire_resistant = opts.molten,
		attack_sound = opts.attack_sound,
		title = opts.title,
		subtitle = opts.subtitle,
		hint = S("Its jelly swallows your blows... freeze it! Throw snowballs."),
		bar_color = opts.molten and "red" or "green",
		egg_colors = opts.egg,
		scale = 2.6,
		hp = 300,
		damage = 8,
		reach = 1.2,
		speed = 4.5,
		speed_enraged = 5.5,
		melee_interval = 1.0,
		melee_knockback = 9,
		armor = 0.4,
		stun_multiplier = 3.0,
		pitch = 0.5,
		roar = opts.attack_sound,
		roar_pitch = 0.3,
		awaken_particle = opts.glob,
		abilities = {bounce, gel_glob, split_storm},
		chase = function(self, rt, target, pos, dtime)
			hb.hop_chase(self, rt, target, pos, dtime, {
				vy = 9, speed = 1.4, cd = 0.6, cd_enraged = 0.35,
				land = function(s, p)
					hb.burst(p, {texture = opts.glob, amount = 6, radius = s._hb_half, speed = 2, up = 2, size = 2})
				end,
			})
		end,
		on_punch = function(self, hitter, caps)
			local g = caps.damage_groups or {}
			local player = hitter and hitter:is_valid() and hitter:is_player() and hitter or nil
			if g.snowball_vulnerable then
				chill(self, 1, player)
			elseif g.water_vulnerable and molten(self) then
				chill(self, 2, player)
			end
		end,
		damage_multiplier = function(self, reason)
			if hb.is_melee(reason) and hb.wielded(reason):get_name() == M .. "frostbite_cleaver" then
				chill(self, 2, hb.reason_player(reason))
			elseif reason.type == "freeze" then
				chill(self, 1, hb.reason_player(reason))
			elseif reason.type == "environment" and molten(self) then
				return 1.5
			end
		end,
		on_damaged = function(self, reason, damage)
			if damage >= 8 and not self._hb_frozen then
				fling_brood(self, self.object:get_pos(), 1)
			end
		end,
		on_step = function(self, rt, pos, dtime)
			rt.chill_t = (rt.chill_t or 0) + dtime
			if (rt.chill or 0) > 0 and rt.chill_t > 3 then
				rt.chill = rt.chill - 1
				rt.chill_t = 0
			end
			self._hb_speed = base_speed(self) * (1 - 0.08 * (rt.chill or 0))
			return false
		end,
		on_stun_end = function(self)
			if self._hb_frozen then
				self._hb_frozen = nil
				self:remove_texture_mod(ICY)
				local pos = self.object:get_pos()
				hb.burst(pos, {texture = "mcl_core_ice_packed.png", amount = 30, radius = self._hb_half, y1 = self.collisionbox[5],
					speed = 4, up = 4, size = 2})
				hb.sound("default_break_glass", pos, 1.5, 0.6, 32)
			end
		end,
		on_activate = function(self)
			if self._hb_frozen then
				self._hb_frozen = nil
			end
		end,
		loot = opts.loot,
		rewards = function()
			return {M .. "royal_jelly 6", M .. "jellyhammer"}
		end,
		xp = 130,
	}
end

hb.register_boss("slime", make_spec({
	animal = "mobs_mc:slime_big",
	also = {"mobs_mc:slime_small"},
	title = S("The Gelatinous Monarch"),
	subtitle = S("All hail the wobbling king."),
	egg = {"#52a03e", "#7ebf6d"},
	glob = "mcl_mobitems_slimeball.png",
	jump_sound = "green_slime_jump",
	land_sound = "green_slime_land",
	attack_sound = "green_slime_attack",
	loot = {
		{"mcl_mobitems:slimeball", 12, 24},
		{"mcl_core:slimeblock", 1, 2},
	},
}))

hb.register_boss("magma_cube", make_spec({
	animal = "mobs_mc:magma_cube_big",
	also = {"mobs_mc:magma_cube_small"},
	molten = true,
	title = S("The Molten Monarch"),
	subtitle = S("Its throne is a lake of fire."),
	egg = {"#350000", "#fcfc00"},
	glob = "mcl_mobitems_magma_cream.png",
	jump_sound = "mobs_mc_magma_cube_big",
	land_sound = "mobs_mc_magma_cube_big",
	attack_sound = "mobs_mc_magma_cube_attack",
	loot = {
		{"mcl_mobitems:magma_cream", 8, 16},
		{"mcl_nether:magma", 2, 4},
	},
}))
