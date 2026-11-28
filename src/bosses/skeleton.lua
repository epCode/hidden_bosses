-- The Bone Sovereign (skeleton, stray).
-- Fights: fans of arrows, bone spikes that burst out of the ground under
-- you, and a slow great draw that looses an exploding bone arrow. When
-- enraged it raises skeleton guards. A stray's arrows slow.
-- Weakness: interrupt the great draw. Its bones turn most blows aside
-- (30%), but while it draws it takes 160%, and 18 damage during the draw
-- breaks it: staggered for 5 s, taking 250%.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local BONE = "mcl_core_bone_block_side.png"
local DUST = "mcl_particles_bonemeal.png"
local ARROW_SPEED = 42
local ARROW_GRAVITY = 9.81
local ARROW_DAMAGE = 2
local DRAW_BREAK = 18

local GUARD = hb.register_minion("bone_guard", {
	animal = "mobs_mc:skeleton",
	description = S("Bone Guard"),
	scale = 1.0,
	hp = 10,
	damage = 3,
	speed = 4.5,
	lifetime = 45,
	pitch = 1.1,
	textures = {{"mobs_mc_empty.png", "mobs_mc_empty.png", "mobs_mc_skeleton.png"}},
})

local function is_stray(self)
	return self._hb_from == "mobs_mc:stray"
end

local function bow_pos(self, pos)
	return (hb.mouth_pos(self, pos, 0.7))
end

-- Direction from `from` that lands an arrow on `to`, allowing for drop.
local function aim(from, to)
	local d = vector.subtract(to, from)
	local t = vector.length(d) / ARROW_SPEED
	d.y = d.y + 0.5 * ARROW_GRAVITY * t * t
	return vector.normalize(d)
end

local function rotate_y(v, a)
	local c, s = math.cos(a), math.sin(a)
	return vector.new(v.x * c - v.z * s, v.y, v.x * s + v.z * c)
end

local function shoot(self, from, dir)
	local arrow = is_stray(self) and core.registered_items["mcl_potions:slowness_arrow"]
		and "mcl_potions:slowness_arrow" or "mcl_bows:arrow"
	if rawget(_G, "mcl_bows") and mcl_bows.shoot_arrow then
		-- mcl arrows deal damage x speed / 20: about 5 each at this speed.
		mcl_bows.shoot_arrow(arrow, from, dir, hb.dir_to_yaw(dir), self.object,
			ARROW_SPEED / 60, ARROW_DAMAGE * hb.settings.damage_mult, false, nil, false)
	else
		hb.launch("bone_shard", from, vector.multiply(dir, 30), self.object)
	end
end

hb.register_projectile("bone_shard", {
	visual = "sprite",
	textures = {"mcl_mobitems_bone.png"},
	visual_size = {x = 0.5, y = 0.5},
	gravity = 6,
	lifetime = 4,
	spin = 12,
	on_hit_object = function(self, obj)
		hb.hurt(obj, 5, self.owner)
		return true
	end,
})

local arrow_volley = {
	name = "arrow_volley",
	cooldown = 5,
	range = {5, 40},
	weight = 4,
	start = function(self, a)
		hb.hold(self)
		a.data.shots = self._hb_phase >= 2 and 3 or 2
		a.data.next = 0.4
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local tpos = vector.offset(target:get_pos(), 0, 1, 0)
		hb.face(self, tpos)
		local d = a.data
		if d.shots > 0 and a.t >= d.next then
			d.shots = d.shots - 1
			d.next = a.t + 0.5
			local from = bow_pos(self, pos)
			local dir = aim(from, tpos)
			local fan = self._hb_phase >= 2 and 5 or 3
			for i = 1, fan do
				shoot(self, from, rotate_y(dir, (i - (fan + 1) / 2) * math.rad(7)))
			end
			hb.sound("mcl_bows_bow_shoot", pos, 1.5, 0.6, 48)
		end
		return d.shots <= 0 and a.t > d.next
	end,
}

hb.register_projectile("great_arrow", {
	visual = "sprite",
	textures = {"mcla_hidden_bosses_great_arrow.png"},
	visual_size = {x = 1.6, y = 1.6},
	gravity = 3,
	lifetime = 5,
	glow = 8,
	on_step = function(self)
		local p = self.object:get_pos()
		if p then
			hb.burst(p, {texture = DUST, amount = 2, radius = 0.1, speed = 0.3, size = 2, life = 0.5, gravity = 0})
		end
	end,
	on_hit_object = function(self, obj, pos)
		-- 10 plus the 6 of the blast.
		hb.hurt(obj, 10, self.owner)
		hb.blast(pos, 3, 6, self.owner, {except = self.owner, gain = 0.6, pitch = 1.3})
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		hb.blast(hit, 3, 6, self.owner, {except = self.owner, gain = 0.6, pitch = 1.3})
		return true
	end,
})

local great_draw = {
	name = "great_draw",
	cooldown = 12,
	range = {6, 45},
	weight = 3,
	max_time = 5,
	start = function(self, a, target, pos)
		hb.hold(self)
		local rt = hb.rt(self)
		rt.draw_dmg = 0
		self._hb_drawing = true
		hb.sound("mobs_mc_skeleton_random", pos, 2, 0.4, 64)
		for _, player in ipairs(hb.players_near(pos, 48)) do
			hb.actionbar(player, S("The Bone Sovereign draws its great bow!"), "yellow")
		end
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local rt = hb.rt(self)
		local tpos = vector.offset(target:get_pos(), 0, 1, 0)
		hb.face(self, tpos)
		local from = bow_pos(self, pos)
		if (rt.draw_dmg or 0) >= DRAW_BREAK then
			hb.burst(from, {texture = BONE, amount = 20, radius = 0.6, speed = 4, size = 2})
			hb.sound("mobs_mc_skeleton_hurt", pos, 2, 0.5, 48)
			hb.stun(self, 5, S("The Sovereign's draw is broken!"))
			return true
		end
		local draw = self._hb_phase >= 2 and 2.1 or 2.6
		if a.t < draw then
			a.data.fx = (a.data.fx or 0) - dtime
			if a.data.fx <= 0 then
				a.data.fx = 0.1
				local f = a.t / draw
				hb.burst(from, {texture = "mcl_particles_crit.png^[colorize:#fff2b0:200", amount = math.floor(2 + f * 6),
					radius = 0.4 + f, speed = 0.5, size = 2, life = 0.4, glow = 12, gravity = 0})
			end
			return false
		end
		local t = vector.distance(from, tpos) / 34
		hb.launch("great_arrow", from, hb.ballistic(from, tpos, t, 3), self.object)
		hb.sound("mcl_bows_bow_shoot", pos, 2, 0.4, 64)
		return true
	end,
	finish = function(self)
		self._hb_drawing = nil
	end,
}

local bone_spikes = {
	name = "bone_spikes",
	cooldown = 9,
	range = {0, 22},
	weight = 3,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_skeleton_random", pos, 1.5, 0.5, 48)
		local tpos = target:get_pos()
		a.data.spots = {vector.copy(tpos)}
		for _ = 1, self._hb_phase >= 2 and 3 or 2 do
			a.data.spots[#a.data.spots + 1] = vector.offset(tpos, (math.random() - 0.5) * 10, 0, (math.random() - 0.5) * 10)
		end
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		local d = a.data
		if not d.burst then
			d.fx = (d.fx or 0) - dtime
			if d.fx <= 0 then
				d.fx = 0.15
				for _, s in ipairs(d.spots) do
					hb.ring(s, 2, DUST, {count = 12, size = 2, spread = 0.2, up = 0.4, life = 0.4})
				end
			end
			if a.t > 0.9 then
				d.burst = true
				hb.sound("mobs_mc_skeleton_hurt", pos, 1.5, 0.4, 48)
				-- Overlapping spots still hit each victim once.
				local hit = {}
				for _, s in ipairs(d.spots) do
					hb.burst(s, {texture = BONE, amount = 14, radius = 0.8, y1 = 0.2, speed = 1, up = 11, size = 3, life = 0.6, gravity = -20})
					for _, obj in ipairs(hb.victims_near(s, 2, self.object, true)) do
						if not hit[obj] then
							hit[obj] = true
							hb.hurt(obj, 10, self.object)
							obj:add_velocity(vector.new(0, 12, 0))
						end
					end
				end
			end
			return false
		end
		return a.t > 1.3
	end,
}

local raise_guard = {
	name = "raise_guard",
	cooldown = 18,
	range = {0, 30},
	phase = 2,
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_skeleton_random", pos, 2, 0.3, 48)
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		if a.t > 0.6 and not a.data.done then
			a.data.done = true
			hb.summon(self, GUARD, 3, 4)
		end
		return a.t > 1.0
	end,
}

hb.register_boss("skeleton", {
	animal = "mobs_mc:skeleton",
	also = {"mobs_mc:stray"},
	hostile = true,
	title = S("The Bone Sovereign"),
	subtitle = S("It commands the arrows of the dead."),
	hint = S("Its bones turn your blows aside... strike while it draws its great bow!"),
	bar_color = "white",
	egg_colors = {"#c1c1c1", "#5a1010"},
	scale = 3.0,
	hp = 280,
	damage = 6,
	reach = 2.0,
	speed = 4,
	speed_enraged = 5,
	melee_interval = 1.2,
	armor = 0.3,
	stun_multiplier = 2.5,
	pitch = 0.5,
	roar = "mobs_mc_skeleton_random",
	roar_pitch = 0.3,
	awaken_particle = DUST,
	abilities = {arrow_volley, great_draw, bone_spikes, raise_guard},
	damage_multiplier = function(self)
		if self._hb_drawing then
			return 1.6
		end
	end,
	on_damaged = function(self, reason, damage)
		if self._hb_drawing then
			local rt = hb.rt(self)
			rt.draw_dmg = (rt.draw_dmg or 0) + damage
		end
	end,
	on_activate = function(self)
		self._hb_drawing = nil
	end,
	loot = {
		{"mcl_mobitems:bone", 10, 20},
		{"mcl_bows:arrow", 8, 16},
	},
	rewards = function()
		return {M .. "sovereign_quiver", M .. "ossuary_staff"}
	end,
	xp = 130,
})
