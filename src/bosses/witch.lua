-- Old Mother Hex (witch).
-- Fights: keeps her distance and throws volleys of splash potions (poison,
-- slowness, weakness, harming), draws curse circles that fling you into
-- the air, and drinks from her cauldron to heal. When enraged she calls
-- black-cat familiars.
-- Weakness: her bubbling cauldron wards her (20% damage). Smash it (four
-- blows) and she shrieks: stunned for 5 s and unwarded (100%, 250% while
-- stunned) until she conjures another.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local CAULDRON = hb.modname .. ":hex_cauldron"
local BREW = "#7b2fbe"
local SPARK = "mcl_particles_effect.png^[colorize:" .. BREW .. ":200"
local POTION = "mcl_potions_splash_overlay.png^[colorize:%s:200^mcl_potions_splash_bottle.png"

local FAMILIAR = hb.register_minion("hex_familiar", {
	animal = "mobs_mc:cat",
	description = S("Hex Familiar"),
	scale = 1.1,
	hp = 8,
	damage = 3,
	speed = 7,
	lifetime = 45,
	pitch = 0.8,
	textures = {{"mobs_mc_cat_black.png"}},
})

local function cauldron_of(self)
	local obj = hb.rt(self).cauldron
	if obj and obj:is_valid() then
		return obj
	end
	return nil
end

------------------------------------------------------------------------
-- The cauldron.
------------------------------------------------------------------------

local top = "(mcl_cauldrons_cauldron_inner.png^[colorize:" .. BREW .. ":200)^mcl_cauldrons_cauldron_top.png"
local side = "mcl_cauldrons_cauldron_side.png"

core.register_entity(CAULDRON, {
	initial_properties = {
		physical = true,
		collide_with_objects = false,
		pointable = true,
		visual = "cube",
		textures = {top, "mcl_cauldrons_cauldron_bottom.png", side, side, side, side},
		visual_size = {x = 1.3, y = 1.3, z = 1.3},
		collisionbox = {-0.65, -0.65, -0.65, 0.65, 0.65, 0.65},
		selectionbox = {-0.65, -0.65, -0.65, 0.65, 0.65, 0.65},
		static_save = false,
	},
	_hb_hits = 0,
	on_activate = function(self)
		self.object:set_armor_groups({immortal = 1, punch_operable = 1})
		self.object:set_acceleration(vector.new(0, -9.8, 0))
	end,
	on_step = function(self, dtime)
		local boss = self.boss
		if not boss or not boss.object:is_valid() or boss._hb_state ~= "fight" then
			self.object:remove()
			return
		end
		self._fx = (self._fx or 0) - dtime
		if self._fx <= 0 then
			self._fx = 0.3
			local pos = self.object:get_pos()
			hb.burst(vector.offset(pos, 0, 0.6, 0), {texture = "mcl_particles_bubble.png^[colorize:" .. BREW .. ":160",
				amount = 3, radius = 0.4, speed = 0.2, up = 1, size = 1.5, life = 0.8, gravity = 0})
		end
	end,
	on_punch = function(self, puncher)
		local boss = self.boss
		local pos = self.object:get_pos()
		self._hb_hits = self._hb_hits + 1
		hb.sound("default_dig_metal", pos, 1, 0.8, 24)
		hb.burst(pos, {texture = SPARK, amount = 8, radius = 0.5, speed = 2, size = 2})
		if self._hb_hits < 4 then
			if puncher and puncher:is_player() then
				hb.actionbar(puncher, S("The cauldron cracks! (@1/@2)", self._hb_hits, 4), "light_purple")
			end
			return true
		end
		hb.sound("mcl_potions_breaking_glass", pos, 1.5, 0.6, 32)
		hb.burst(pos, {texture = SPARK, amount = 40, radius = 0.6, speed = 5, up = 5, size = 3, glow = 8})
		self.object:remove()
		if boss and boss.object:is_valid() and boss._hb_state == "fight" then
			hb.stun(boss, 5, S("The cauldron shatters! Old Mother Hex shrieks!"))
		end
		return true
	end,
})

local function place_cauldron(self, pos, target)
	local away = target and target:is_valid() and hb.hdir(target:get_pos(), pos) or hb.yaw_to_dir(self:get_yaw())
	for i = 0, 7 do
		local a = i * math.pi / 4
		local c, sn = math.cos(a), math.sin(a)
		local dir = vector.new(away.x * c - away.z * sn, 0, away.x * sn + away.z * c)
		local p = vector.add(pos, vector.multiply(dir, self._hb_half + 2.5))
		p.y = pos.y + 1
		if not hb.solid(core.get_node(p)) then
			local obj = core.add_entity(p, CAULDRON)
			local ent = obj and obj:get_luaentity()
			if ent then
				ent.boss = self
				hb.rt(self).cauldron = obj
				hb.burst(p, {texture = SPARK, amount = 20, radius = 0.6, speed = 2, up = 3, size = 3, glow = 8})
				hb.sound("mcl_potions_bottle_pour", p, 1, 0.6, 24)
				return obj
			end
		end
	end
	return nil
end

------------------------------------------------------------------------
-- Abilities.
------------------------------------------------------------------------

local conjure = {
	name = "conjure",
	cooldown = 22,
	range = {0, 64},
	weight = 8,
	can_use = function(self)
		return cauldron_of(self) == nil
	end,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mcl_potions_drinking", pos, 1.5, 0.5, 32)
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		hb.burst(vector.offset(pos, 0, self.collisionbox[5] * 0.8, 0), {texture = SPARK, amount = 3, radius = 0.6, speed = 1, size = 2, glow = 6})
		if a.t > 1.2 and not a.data.done then
			a.data.done = true
			place_cauldron(self, pos, target)
			for _, player in ipairs(hb.players_near(pos, 40)) do
				hb.actionbar(player, S("Old Mother Hex conjures a bubbling cauldron!"), "light_purple")
			end
		end
		return a.t > 1.5
	end,
}

local HEXES = {
	{color = "#4e9331", apply = function(obj) hb.effect(obj, "poison", 2, 6) end},
	{color = "#5a6c81", apply = function(obj) hb.effect(obj, "slowness", 2, 6) end},
	{color = "#484d48", apply = function(obj) hb.effect(obj, "weakness", 1, 8) end},
	{color = "#430a09", apply = function(obj, owner) hb.hurt(obj, 6, owner, "magic") end},
}

local function splash(self, pos)
	local hex = HEXES[self.data.hex or 1]
	hb.sound("mcl_potions_breaking_glass", pos, 1, 1, 24)
	hb.burst(pos, {texture = "mcl_particles_effect.png^[colorize:" .. hex.color .. ":200", amount = 30,
		radius = 0.5, speed = 3, up = 3, size = 2.5})
	for _, obj in ipairs(hb.victims_near(pos, 2.8, self.owner, false)) do
		hex.apply(obj, self.owner)
	end
end

hb.register_projectile("hex_potion", {
	visual = "sprite",
	textures = {POTION:format("#7b2fbe")},
	visual_size = {x = 0.5, y = 0.5},
	gravity = 14,
	lifetime = 5,
	spin = 8,
	on_hit_object = function(self, obj, pos)
		splash(self, pos)
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		splash(self, hit)
		return true
	end,
})

local potion_volley = {
	name = "potion_volley",
	cooldown = 4,
	range = {3, 26},
	weight = 5,
	start = function(self, a)
		hb.hold(self)
		self:set_animation("shoot")
		a.data.left = self._hb_phase >= 2 and 4 or 3
		a.data.next = 0.35
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local tpos = target:get_pos()
		hb.face(self, tpos)
		local d = a.data
		if d.left > 0 and a.t >= d.next then
			d.left = d.left - 1
			d.next = a.t + 0.4
			local hand = hb.mouth_pos(self, pos, 0.7)
			local spot = vector.offset(tpos, (math.random() - 0.5) * 2.5, 0, (math.random() - 0.5) * 2.5)
			local hex = math.random(#HEXES)
			local obj = hb.launch("hex_potion", hand, hb.ballistic(hand, spot, 1.1, 14), self.object, {hex = hex})
			if obj then
				obj:set_properties({textures = {POTION:format(HEXES[hex].color)}})
			end
			hb.sound("mcl_bows_bow_shoot", pos, 0.8, 1.2, 24)
		end
		return d.left <= 0 and a.t > d.next
	end,
	finish = function(self)
		self:set_animation("stand")
	end,
}

local brew = {
	name = "brew",
	cooldown = 12,
	range = {0, 64},
	weight = 3,
	can_use = function(self, target, dist, pos)
		local c = cauldron_of(self)
		return c ~= nil and vector.distance(c:get_pos(), pos) < 16
			and self.health < self.object:get_properties().hp_max * 0.85
	end,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mcl_potions_drinking", pos, 1.5, 0.8, 32)
		for _, player in ipairs(hb.players_near(pos, 40)) do
			hb.hint(player, "witch_brew", S("She drinks from her cauldron... smash it!"))
		end
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		local c = cauldron_of(self)
		if not c then
			return true
		end
		local cp = c:get_pos()
		local mouth = hb.mouth_pos(self, pos, 0.8)
		hb.face(self, cp)
		local dir = vector.direction(cp, mouth)
		local dist = vector.distance(cp, mouth)
		core.add_particlespawner({
			amount = 6, time = 0.1,
			pos = {min = vector.offset(cp, -0.2, 0.5, -0.2), max = vector.offset(cp, 0.2, 0.7, 0.2)},
			vel = {min = vector.multiply(dir, dist / 0.6), max = vector.multiply(dir, dist / 0.5)},
			exptime = {min = 0.5, max = 0.6}, size = {min = 1.5, max = 2.5},
			texture = SPARK, glow = 8,
		})
		a.data.tick = (a.data.tick or 0) - dtime
		if a.data.tick <= 0 then
			a.data.tick = 0.3
			self:heal_mob(self._hb_phase >= 2 and 8 or 6)
		end
		return a.t > 1.5
	end,
}

local curse_circle = {
	name = "curse_circle",
	cooldown = 14,
	range = {0, 18},
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		a.data.spot = vector.copy(target:get_pos())
		hb.sound("mcl_potions_bottle_pour", pos, 1.5, 0.4, 32)
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		local d = a.data
		if not d.cast then
			d.fx = (d.fx or 0) - dtime
			if d.fx <= 0 then
				d.fx = 0.15
				hb.ring(d.spot, 3, SPARK, {count = 18, size = 2, spread = 0.1, up = 0.3, life = 0.5, glow = 10})
			end
			if a.t > 1.2 then
				d.cast = true
				hb.sound("mobs_mc_enderman_teleport_src", d.spot, 1, 1.5, 24)
				hb.burst(d.spot, {texture = SPARK, amount = 30, radius = 3, speed = 1, up = 6, size = 3, glow = 10, gravity = 0})
				for _, obj in ipairs(hb.victims_near(d.spot, 3.2, self.object, false)) do
					hb.hurt(obj, 4, self.object, "magic")
					hb.effect(obj, "levitation", 3, 2)
				end
			end
			return false
		end
		return a.t > 1.6
	end,
}

local familiars = {
	name = "familiars",
	cooldown = 18,
	range = {0, 30},
	phase = 2,
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_cat_hiss", pos, 1.5, 0.6, 32)
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		if a.t > 0.5 and not a.data.done then
			a.data.done = true
			hb.summon(self, FAMILIAR, 3, 4)
		end
		return a.t > 0.9
	end,
}

hb.register_boss("witch", {
	animal = "mobs_mc:witch",
	hostile = true,
	title = S("Old Mother Hex"),
	subtitle = S("Something wicked this way comes."),
	hint = S("Her cauldron wards her... smash the cauldron!"),
	bar_color = "light_purple",
	egg_colors = {"#340000", "#51a03e"},
	scale = 2.4,
	hp = 260,
	damage = 5,
	reach = 2.0,
	speed = 4,
	speed_enraged = 5,
	melee_interval = 1.2,
	armor = 1.0,
	stun_multiplier = 2.5,
	pitch = 0.7,
	roar = "mobs_mc_zombiepig_war_cry",
	roar_pitch = 0.7,
	awaken_particle = SPARK,
	abilities = {conjure, potion_volley, brew, curse_circle, familiars},
	chase = function(self, rt, target, pos, dtime)
		hb.kite(self, rt, target, pos, dtime, 6, 14)
	end,
	damage_multiplier = function(self)
		if cauldron_of(self) then
			return 0.2
		end
	end,
	on_awake = function(self, pos)
		local provoker = self._hb_provoker and core.get_player_by_name(self._hb_provoker)
		place_cauldron(self, pos, provoker)
	end,
	loot = {
		{"mcl_nether:glowstone_dust", 4, 8},
		{"mcl_redstone:redstone", 4, 8},
		{"mcl_core:sugar", 2, 6},
		{"mcl_potions:glass_bottle", 2, 4},
		{"mcl_nether:nether_wart_item", 2, 5},
	},
	rewards = function()
		return {M .. "bottomless_brew", M .. "hexbane_talisman"}
	end,
	xp = 130,
})
