-- Dame Mumblecap (mooshroom).
-- Fights: spore bursts that poison and sicken, mushroom mines flung around
-- the target that blow up when stepped near, and (enraged) a brood of
-- sporelings. It spreads mycelium where it walks.
-- Weakness: fungal flesh takes 40% damage and regenerates fast while it
-- stands on mycelium. Fire burns the fungus away: while burning it takes
-- 220% damage (fire itself 300%) and can't regenerate.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local SPORE = "mcla_hidden_bosses_spore.png"

local function burning(self)
	return mcl_burning.is_burning(self.object)
end

local MYCELIUM = {
	["mcl_core:mycelium"] = true,
	["mcl_core:podzol"] = true,
	["mcl_mushrooms:red_mushroom_block"] = true,
	["mcl_mushrooms:brown_mushroom_block"] = true,
}

local SPREAD_ON = {"mcl_core:dirt_with_grass", "mcl_core:dirt", "mcl_core:coarse_dirt"}

local function spread_mycelium(self, pos)
	if not hb.settings.griefing then
		return
	end
	local r = math.ceil(self._hb_half + 1)
	local y = math.floor(pos.y - 0.4)
	local nodes = core.find_nodes_in_area(vector.offset(pos, -r, -1, -r), vector.offset(pos, r, 0, r), SPREAD_ON)
	for i = 1, math.min(#nodes, 4) do
		local p = nodes[math.random(#nodes)]
		local above = core.get_node(vector.offset(p, 0, 1, 0))
		if p.y <= y and not hb.solid(above) and not core.is_protected(p, "") then
			core.set_node(p, {name = "mcl_core:mycelium"})
		end
	end
end

-- Shroom mine: lands, arms, explodes when someone comes close.
local function mine_blast(self, pos)
	hb.sound("tnt_explode", pos, 0.5, 1.4, 24)
	hb.burst(pos, {texture = SPORE, amount = 24, radius = 0.4, speed = 5, up = 4, size = 3, glow = 4})
	hb.burst(pos, {texture = "mcl_particles_smoke.png", amount = 14, radius = 0.3, speed = 3, size = 4})
	for _, obj in ipairs(hb.victims_near(pos, 3, self.owner, false)) do
		hb.hurt(obj, 6, self.owner, "explosion")
		hb.knockback(obj, pos, 8, 6)
		hb.effect(obj, "poison", 1, 4)
	end
end

hb.register_projectile("shroom_mine", {
	visual = "sprite",
	textures = {"farming_mushroom_red.png"},
	visual_size = {x = 0.8, y = 0.8},
	gravity = 20,
	lifetime = 16,
	on_hit_object = function(self, obj, pos)
		if self.landed then
			return false
		end
		mine_blast(self, pos)
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		if not self.landed then
			self.landed = true
			self.armed_at = self.age + 0.8
			self.object:set_velocity(vector.zero())
			self.object:set_acceleration(vector.zero())
			self.object:set_pos(vector.offset(npos, 0, 0.9, 0))
			self.object:set_properties({visual_size = {x = 0.9, y = 0.9}})
		end
		return false
	end,
	on_step = function(self, dtime, pos)
		if not self.landed then
			return false
		end
		self.object:set_velocity(vector.zero())
		if self.age > self.armed_at then
			if math.floor(self.age * 4) % 2 == 0 then
				self.object:set_properties({textures = {"farming_mushroom_red.png^[brighten"}})
			else
				self.object:set_properties({textures = {"farming_mushroom_red.png"}})
			end
			for _, obj in ipairs(hb.victims_near(pos, 1.8, self.owner, false)) do
				if not hb.untouchable(obj) then
					mine_blast(self, pos)
					return true
				end
			end
		end
		return false
	end,
	on_expire = function(self, pos)
		if self.landed then
			mine_blast(self, pos)
		end
	end,
	on_punch = function(self, puncher)
		if self.landed and self.object:get_pos() then
			mine_blast(self, self.object:get_pos())
			self.object:remove()
		end
	end,
	pointable = true,
})

local SPORELING = hb.register_minion("sporeling", {
	animal = "mobs_mc:mooshroom",
	description = S("Sporeling"),
	scale = 0.45,
	hp = 8,
	damage = 3,
	speed = 5,
	lifetime = 40,
	on_die = function(self, pos)
		hb.cloud(pos, 2.5, 3, SPORE, self.object, function(obj)
			if obj:is_player() then
				hb.effect(obj, "poison", 1, 3)
			end
		end, false)
	end,
})

local spore_burst = {
	name = "spore_burst",
	cooldown = 8,
	range = {0, 8},
	weight = 3,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_cow_hurt", pos, 1, 0.5, 32)
		hb.attached_spawner(self.object, SPORE, {
			amount = 40, time = 1.0, radius = self._hb_half, y1 = self.collisionbox[5], size = 3, glow = 4,
		})
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		local f = math.min(1, a.t / 1.0)
		hb.apply_scale(self, self._hb_spec.scale * (1 + 0.12 * math.sin(f * math.pi)))
		if a.t >= 1.0 and not a.data.burst then
			a.data.burst = true
			hb.apply_scale(self, self._hb_spec.scale)
			hb.sound("mcl_potions_breaking_glass", pos, 1.5, 0.5, 40)
			hb.burst(vector.offset(pos, 0, self.collisionbox[5] * 0.5, 0), {
				texture = SPORE, amount = 80, radius = self._hb_half, speed = 7, up = 3, size = 4, glow = 4,
			})
			local radius = self._hb_half + 5
			for _, obj in ipairs(hb.victims_near(pos, radius, self.object, false)) do
				hb.effect(obj, "poison", 2, 5)
				hb.effect(obj, "nausea", 1, 6)
				hb.hurt(obj, 3, self.object)
			end
			hb.cloud(pos, radius * 0.8, 3, SPORE, self.object, function(obj)
				if obj:is_player() then
					hb.effect(obj, "poison", 1, 2)
				end
			end, false)
		end
		return a.t > 1.4
	end,
	finish = function(self)
		hb.apply_scale(self, self._hb_spec.scale)
	end,
}

local shroom_mines = {
	name = "shroom_mines",
	cooldown = 12,
	range = {4, 28},
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		a.data.left = self._hb_phase >= 2 and 6 or 4
		a.data.next = 0.3
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		hb.face(self, target:get_pos())
		if a.t >= a.data.next and a.data.left > 0 then
			a.data.left = a.data.left - 1
			a.data.next = a.t + 0.25
			local tpos = target:get_pos()
			local spot = vector.offset(tpos, (math.random() - 0.5) * 7, 0, (math.random() - 0.5) * 7)
			local from = vector.offset(pos, 0, self.collisionbox[5], 0)
			hb.launch("shroom_mine", from, hb.ballistic(from, spot, 1.1, 20), self.object)
			hb.sound("mcl_bows_bow_shoot", pos, 0.7, 0.5, 32)
		end
		return a.data.left <= 0 and a.t > a.data.next + 0.3
	end,
}

local brood = {
	name = "brood",
	cooldown = 18,
	range = {0, 30},
	phase = 2,
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_cow", pos, 1.2, 0.8, 40)
		hb.summon(self, SPORELING, 3, 5)
	end,
	step = function(self, a)
		hb.hold(self)
		return a.t > 0.8
	end,
}

local function update_burn_look(self, now_burning)
	if now_burning == self._hb_burn_look then
		return
	end
	self._hb_burn_look = now_burning
	local tex = table.copy(self.base_texture or self._hb_textures or {})
	if tex[2] then
		if now_burning then
			tex[2] = tex[2] .. "^[colorize:#201008:190"
		end
		self:set_textures(tex)
	end
end

hb.register_boss("mooshroom", {
	animal = "mobs_mc:mooshroom",
	title = S("Dame Mumblecap"),
	short = S("Dame Mumblecap"),
	subtitle = S("She does not share her stew."),
	hint = S("Its fungal flesh knits itself back together... fire would put an end to that."),
	bar_color = "red",
	egg_colors = {"#a00f10", "#b7b7b7"},
	scale = 3.2,
	hp = 300,
	damage = 7,
	reach = 1.8,
	speed = 4.0,
	speed_enraged = 4.8,
	melee_interval = 1.5,
	armor = 0.4,
	pitch = 0.5,
	roar = "mobs_mc_cow",
	roar_pitch = 0.35,
	awaken_particle = SPORE,
	abilities = {spore_burst, shroom_mines, brood},
	damage_multiplier = function(self, reason)
		if hb.is_fire(reason) then
			return 3.0
		end
		if burning(self) then
			return 2.2
		end
		return 0.4
	end,
	on_step = function(self, rt, pos, dtime)
		local is_burning = burning(self)
		update_burn_look(self, is_burning)
		rt.spread_t = (rt.spread_t or 0) - dtime
		if rt.spread_t <= 0 then
			rt.spread_t = 2.5
			spread_mycelium(self, pos)
		end
		rt.regen_t = (rt.regen_t or 0) - dtime
		if rt.regen_t <= 0 then
			rt.regen_t = 1
			local below = core.get_node(vector.offset(pos, 0, -0.5, 0)).name
			if MYCELIUM[below] and not is_burning then
				local maxhp = self.object:get_properties().hp_max
				if self.health < maxhp then
					self:heal_mob(3, maxhp)
					hb.attached_spawner(self.object, "mcl_particles_bonemeal.png^[colorize:#80ff60:120", {
						amount = 6, time = 0.6, radius = self._hb_half, y1 = 1, size = 2, glow = 6,
					})
				end
			end
		end
	end,
	on_activate = function(self)
		self._hb_burn_look = nil
	end,
	loot = {
		{"mcl_mushrooms:mushroom_red", 8, 16},
		{"mcl_mushrooms:mushroom_brown", 8, 16},
		{"mcl_mobitems:cooked_beef", 6, 10},
		{"mcl_mobitems:leather", 4, 8},
	},
	rewards = function()
		return {M .. "spore_bomb 8", M .. "sporemother_stew 3"}
	end,
	xp = 140,
})
