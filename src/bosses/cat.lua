-- Tabbitha Pounceworth (cat) and Mottle Pounceworth (ocelot).
-- Fights: slinks off low and quiet to circle round behind you, then
-- pounces; claws in quick flurries; hisses so fiercely you stagger back,
-- frozen; when enraged, calls feral kittens.
-- Its nimble dodging turns most blows aside (35% damage).
-- Weakness: a cat can't resist a fishing bobber. Cast your line at it,
-- or let the bobber float in water nearby, and it stops to play:
-- distracted for 5 s, taking 250%. Catch it while it stalks and it
-- startles.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local PAW = "mcla_hidden_bosses_paw.png"
local FLYING_BOBBER = "mcl_fishing:flying_bobber_entity"
local BOBBER = "mcl_fishing:bobber_entity"

local KITTEN = hb.register_minion("feral_kitten", {
	animal = "mobs_mc:cat",
	description = S("Feral Kitten"),
	scale = 0.8,
	hp = 6,
	damage = 2,
	speed = 8,
	lifetime = 45,
	pitch = 1.5,
	textures = {{"mobs_mc_cat_black.png"}},
})

-- Stalking: low, slow and silent.
local function set_stalking(self, on)
	self._hb_stalking = on or nil
	self.object:set_properties({makes_footstep_sound = not on})
end

local function play_with(self, label)
	local rt = hb.rt(self)
	rt.bobber_cd = 12
	self._hb_playing = true
	hb.stun(self, 5, label or S("@1 can't resist the bobber!", self._hb_spec.short))
end

-- A bobber in water: run over and pounce on it.
local chase_bobber = {
	name = "chase_bobber",
	weight = 0,
	cooldown = 0,
	max_time = 6,
	can_use = function()
		return false
	end,
	start = function(self, a, target, pos)
		a.data.bobber = hb.rt(self).bobber
		set_stalking(self, false)
		hb.sound("mobs_mc_cat_idle", pos, 1.5, 0.5, 32)
	end,
	step = function(self, a, dtime, pos)
		local b = a.data.bobber
		if not b or not b:is_valid() then
			return true
		end
		local bp = b:get_pos()
		if hb.hdist(pos, bp) < self._hb_half + 1.5 then
			play_with(self)
			return true
		end
		local rt = hb.rt(self)
		rt.forced = nil
		self:go_to_pos(bp, self._hb_speed * 1.3, "run")
		rt.wants_move = true
		hb.unstick(self, rt, pos, dtime, nil)
		return false
	end,
}

local stalk = {
	name = "stalk",
	cooldown = 12,
	range = {5, 30},
	weight = 4,
	max_time = 7,
	start = function(self, a, target, pos)
		set_stalking(self, true)
		hb.sound("mobs_mc_cat_idle", pos, 0.6, 0.5, 16)
		for _, player in ipairs(hb.players_near(pos, 40)) do
			hb.actionbar(player, S("@1 slinks off low and quiet... watch your back!", self._hb_spec.short), "light_purple")
		end
	end,
	step = function(self, a, dtime, pos, target)
		if not target or not target:is_valid() then
			return true
		end
		local d = a.data
		local rt = hb.rt(self)
		local tpos = target:get_pos()
		d.paw = (d.paw or 0) - dtime
		if d.paw <= 0 then
			d.paw = 0.3
			core.add_particle({
				pos = vector.offset(pos, (math.random() - 0.5) * self._hb_half, 0.05, (math.random() - 0.5) * self._hb_half),
				expirationtime = 2.5, size = 4, texture = PAW,
			})
		end
		if not d.lunge then
			local look = target:is_player() and target:get_look_dir() or hb.yaw_to_dir(0)
			local back = vector.normalize(vector.new(look.x, 0, look.z))
			if vector.length(back) < 0.1 then
				back = hb.hdir(tpos, pos)
			end
			local behind = vector.subtract(tpos, vector.multiply(back, self._hb_half + 3))
			rt.forced = nil
			self:go_to_pos(behind, self._hb_speed * 1.2, "crouch")
			rt.wants_move = true
			hb.unstick(self, rt, pos, dtime, target)
			if hb.hdist(pos, behind) < 2.5 or a.t > 4.5 then
				d.lunge = a.t
				set_stalking(self, false)
				hb.sound("mobs_mc_cat_hiss", pos, 2, 0.4, 32)
				d.dir = hb.hdir(pos, tpos)
				self:set_yaw(hb.dir_to_yaw(d.dir))
			end
			return false
		end
		hb.drive(self, d.dir.x * 16, d.dir.z * 16, (a.t - d.lunge) < 0.06 and 5 or nil)
		if not d.hit and hb.edge_dist(self, pos, tpos) < 1.4 then
			d.hit = true
			hb.hurt(target, 12, self.object)
			hb.knockback(target, pos, 10, 5)
		end
		return a.t - d.lunge > 0.45
	end,
	finish = function(self)
		set_stalking(self, false)
	end,
}

local claw_flurry = {
	name = "claw_flurry",
	cooldown = 5,
	range = {0, 4},
	weight = 3,
	start = function(self, a)
		hb.hold(self)
		a.data.n = 0
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local d = a.data
		hb.face(self, target:get_pos())
		if d.n < 3 and a.t >= 0.25 * (d.n + 1) then
			d.n = d.n + 1
			hb.sound("mobs_mc_cat_hiss", pos, 1, 0.8 + d.n * 0.1, 24)
			local dir = hb.yaw_to_dir(self:get_yaw())
			hb.burst(hb.mouth_pos(self, pos, 0.5), {texture = "mcl_particles_crit.png", amount = 8, radius = 0.6, speed = 3, size = 2})
			for _, obj in ipairs(hb.victims_near(pos, self._hb_half + 2.5, self.object, true)) do
				if hb.in_cone(pos, dir, obj:get_pos(), math.rad(60), self._hb_half + 2.5) then
					hb.hurt(obj, 4, self.object)
					hb.knockback(obj, pos, 4, 2)
				end
			end
		end
		return a.t > 1.0
	end,
}

-- Arches its back and hisses: whoever is close stumbles back, frozen
-- stiff for a moment (the way creepers run from a cat).
local hiss = {
	name = "hiss",
	cooldown = 14,
	range = {0, 10},
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.face(self, target:get_pos())
		hb.sound("mobs_mc_cat_hiss", pos, 2.5, 0.3, 48)
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		if a.t > 0.4 and not a.data.done then
			a.data.done = true
			local r = self._hb_half + 7
			hb.ring(pos, r, "mcl_particles_smoke.png", {size = 3, up = 1})
			for _, obj in ipairs(hb.victims_near(pos, r, self.object, true)) do
				hb.knockback(obj, pos, 12, 4)
				hb.effect(obj, "slowness", 3, 2.5)
			end
		end
		return a.t > 1.0
	end,
}

local kittens = {
	name = "kittens",
	cooldown = 18,
	range = {0, 30},
	phase = 2,
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_cat_idle", pos, 2, 0.7, 48)
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		if a.t > 0.5 and not a.data.done then
			a.data.done = true
			hb.summon(self, KITTEN, 3, 5)
		end
		return a.t > 1.0
	end,
}

local function check_bobbers(self, rt, pos)
	if (rt.bobber_cd or 0) > 0 or hb.stunned(self) then
		return
	end
	local center = vector.offset(pos, 0, self.collisionbox[5] * 0.5, 0)
	for obj in core.objects_inside_radius(center, 16) do
		local ent = obj:get_luaentity()
		local name = ent and ent.name
		if name == FLYING_BOBBER and vector.distance(obj:get_pos(), center) < self._hb_half + 2.5 then
			play_with(self)
			return
		elseif name == BOBBER and not ent._hooked then
			local a = rt.ability
			if not (a and a.def.name == "chase_bobber") then
				rt.bobber = obj
				hb.force_ability(self, "chase_bobber", rt.target, pos)
			end
			return
		end
	end
end

local function make_spec(animal, title, short, egg)
	return {
		animal = animal,
		setting = "cat",
		title = title,
		short = short,
		subtitle = S("She was napping. Now she is not."),
		hint = S("She's too quick to hit... dangle a fishing line in front of her!"),
		bar_color = "light_purple",
		egg_colors = egg,
		scale = 3.4,
		hp = 220,
		damage = 6,
		reach = 1.8,
		speed = 7.5,
		speed_enraged = 9,
		melee_interval = 0.7,
		armor = 0.35,
		stun_multiplier = 2.5,
		pitch = 0.5,
		roar = "mobs_mc_cat_hiss",
		roar_pitch = 0.3,
		abilities = {stalk, claw_flurry, hiss, kittens, chase_bobber},
		on_step = function(self, rt, pos, dtime)
			rt.bobber_cd = math.max(0, (rt.bobber_cd or 0) - dtime)
			rt.bobber_scan = (rt.bobber_scan or 0) - dtime
			if rt.bobber_scan <= 0 then
				rt.bobber_scan = 0.1
				check_bobbers(self, rt, pos)
			end
			return false
		end,
		on_damaged = function(self, reason)
			if self._hb_stalking then
				hb.stun(self, 1.5, S("Caught sneaking! @1 startles!", self._hb_spec.short))
			end
		end,
		on_stun = function(self)
			set_stalking(self, false)
			self:set_animation(self._hb_playing and "sit" or "stand")
		end,
		on_stun_end = function(self)
			self._hb_playing = nil
		end,
		on_activate = function(self)
			self._hb_stalking = nil
			self._hb_playing = nil
		end,
		loot = {
			{"mcl_mobitems:string", 4, 8},
			{"mcl_fishing:fish_raw", 3, 6},
		},
		rewards = function()
			return {M .. "creeper_shoo_collar", M .. "velvet_paws"}
		end,
		xp = 120,
	}
end

hb.register_boss("cat", make_spec("mobs_mc:cat", S("Tabbitha Pounceworth"), S("Tabbitha"), {"#efefef", "#4b0082"}))
hb.register_boss("ocelot", make_spec("mobs_mc:ocelot", S("Mottle Pounceworth"), S("Mottle"), {"#efde7d", "#4b0082"}))
