-- Rattleshanks the Longbow (skeleton, stray).
-- Fights: fans of arrows, arrows shot high into the sky that rain down on
-- marked spots, and a slow great draw that looses an exploding bone
-- arrow. When enraged it lights its arrows (they set you on fire). A
-- stray's arrows slow.
-- Weakness: interrupt the great draw. It is all hard bone and turns most
-- blows aside (30%), but while it draws it takes 160%, and 18 damage
-- during the draw breaks it: staggered for 5 s, taking 250%.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local BONE = "mcl_core_bone_block_side.png"
local DUST = "mcl_particles_bonemeal.png"
local ARROW_SPEED = 42
local ARROW_GRAVITY = 9.81
local ARROW_DAMAGE = 2
local DRAW_BREAK = 18

local FLAME = "mcl_particles_fire_flame.png"
local ARROW_MESH = "mcl_bows_arrow.b3d"
local ARROW_TEX = "mcl_bows_arrow.png"

local function is_stray(self)
	return self._hb_from == "mobs_mc:stray"
end

-- Arms up holding the bow (Mineclonia's skeleton "shoot" pose) while it
-- fights; hanging down while it grows, reels or falls.
local AIM_POSE = {
	["arm.right"] = vector.new(90, 0, 90),
	["arm.left"] = vector.new(110, 0, 90),
}

local function set_aiming(self, on)
	if self._hb_aiming == on then
		return
	end
	self._hb_aiming = on
	for bone, rot in pairs(AIM_POSE) do
		if on then
			self.object:set_bone_override(bone, {
				rotation = {vec = vector.apply(rot, math.rad), absolute = true, interpolation = 0.1},
			})
		else
			self.object:set_bone_override(bone, nil)
		end
	end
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

local function shoot(self, from, dir, burning)
	local arrow = is_stray(self) and core.registered_items["mcl_potions:slowness_arrow"]
		and "mcl_potions:slowness_arrow" or "mcl_bows:arrow"
	if rawget(_G, "mcl_bows") and mcl_bows.shoot_arrow then
		-- mcl arrows deal damage x speed / 20: about 5 each at this speed.
		local obj = mcl_bows.shoot_arrow(arrow, from, dir, hb.dir_to_yaw(dir), self.object,
			ARROW_SPEED / 60, ARROW_DAMAGE * hb.settings.damage_mult, false, nil, false)
		-- A burning arrow sets whatever it hits alight (as after flying
		-- through fire or lava).
		if burning and obj and rawget(_G, "mcl_burning") then
			mcl_burning.set_on_fire(obj, 8)
		end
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

-- A huge bone-white arrow that points along its flight like any arrow.
hb.register_projectile("great_arrow", {
	visual = "mesh",
	mesh = ARROW_MESH,
	textures = {ARROW_TEX .. "^[multiply:#efe6cf"},
	visual_size = {x = -3, y = 3},
	orient = "arrow",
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
			hb.actionbar(player, S("Rattleshanks draws its great bow!"), "yellow")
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
			hb.stun(self, 5, S("Rattleshanks' draw is broken!"))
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

-- Arrows for show in the arrow rain: they point along their flight and
-- pass through creatures (the rain's damage is dealt where it lands).
hb.register_projectile("rain_arrow", {
	visual = "mesh",
	mesh = ARROW_MESH,
	textures = {ARROW_TEX},
	visual_size = {x = -1, y = 1},
	orient = "arrow",
	lifetime = 2,
	on_step = function(self)
		return self.data.rise and self.age > 0.5
	end,
	on_hit_object = function()
		return false
	end,
	on_hit_node = function()
		return true
	end,
})

local RAIN_FALL = 1.0
local RAIN_LAND = 1.5

local arrow_rain = {
	name = "arrow_rain",
	cooldown = 9,
	range = {0, 26},
	weight = 3,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.face(self, target:get_pos())
		hb.sound("mcl_bows_bow_shoot", pos, 2, 0.5, 48)
		local tpos = target:get_pos()
		a.data.spots = {vector.copy(tpos)}
		for _ = 1, self._hb_phase >= 2 and 3 or 2 do
			a.data.spots[#a.data.spots + 1] = vector.offset(tpos, (math.random() - 0.5) * 10, 0, (math.random() - 0.5) * 10)
		end
		-- Straight up into the sky.
		local from = bow_pos(self, pos)
		for _ = 1, 5 do
			local v = vector.new((math.random() - 0.5) * 3, 40, (math.random() - 0.5) * 3)
			hb.launch("rain_arrow", from, v, self.object, {rise = true})
		end
		for _, player in ipairs(hb.players_near(pos, 40)) do
			hb.actionbar(player, S("Arrows in the sky... get off the marks!"), "yellow")
		end
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		local d = a.data
		if d.landed then
			return a.t > RAIN_LAND + 0.3
		end
		d.fx = (d.fx or 0) - dtime
		if d.fx <= 0 then
			d.fx = 0.15
			for _, s in ipairs(d.spots) do
				hb.ring(s, 2, DUST, {count = 12, size = 2, spread = 0.2, up = 0.4, life = 0.4})
			end
		end
		if a.t > RAIN_FALL and not d.falling then
			d.falling = true
			-- Coming down: they land on the marks about half a second later.
			for _, s in ipairs(d.spots) do
				for _ = 1, 4 do
					local p = vector.offset(s, (math.random() - 0.5) * 3, 16, (math.random() - 0.5) * 3)
					hb.launch("rain_arrow", p, vector.new(0.3, -32, 0), self.object)
				end
			end
		end
		if a.t > RAIN_LAND then
			d.landed = true
			hb.sound("mcl_bows_hit_other", pos, 1.5, 0.8, 48)
			-- Overlapping marks still hit each victim once.
			local hit = {}
			for _, s in ipairs(d.spots) do
				hb.burst(s, {texture = DUST, amount = 10, radius = 1.2, y1 = 0.1, speed = 1, up = 2, size = 2, life = 0.5})
				for _, obj in ipairs(hb.victims_near(s, 2, self.object, true)) do
					if not hit[obj] and math.abs(obj:get_pos().y - s.y) < 2.5 then
						hit[obj] = true
						hb.hurt(obj, 9, self.object, "arrow")
					end
				end
			end
		end
		return false
	end,
}

-- Enraged: it lights its arrows and looses two fans of burning ones.
local fire_volley = {
	name = "fire_volley",
	cooldown = 12,
	range = {5, 40},
	phase = 2,
	weight = 3,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("fire_flint_and_steel", pos, 2, 0.6, 32)
		a.data.shots = 2
		a.data.next = 0.8
		for _, player in ipairs(hb.players_near(pos, 40)) do
			hb.actionbar(player, S("Rattleshanks lights its arrows!"), "gold")
		end
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local tpos = vector.offset(target:get_pos(), 0, 1, 0)
		hb.face(self, tpos)
		local d = a.data
		local from = bow_pos(self, pos)
		d.fx = (d.fx or 0) - dtime
		if d.fx <= 0 then
			d.fx = 0.1
			hb.burst(from, {texture = FLAME, amount = 3, radius = 0.4, speed = 0.4, up = 1, size = 2, life = 0.4, glow = 14, gravity = 0})
		end
		if d.shots > 0 and a.t >= d.next then
			d.shots = d.shots - 1
			d.next = a.t + 0.6
			local dir = aim(from, tpos)
			for i = 1, 5 do
				shoot(self, from, rotate_y(dir, (i - 3) * math.rad(8)), true)
			end
			hb.sound("mcl_bows_bow_shoot", pos, 1.5, 0.6, 48)
		end
		return d.shots <= 0 and a.t > d.next
	end,
}

hb.register_boss("skeleton", {
	animal = "mobs_mc:skeleton",
	also = {"mobs_mc:stray"},
	hostile = true,
	title = S("Rattleshanks the Longbow"),
	short = S("Rattleshanks"),
	subtitle = S("It has never once missed. It says."),
	hint = S("Its hard bones turn your blows aside... strike while it draws its great bow!"),
	bar_color = "white",
	egg_colors = {"#c1c1c1", "#5a1010"},
	scale = 3.0,
	wield = "mcl_bows:bow",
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
	abilities = {arrow_volley, great_draw, arrow_rain, fire_volley},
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
	on_step = function(self)
		set_aiming(self, not hb.stunned(self))
	end,
	on_activate = function(self)
		self._hb_drawing = nil
		self._hb_aiming = nil
	end,
	on_death_start = function(self)
		set_aiming(self, false)
	end,
	on_revert = function(self)
		set_aiming(self, false)
	end,
	loot = {
		{"mcl_mobitems:bone", 10, 20},
		{"mcl_bows:arrow", 8, 16},
	},
	rewards = function()
		return {M .. "sovereign_quiver", M .. "bone_meal_sack"}
	end,
	xp = 130,
})
