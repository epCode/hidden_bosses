-- Groanwallop the Lummox (zombie, husk).
-- Fights: groans for the horde (zombies come shambling in from the dark,
-- like Minecraft's zombie reinforcements), reaches out with both long
-- arms to drag you in, and swings an arm in a wide fling.
-- Weakness: the head. Its great slab of a body shrugs off blows (35%),
-- but hits to the head (arrows, or strikes from high ground) deal 300%;
-- three within 10 s make it reel for 4 s.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local DIRT = "default_dirt.png"

local GROANLING = hb.register_minion("groanling", {
	animal = "mobs_mc:zombie",
	description = S("Groanling"),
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

local horde_call = {
	name = "horde_call",
	cooldown = 16,
	range = {0, 30},
	weight = 3,
	start = function(self, a, target, pos)
		hb.hold(self)
		self:set_animation("punch")
		hb.sound("mobs_mc_zombie_growl", pos, 3, 0.35, 64)
		a.data.target = target
		for _, player in ipairs(hb.players_near(pos, 40)) do
			hb.actionbar(player, S("Groanwallop groans for the horde!"), "dark_green")
		end
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		local d = a.data
		if a.t > 0.8 and not d.called then
			d.called = true
			local target = d.target
			local around = target and target:is_valid() and target:get_pos() or pos
			local n = self._hb_phase >= 2 and 5 or 3
			local cap = self._hb_phase >= 2 and 7 or 5
			-- From the dark, out past the edge of the fight.
			hb.call_in(self, GROANLING, n, cap, 9, 14, around)
			hb.sound("mobs_mc_zombie_growl", around, 1.5, 0.8, 48)
		end
		return a.t > 1.4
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

-- Both long arms out: everyone in front is grabbed and dragged in.
local long_grab = {
	name = "long_grab",
	cooldown = 11,
	range = {3, 10},
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.face(self, target:get_pos())
		self:set_animation("punch")
		hb.sound("mobs_mc_zombie_growl", pos, 2, 0.4, 48)
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if target and target:is_valid() and a.t < 0.5 then
			hb.face(self, target:get_pos())
		end
		if a.t > 0.7 and not a.data.grabbed then
			a.data.grabbed = true
			local dir = hb.yaw_to_dir(self:get_yaw())
			local r = self._hb_half + 8
			hb.sound("default_punch", pos, 2, 0.5, 32)
			for _, obj in ipairs(hb.victims_near(pos, r, self.object, true)) do
				local opos = obj:get_pos()
				if hb.in_cone(pos, dir, opos, math.rad(35), r) then
					hb.hurt(obj, 4, self.object)
					local pull = hb.hdir(opos, pos)
					local dist = math.max(0, hb.hdist(opos, pos) - self._hb_half - 1.5)
					obj:add_velocity(vector.new(pull.x * (6 + dist * 1.8), 5, pull.z * (6 + dist * 1.8)))
					hb.burst(vector.offset(opos, 0, 1, 0), {texture = "mcl_particles_smoke.png", amount = 6, radius = 0.4, speed = 1, size = 2})
				end
			end
		end
		return a.t > 1.2
	end,
}

hb.register_boss("zombie", {
	animal = "mobs_mc:zombie",
	also = {"mobs_mc:husk"},
	hostile = true,
	title = S("Groanwallop the Lummox"),
	short = S("Groanwallop"),
	subtitle = S("Big. Hungry. Unwashed."),
	hint = S("Its great bulk soaks up your blows... aim for the head!"),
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
	abilities = {horde_call, fling, long_grab},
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
					hb.stun(self, 4, S("Groanwallop reels!"))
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
			hb.force_ability(self, "horde_call", target, pos)
		end
	end,
	loot = {
		{"mcl_mobitems:rotten_flesh", 10, 20},
		{"mcl_core:iron_ingot", 2, 5},
		{"mcl_farming:carrot_item", 1, 3},
		{"mcl_farming:potato_item", 1, 3},
	},
	rewards = function()
		return {M .. "noggin_knocker", M .. "iron_stomach"}
	end,
	xp = 140,
})
