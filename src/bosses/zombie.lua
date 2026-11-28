-- The Rotting Colossus (zombie, husk).
-- Fights: claws the dead up out of the ground around you, swings its arm
-- in a wide fling, and breathes a plague that starves and sickens.
-- Weakness: the head. Its body shrugs off blows (35%), but hits to the
-- head (arrows, or strikes from high ground) deal 300%; three within 10 s
-- make it reel for 4 s. Healing potions burn it like any undead.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local DIRT = "default_dirt.png"
local PLAGUE = "mcl_particles_effect.png^[colorize:#6b8e23:200"

local RISEN = hb.register_minion("risen_zombie", {
	animal = "mobs_mc:zombie",
	description = S("Risen Zombie"),
	scale = 1.0,
	hp = 10,
	damage = 3,
	speed = 4.5,
	lifetime = 45,
	pitch = 0.9,
	textures = {{"mobs_mc_empty.png", "mobs_mc_zombie.png"}},
})

-- Height (above the boss's feet) where a blow landed.
local function hit_height(self, reason)
	local d = reason and reason.direct
	if not d or not d:is_valid() then
		return nil
	end
	local pos = self.object:get_pos()
	if d:is_player() then
		-- Where the attacker's line of sight crosses the boss.
		local eye = vector.offset(d:get_pos(), 0, d:get_properties().eye_height or 1.5, 0)
		local look = d:get_look_dir()
		local h = math.sqrt(look.x * look.x + look.z * look.z)
		if h < 0.05 then
			return eye.y - pos.y
		end
		local dist = math.max(0, hb.hdist(eye, pos) - self._hb_half * 0.6)
		return eye.y + look.y * dist / h - pos.y
	end
	return d:get_pos().y - pos.y
end

function hb.is_headshot(self, reason)
	local y = hit_height(self, reason)
	return y ~= nil and y >= self.collisionbox[5] * 0.74
end

local grave_call = {
	name = "grave_call",
	cooldown = 16,
	range = {0, 30},
	weight = 3,
	start = function(self, a, target, pos)
		hb.hold(self)
		self:set_animation("punch")
		hb.sound("mobs_mc_zombie_growl", pos, 2, 0.4, 64)
		local tpos = target:get_pos()
		local n = self._hb_phase >= 2 and 5 or 3
		a.data.spots = {}
		for i = 1, n do
			local ang = i / n * math.pi * 2 + math.random()
			a.data.spots[i] = vector.offset(tpos, math.cos(ang) * 4, 0, math.sin(ang) * 4)
		end
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		local d = a.data
		d.fx = (d.fx or 0) - dtime
		if d.fx <= 0 and not d.risen then
			d.fx = 0.15
			for _, s in ipairs(d.spots) do
				hb.burst(s, {texture = DIRT, amount = 6, radius = 0.5, y1 = 0.2, speed = 1.5, up = 4, size = 2, life = 0.6})
			end
		end
		if a.t > 1.2 and not d.risen then
			d.risen = true
			hb.sound("mobs_mc_zombie_door_break", pos, 0.8, 0.7, 48)
			local cap = self._hb_phase >= 2 and 7 or 5
			for _, s in ipairs(d.spots) do
				hb.summon(self, RISEN, 1, cap, nil, s)
			end
		end
		return a.t > 1.6
	end,
}

local fling = {
	name = "fling",
	cooldown = 8,
	range = {0, 6},
	weight = 3,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.face(self, target:get_pos())
		self:set_animation("punch")
		hb.sound("mobs_mc_zombie_growl", pos, 1.5, 0.5, 32)
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		if a.t > 0.6 and not a.data.swung then
			a.data.swung = true
			local dir = hb.yaw_to_dir(self:get_yaw())
			local r = self._hb_half + 3
			hb.sound("default_punch", pos, 2, 0.4, 32)
			hb.burst(hb.mouth_pos(self, pos, 0.6), {texture = "mcl_particles_smoke.png", amount = 16, radius = 1.2, speed = 4, size = 3})
			for _, obj in ipairs(hb.victims_near(pos, r, self.object, true)) do
				if hb.in_cone(pos, dir, obj:get_pos(), math.rad(55), r) then
					hb.hurt(obj, 11, self.object)
					hb.knockback(obj, pos, 20, 8)
				end
			end
		end
		return a.t > 1.1
	end,
}

local plague_breath = {
	name = "plague_breath",
	cooldown = 12,
	range = {0, 10},
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.face(self, target:get_pos())
		hb.sound("mobs_mc_zombie_growl", pos, 2, 0.3, 48)
		a.data.hit = {}
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		local mouth, dir = hb.mouth_pos(self, pos, 0.85)
		core.add_particlespawner({
			amount = 6, time = 0.1,
			pos = {min = vector.offset(mouth, -0.3, -0.3, -0.3), max = vector.offset(mouth, 0.3, 0.3, 0.3)},
			vel = {min = vector.new(dir.x * 6 - 1.5, -3, dir.z * 6 - 1.5), max = vector.new(dir.x * 9 + 1.5, -1, dir.z * 9 + 1.5)},
			exptime = {min = 0.8, max = 1.2},
			size = {min = 3, max = 5},
			texture = PLAGUE,
		})
		for _, obj in ipairs(hb.victims_near(pos, 10, self.object, false)) do
			if not a.data.hit[obj] and hb.in_cone(pos, dir, obj:get_pos(), math.rad(30), 10) then
				a.data.hit[obj] = true
				hb.hurt(obj, 3, self.object)
				hb.effect(obj, "hunger", 3, 10)
				hb.effect(obj, "nausea", 1, 6)
			end
		end
		return a.t > 1.5
	end,
}

hb.register_boss("zombie", {
	animal = "mobs_mc:zombie",
	also = {"mobs_mc:husk"},
	hostile = true,
	title = S("The Rotting Colossus"),
	subtitle = S("The grave could not hold it."),
	hint = S("Its rotten bulk soaks up your blows... aim for the head!"),
	bar_color = "green",
	egg_colors = {"#00afaf", "#5a1010"},
	scale = 3.0,
	hp = 360,
	damage = 9,
	reach = 2.4,
	speed = 3.8,
	speed_enraged = 4.6,
	melee_interval = 1.4,
	melee_knockback = 9,
	armor = 0.35,
	stun_multiplier = 2.5,
	pitch = 0.45,
	roar = "mobs_mc_zombie_growl",
	roar_pitch = 0.3,
	awaken_particle = DIRT,
	abilities = {grave_call, fling, plague_breath},
	on_melee = function(self)
		self:set_animation("punch")
	end,
	damage_multiplier = function(self, reason)
		if not hb.is_headshot(self, reason) then
			return 0.35
		end
		local rt = hb.rt(self)
		local now = core.get_us_time() / 1e6
		local kept = {}
		for _, t in ipairs(rt.headshots or {}) do
			if now - t < 10 then
				kept[#kept + 1] = t
			end
		end
		kept[#kept + 1] = now
		rt.headshots = kept
		local p = hb.reason_player(reason)
		if #kept >= 3 and not hb.stunned(self) then
			rt.headshots = {}
			core.after(0, function()
				if self.object:is_valid() and self._hb_state == "fight" then
					hb.stun(self, 4, S("The Colossus reels!"))
				end
			end)
		elseif p then
			hb.actionbar(p, S("Headshot!"), "green")
		end
		return 3.0
	end,
	on_enrage = function(self, pos)
		local target = hb.rt(self).target
		if target and target:is_valid() then
			hb.force_ability(self, "grave_call", target, pos)
		end
	end,
	loot = {
		{"mcl_mobitems:rotten_flesh", 10, 20},
		{"mcl_core:iron_ingot", 2, 5},
		{"mcl_farming:carrot_item", 1, 3},
		{"mcl_farming:potato_item", 1, 3},
	},
	rewards = function()
		return {M .. "gravewalker_shroud", M .. "iron_stomach"}
	end,
	xp = 140,
})
