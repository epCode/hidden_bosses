-- Grubgulp the Bottomless (pig).
-- Fights: belly flops that leap onto the target and blast a crater, mud
-- spit that slows and blinds, and a squeal that calls feral piglets.
-- Weakness: gluttony. It takes 35% damage, and it rushes to eat any food
-- dropped near it, healing itself. Feed it something foul (poisonous
-- potato, spider eye, rotten flesh, pufferfish) and it gags, helpless,
-- taking 300% damage for seven seconds.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local FOUL = {
	["mcl_farming:potato_item_poison"] = true,
	["mcl_mobitems:spider_eye"] = true,
	["mcl_potions:fermented_spider_eye"] = true,
	["mcl_mobitems:rotten_flesh"] = true,
	["mcl_fishing:pufferfish_raw"] = true,
}

local MUD = "mcla_hidden_bosses_mud.png"

local PIGLET = hb.register_minion("feral_piglet", {
	animal = "mobs_mc:pig",
	description = S("Feral Piglet"),
	scale = 0.5,
	hp = 10,
	damage = 3,
	speed = 6.5,
	lifetime = 45,
})

local function food_value(name)
	if FOUL[name] then
		return "foul"
	end
	local def = core.registered_items[name]
	if not def then
		return nil
	end
	local eat = core.get_item_group(name, "eatable")
	if eat <= 0 or core.get_item_group(name, "food") == 3 then
		return nil
	end
	return eat
end

-- Nearest edible item entity within `r`.
local function find_food(pos, r)
	local best, bestd
	for obj in core.objects_inside_radius(pos, r) do
		local ent = obj:get_luaentity()
		if ent and ent.name == "__builtin:item" and ent.itemstring ~= "" then
			local stack = ItemStack(ent.itemstring)
			if food_value(stack:get_name()) then
				local d = vector.distance(pos, obj:get_pos())
				if not bestd or d < bestd then
					best, bestd = obj, d
				end
			end
		end
	end
	return best
end

local function devour(self, obj, pos)
	local ent = obj:get_luaentity()
	local stack = ItemStack(ent.itemstring)
	local value = food_value(stack:get_name())
	obj:remove()
	hb.sound("mcl_hunger_bite", pos, 2, 0.4, 24)
	hb.sound("mobs_mc_animal_eat_generic", pos, 1.5, 0.5, 24)
	local mouth = hb.mouth_pos(self, pos, 0.4)
	if value == "foul" then
		hb.burst(mouth, {
			texture = "mcl_particles_effect.png^[colorize:#7fbf3f:200", amount = 40,
			radius = 0.6, speed = 4, up = 2, size = 3,
		})
		hb.sound("mobs_pig_angry", pos, 1.5, 0.4, 40)
		hb.stun(self, 7, S("Grubgulp gags on the foul food! Strike now!"))
		self._hb_sick = true
		return
	end
	local heal = math.min(4, stack:get_count()) * (value * 2.5)
	if stack:get_name() == "mcl_farming:carrot_item_gold" then
		heal = heal * 2
	end
	local maxhp = self.object:get_properties().hp_max
	self:heal_mob(heal, maxhp)
	hb.burst(mouth, {texture = "mcl_particles_bonemeal.png^[colorize:#ff9fb4:150", amount = 16, radius = 0.6, speed = 2, size = 2})
	for _, player in ipairs(hb.players_near(pos, 32)) do
		hb.actionbar(player, S("Grubgulp gobbles the food and gets its strength back!"), "light_purple")
	end
end

hb.register_projectile("mudball", {
	visual = "sprite",
	textures = {MUD},
	visual_size = {x = 0.7, y = 0.7},
	gravity = 9,
	lifetime = 5,
	on_hit_object = function(self, obj, pos)
		hb.hurt(obj, 4, self.owner)
		hb.effect(obj, "slowness", 2, 4)
		hb.effect(obj, "blindness", 1, 1.5)
		hb.burst(pos, {texture = MUD, amount = 12, radius = 0.4, speed = 3, size = 2})
		hb.sound("watersplash", pos, 0.5, 0.6, 16)
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		hb.burst(hit, {texture = MUD, amount = 10, radius = 0.3, speed = 2, size = 2})
		return true
	end,
})

local belly_flop = {
	name = "belly_flop",
	cooldown = 10,
	range = {4, 26},
	weight = 3,
	start = function(self, a, target, pos)
		hb.hold(self)
		a.data.spot = vector.copy(target:get_pos())
		hb.sound("mobs_pig_angry", pos, 1.5, 0.4, 48)
	end,
	step = function(self, a, dtime, pos, target)
		local d = a.data
		local rt = hb.rt(self)
		if not d.leapt then
			hb.hold(self)
			if target and target:is_valid() then
				d.spot = vector.copy(target:get_pos())
			end
			hb.face(self, d.spot)
			d.mark = (d.mark or 0) - dtime
			if d.mark <= 0 then
				d.mark = 0.15
				hb.ring(d.spot, 2.5, "mcl_particles_angry_villager.png", {count = 12, size = 2, spread = 0.2, up = 0.5, life = 0.4})
			end
			if a.t > 0.9 then
				d.leapt = true
				d.leap_t = a.t
				local flight = 1.15
				local h = hb.hdist(pos, d.spot)
				local dir = hb.hdir(pos, d.spot)
				d.vel = {x = dir.x * h / flight, z = dir.z * h / flight}
				hb.drive(self, d.vel.x, d.vel.z, 19)
				hb.sound("mobs_pig", pos, 1.5, 0.35, 48)
			end
			return false
		end
		if not d.landed then
			rt.forced = {x = d.vel.x, z = d.vel.z}
			local mr = rt.moveresult
			if a.t - d.leap_t > 0.35 and mr and mr.touching_ground then
				d.landed = true
				d.land_t = a.t
				hb.hold(self)
				local radius = 6 + self._hb_half
				hb.sound("tnt_explode", pos, 1, 0.5, 64)
				hb.ring(pos, radius, "mcl_particles_smoke.png", {size = 7, spread = 5})
				hb.ring(pos, radius * 0.7, MUD, {size = 3, spread = 5, up = 4})
				if hb.settings.griefing then
					local c = vector.round(pos)
					local r = math.ceil(self._hb_half)
					hb.smash_box(vector.offset(c, -r, -1, -r), vector.offset(c, r, -1, r), self.object, {
						limit = 30, max_hardness = 1.5,
						classify = function(p)
							if vector.distance(p, c) > r + 0.5 then
								return "skip"
							end
						end,
					})
				end
				for _, obj in ipairs(hb.victims_near(pos, radius, self.object, true)) do
					local dist = vector.distance(obj:get_pos(), pos)
					hb.hurt(obj, 14 * math.max(0.3, 1 - dist / radius), self.object)
					hb.knockback(obj, pos, 10, 8)
				end
			end
			return a.t - d.leap_t > 3
		end
		hb.hold(self)
		return a.t - d.land_t > 0.7
	end,
}

local mud_spit = {
	name = "mud_spit",
	cooldown = 4,
	range = {6, 32},
	weight = 3,
	start = function(self, a)
		hb.hold(self)
		a.data.left = self._hb_phase >= 2 and 5 or 3
		a.data.next = 0.25
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local tpos = vector.offset(target:get_pos(), 0, 1, 0)
		hb.face(self, tpos)
		if a.t >= a.data.next and a.data.left > 0 then
			a.data.left = a.data.left - 1
			a.data.next = a.t + 0.22
			local mouth = hb.mouth_pos(self, pos, 0.45)
			local t = vector.distance(mouth, tpos) / 24
			local aim = vector.offset(tpos, (math.random() - 0.5) * 1.5, 0, (math.random() - 0.5) * 1.5)
			hb.launch("mudball", mouth, hb.ballistic(mouth, aim, t, 9), self.object)
			hb.sound("mobs_pig", pos, 0.6, 0.8, 24)
		end
		return a.data.left <= 0 and a.t > a.data.next
	end,
}

local squeal = {
	name = "squeal",
	cooldown = 18,
	range = {0, 32},
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_pig_angry", pos, 2, 1.6, 64)
		hb.ring(pos, 10, "mcl_particles_note.png^[colorize:#ff6080:180", {size = 3})
		for _, obj in ipairs(hb.victims_near(pos, 12, self.object, false)) do
			hb.effect(obj, "nausea", 1, 5)
		end
		hb.summon(self, PIGLET, self._hb_phase >= 2 and 3 or 2, 4)
	end,
	step = function(self, a)
		hb.hold(self)
		return a.t > 1
	end,
}

hb.register_boss("pig", {
	animal = "mobs_mc:pig",
	title = S("Grubgulp the Bottomless"),
	short = S("Grubgulp"),
	subtitle = S("Its appetite has no bottom."),
	hint = S("Grubgulp will eat anything... feed it something foul."),
	bar_color = "light_purple",
	egg_colors = {"#f0a5a2", "#3f2a1a"},
	scale = 3.6,
	hp = 340,
	damage = 8,
	reach = 1.8,
	speed = 4.6,
	speed_enraged = 5.6,
	melee_interval = 1.4,
	armor = 0.35,
	stun_multiplier = 3.0,
	pitch = 0.45,
	roar = "mobs_pig_angry",
	roar_pitch = 0.4,
	awaken_particle = MUD,
	abilities = {belly_flop, mud_spit, squeal},
	on_stun_end = function(self)
		self._hb_sick = nil
	end,
	-- Gluttony: food on the ground beats any plan.
	on_step = function(self, rt, pos, dtime)
		if hb.stunned(self) then
			if self._hb_sick then
				rt.vomit = (rt.vomit or 0) - dtime
				if rt.vomit <= 0 then
					rt.vomit = 0.4
					local mouth = hb.mouth_pos(self, pos, 0.35)
					hb.burst(mouth, {
						texture = "mcl_particles_effect.png^[colorize:#7fbf3f:200", amount = 10,
						radius = 0.3, speed = 2, up = 0, size = 2, gravity = -9,
					})
				end
			end
			return false
		end
		rt.food_t = (rt.food_t or 0) - dtime
		if rt.food_t <= 0 then
			rt.food_t = 0.4
			rt.food = find_food(pos, 14)
		end
		local food = rt.food
		if food and food:is_valid() then
			if rt.ability then
				hb.end_ability(self, true)
			end
			local fpos = food:get_pos()
			if hb.edge_dist(self, pos, fpos) < 1.6 then
				rt.food = nil
				devour(self, food, pos)
			else
				rt.forced = nil
				self:go_to_pos(fpos, self._hb_speed * 1.2, "walk")
				rt.wants_move = true
				hb.unstick(self, rt, pos, dtime)
			end
			return true
		end
		return false
	end,
	loot = {
		{"mcl_mobitems:cooked_porkchop", 10, 16},
		{"mcl_mobitems:saddle", 1, 1, 0.5},
	},
	rewards = function()
		return {M .. "golden_truffle 4", M .. "truffle_snout"}
	end,
	xp = 150,
})
