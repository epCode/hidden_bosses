-- Old Snarlbuckle (wolf).
-- Fights: howls for its pack (wolves come running in from the woods),
-- pounces from a distance, and when enraged savages anyone close with a
-- flurry of bites.
-- Weakness: its pack shields it (25% damage while any packmate lives).
-- Kill the whole pack and it falters: dazed for 5 s, taking 250%.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local ANGRY = {"mobs_mc_wolf_angry.png", "blank.png", "blank.png"}

local PACK = hb.register_minion("pack_wolf", {
	animal = "mobs_mc:wolf",
	description = S("Snarlbuckle's Packmate"),
	scale = 1.15,
	hp = 12,
	damage = 3,
	speed = 7,
	lifetime = 120,
	pitch = 0.9,
	textures = {ANGRY},
})

local function pack_size(self)
	return PACK and hb.alive_minions(self, PACK) or 0
end

local function pack_cap(self)
	return self._hb_phase >= 2 and 4 or 3
end

-- Wild wolf skins have an angry twin: mobs_mc_wolf_snowy.png ->
-- mobs_mc_wolf_snowy_angry.png.
local function angry(texture)
	if type(texture) == "string" and texture:find("^mobs_mc_wolf") and not texture:find("_angry") then
		return (texture:gsub("^(mobs_mc_wolf[%w_]-)%.png", "%1_angry.png", 1))
	end
	return texture
end

local function call_pack(self, pos)
	hb.sound("mobs_mc_wolf_bark", pos, 2, 0.55, 64)
	-- The pack hears the howl and comes running from nearby.
	return hb.call_in(self, PACK, pack_cap(self), pack_cap(self), self._hb_half + 8, self._hb_half + 14)
end

local howl = {
	name = "howl",
	cooldown = 20,
	range = {0, 48},
	weight = 5,
	can_use = function(self)
		return pack_size(self) < pack_cap(self)
	end,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_wolf_growl", pos, 2, 0.35, 64)
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		if a.t > 0.9 and not a.data.called then
			a.data.called = true
			call_pack(self, pos)
		end
		return a.t > 1.6
	end,
}

local pounce = hb.leap_ability({
	name = "pounce",
	cooldown = 6,
	range = {4, 16},
	weight = 4,
	windup = 0.55,
	vy = 11,
	radius = 1.5,
	damage = 10,
	kb = 9,
	up = 4,
	windup_sound = {"mobs_mc_wolf_growl", 1.5, 0.45},
	leap_sound = {"mobs_mc_wolf_bark", 1.5, 0.5},
	land_sound = {"mobs_mc_wolf_bark", 1.5, 0.4},
})

local maul = {
	name = "maul",
	cooldown = 7,
	range = {0, 5},
	phase = 2,
	weight = 3,
	start = function(self, a)
		hb.hold(self)
		a.data.bites = 0
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local tpos = target:get_pos()
		hb.face(self, tpos)
		local d = a.data
		if d.bites < 3 and a.t >= 0.25 * (d.bites + 1) then
			d.bites = d.bites + 1
			hb.sound("mobs_mc_wolf_bark", pos, 1.5, 0.45 + d.bites * 0.05, 32)
			if hb.edge_dist(self, pos, tpos) < (self._hb_spec.reach or 2) + 1.5 then
				hb.hurt(target, 4, self.object)
				hb.knockback(target, pos, 3, 2)
			end
		end
		return a.t > 1.0
	end,
}

hb.register_boss("wolf", {
	animal = "mobs_mc:wolf",
	textures = ANGRY,
	title = S("Old Snarlbuckle"),
	short = S("Old Snarlbuckle"),
	subtitle = S("The pack answers its call."),
	hint = S("Its pack shields Old Snarlbuckle... take down its wolves first!"),
	bar_color = "white",
	egg_colors = {"#d7d3d3", "#5a1010"},
	scale = 3.4,
	hp = 240,
	damage = 7,
	reach = 1.8,
	speed = 6.5,
	speed_enraged = 8,
	melee_interval = 0.9,
	armor = 1.0,
	stun_multiplier = 2.5,
	pitch = 0.5,
	roar = "mobs_mc_wolf_growl",
	roar_pitch = 0.3,
	abilities = {howl, pounce, maul},
	damage_multiplier = function(self)
		if pack_size(self) > 0 then
			return 0.25
		end
		return 1.0
	end,
	on_step = function(self, rt, pos)
		local n = pack_size(self)
		if (rt.pack_was or 0) > 0 and n == 0 and not hb.stunned(self) then
			hb.stun(self, 5, S("The pack is broken! Snarlbuckle falters!"))
		end
		rt.pack_was = n
		return false
	end,
	on_activate = function(self)
		local textures = self.base_texture or self.object:get_properties().textures
		if textures and textures[1] then
			textures = table.copy(textures)
			textures[1] = angry(textures[1])
			self.base_texture = textures
			self:set_textures(textures)
		end
	end,
	on_awake = function(self, pos)
		call_pack(self, pos)
	end,
	on_enrage = function(self, pos)
		call_pack(self, pos)
	end,
	loot = {
		{"mcl_mobitems:bone", 8, 16},
		{"mcl_mobitems:mutton", 2, 5},
	},
	rewards = function()
		return {M .. "snarlbuckle_fang", M .. "pack_whistle"}
	end,
	xp = 120,
})
