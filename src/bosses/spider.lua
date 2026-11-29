-- Granny Skitterwick (spider, cave spider).
-- Fights: spits webs that leave cobwebs where they land, leaps onto you,
-- and lays egg sacs that hatch spiderlings unless you smash them. Its
-- bite poisons.
-- Weakness: fire. Its chitin turns blades (35%), but a blow struck with a
-- torch in hand does tenfold damage and sets it alight; three torch blows
-- within 8 s make it recoil for 5 s, taking 250%. Fire does 150%.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local WEB = "mcl_core_web.png"
local EGG_SAC = hb.modname .. ":egg_sac"
local SAC_TEX = "mcla_hidden_bosses_egg_sac.png"

local SPIDERLING = hb.register_minion("spiderling", {
	animal = "mobs_mc:cave_spider",
	description = S("Spiderling"),
	scale = 1.0,
	hp = 4,
	damage = 2,
	speed = 6,
	lifetime = 40,
	pitch = 1.4,
})

local function is_torch(stack)
	local name = stack:get_name()
	return name ~= "" and (core.get_item_group(name, "torch") > 0 or name:find("torch", 1, true) ~= nil)
end

------------------------------------------------------------------------
-- Webs.
------------------------------------------------------------------------

hb.register_projectile("web_glob", {
	visual = "sprite",
	textures = {WEB},
	visual_size = {x = 0.7, y = 0.7},
	gravity = 9,
	lifetime = 5,
	spin = 4,
	on_hit_object = function(self, obj, pos)
		hb.hurt(obj, 3, self.owner)
		hb.effect(obj, "slowness", 2, 3)
		if obj:is_player() then
			hb.place_temp(vector.round(obj:get_pos()), "mcl_core:cobweb", 12)
		end
		hb.burst(pos, {texture = WEB, amount = 6, radius = 0.4, speed = 2, size = 2})
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		local vel = self.object:get_velocity()
		local back = vector.length(vel) > 0.1 and vector.multiply(vector.normalize(vel), -0.4) or vector.new(0, 0.4, 0)
		hb.place_temp(vector.round(vector.add(hit, back)), "mcl_core:cobweb", 12)
		hb.burst(hit, {texture = WEB, amount = 6, radius = 0.3, speed = 2, size = 2})
		return true
	end,
})

local web_shot = {
	name = "web_shot",
	cooldown = 6,
	range = {4, 30},
	weight = 4,
	start = function(self, a)
		hb.hold(self)
		a.data.left = self._hb_phase >= 2 and 5 or 3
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
			d.next = a.t + 0.25
			local mouth = hb.mouth_pos(self, pos, 0.5)
			local aim = vector.offset(tpos, (math.random() - 0.5) * 2, 0, (math.random() - 0.5) * 2)
			local t = vector.distance(mouth, aim) / 22
			hb.launch("web_glob", mouth, hb.ballistic(mouth, aim, t, 9), self.object)
			hb.sound("mobs_mc_spider_attack", pos, 1, 0.6, 32)
		end
		return d.left <= 0 and a.t > d.next
	end,
}

------------------------------------------------------------------------
-- Egg sacs.
------------------------------------------------------------------------

core.register_entity(EGG_SAC, {
	initial_properties = {
		physical = true,
		collide_with_objects = false,
		pointable = true,
		visual = "cube",
		textures = {SAC_TEX, SAC_TEX, SAC_TEX, SAC_TEX, SAC_TEX, SAC_TEX},
		visual_size = {x = 0.9, y = 0.9, z = 0.9},
		collisionbox = {-0.45, -0.45, -0.45, 0.45, 0.45, 0.45},
		selectionbox = {-0.45, -0.45, -0.45, 0.45, 0.45, 0.45},
		static_save = false,
	},
	_hb_hits = 0,
	_hb_t = 0,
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
		self._hb_t = self._hb_t + dtime
		local pos = self.object:get_pos()
		if math.floor(self._hb_t * 4) ~= math.floor((self._hb_t - dtime) * 4) then
			local f = 1 + 0.08 * math.sin(self._hb_t * 8)
			self.object:set_properties({visual_size = {x = 0.9 * f, y = 0.9 / f, z = 0.9 * f}})
		end
		if self._hb_t >= 6 then
			hb.sound("mobs_mc_spider_hurt", pos, 1, 1.5, 24)
			hb.burst(pos, {texture = WEB, amount = 12, radius = 0.4, speed = 3, size = 2})
			hb.summon(boss, SPIDERLING, 3, 9, nil, pos)
			self.object:remove()
		end
	end,
	on_punch = function(self, puncher)
		self._hb_hits = self._hb_hits + 1
		local pos = self.object:get_pos()
		hb.sound("mobs_mc_spider_hurt", pos, 0.8, 1.8, 16)
		if self._hb_hits >= 3 then
			hb.burst(pos, {texture = SAC_TEX, amount = 16, radius = 0.4, speed = 3, size = 2})
			self.object:remove()
		end
		return true
	end,
})

local egg_sacs = {
	name = "egg_sacs",
	cooldown = 18,
	range = {0, 30},
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_spider_random", pos, 1.5, 0.5, 32)
		for _, player in ipairs(hb.players_near(pos, 32)) do
			hb.hint(player, "spider_sacs", S("Smash the egg sacs before they hatch!"))
		end
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		if a.t > 0.6 and not a.data.done then
			a.data.done = true
			local n = self._hb_phase >= 2 and 3 or 2
			for i = 1, n do
				local ang = i / n * math.pi * 2 + math.random()
				local r = self._hb_half + 1.5
				local p = vector.offset(pos, math.cos(ang) * r, 0.6, math.sin(ang) * r)
				if not hb.solid(core.get_node(p)) then
					local obj = core.add_entity(p, EGG_SAC)
					local ent = obj and obj:get_luaentity()
					if ent then
						ent.boss = self
					end
				end
			end
		end
		return a.t > 1.0
	end,
}

local leap = hb.leap_ability({
	name = "leap",
	cooldown = 7,
	range = {6, 18},
	weight = 3,
	windup = 0.5,
	vy = 13,
	radius = 2,
	damage = 9,
	kb = 8,
	up = 5,
	windup_sound = {"mobs_mc_spider_random", 1.5, 0.5},
	leap_sound = {"mobs_mc_spider_attack", 1.5, 0.4},
	land_sound = {"mobs_mc_spider_hurt", 1.5, 0.4},
	on_hit = function(self, obj)
		hb.effect(obj, "poison", 1, 4)
	end,
})

hb.register_boss("spider", {
	animal = "mobs_mc:spider",
	also = {"mobs_mc:cave_spider"},
	hostile = true,
	title = S("Granny Skitterwick"),
	short = S("Granny Skitterwick"),
	subtitle = S("Every web leads back to her."),
	hint = S("Its chitin turns your blade... spiders fear fire! Strike with a torch."),
	bar_color = "red",
	egg_colors = {"#342d26", "#a80e0e"},
	scale = 3.0,
	hp = 260,
	damage = 7,
	reach = 2.2,
	speed = 6,
	speed_enraged = 7,
	melee_interval = 1.0,
	armor = 0.35,
	stun_multiplier = 2.5,
	pitch = 0.5,
	roar = "mobs_mc_spider_random",
	roar_pitch = 0.3,
	awaken_particle = WEB,
	abilities = {web_shot, egg_sacs, leap},
	on_melee = function(self, target)
		hb.effect(target, "poison", self._hb_from == "mobs_mc:cave_spider" and 2 or 1, 4)
	end,
	damage_multiplier = function(self, reason)
		if hb.is_melee(reason) and is_torch(hb.wielded(reason)) then
			local rt = hb.rt(self)
			local now = core.get_us_time() / 1e6
			local kept = {}
			for _, t in ipairs(rt.singes or {}) do
				if now - t < 8 then
					kept[#kept + 1] = t
				end
			end
			kept[#kept + 1] = now
			rt.singes = kept
			mcl_burning.set_on_fire(self.object, 2)
			hb.burst(vector.offset(self.object:get_pos(), 0, self.collisionbox[5] * 0.5, 0), {
				texture = "mcl_particles_fire_flame.png", amount = 12, radius = self._hb_half * 0.5, speed = 2, size = 2, glow = 14,
			})
			if #kept >= 3 and not hb.stunned(self) then
				rt.singes = {}
				core.after(0, function()
					if self.object:is_valid() and self._hb_state == "fight" then
						hb.stun(self, 5, S("Granny Skitterwick recoils from the flame!"))
					end
				end)
			end
			return 10
		end
		if hb.is_fire(reason) then
			return 1.5
		end
	end,
	loot = {
		{"mcl_mobitems:string", 8, 16},
		{"mcl_mobitems:spider_eye", 2, 5},
		{"mcl_core:cobweb", 2, 4},
	},
	rewards = function()
		return {M .. "silkline", M .. "wallcrawler_grips"}
	end,
	xp = 120,
})
