-- Stormhoof (horse; donkeys and mules have their own versions).
-- Fights: galloping charges that trample everything, a rear kick for
-- anyone sneaking up behind, and thunder calls that bring lightning down
-- on marked spots around the target.
-- Weakness: it takes 50% damage, but it can be tamed. After each charge
-- it is winded for a few seconds: use it (right-click) to leap on its
-- back. Then survive the rodeo: press the key it shows (left, right or
-- jump) before it bucks you off. Break its wild spirit and it is yours,
-- a tamed horse faster and higher-jumping than any other, and it drops
-- its rewards as if defeated.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local SPIRIT = 5
local CUES = {
	left = S("<< LEAN LEFT"),
	right = S("LEAN RIGHT >>"),
	jump = S("^ HOLD ON (JUMP) ^"),
}
local CUE_KEYS = {"left", "right", "jump"}

-- Read through a hook so the self-test can press keys.
function hb.get_controls(player)
	return player:get_player_control()
end

local function lightning_mod()
	return rawget(_G, "mcl_lightning")
end

------------------------------------------------------------------------
-- Rider handling.
------------------------------------------------------------------------

local function attach_rider(self, player)
	local rt = hb.rt(self)
	local vs = self.object:get_properties().visual_size
	player:set_attach(self.object, "", {x = 0, y = 4.17, z = -1.75}, {x = 0, y = 0, z = 0})
	if mcl_player.players[player] then
		mcl_player.players[player].attached = true
	end
	-- The neck and head scale with the boss; lift the camera above them.
	local s = self._hb_scale or 1
	player:set_eye_offset({x = 0, y = 3 + 6 * s, z = -4 * s}, {x = 0, y = 0, z = 0})
	player:set_properties({visual_size = {x = 1 / vs.x, y = 1 / vs.y}})
	local name = player:get_player_name()
	core.after(0.2, function()
		local p = core.get_player_by_name(name)
		if p then
			mcl_player.player_set_animation(p, "sit_mount", 30)
		end
	end)
	rt.rider = player
end

local function detach_rider(self, throw)
	local rt = hb.rt(self)
	local p = rt.rider
	rt.rider = nil
	if not p or not p:is_valid() then
		return
	end
	if p:get_attach() == self.object then
		p:set_detach()
	end
	if mcl_player.players[p] then
		mcl_player.players[p].attached = false
	end
	p:set_eye_offset({x = 0, y = 0, z = 0}, {x = 0, y = 0, z = 0})
	p:set_properties({visual_size = {x = 1, y = 1}})
	mcl_player.player_set_animation(p, "stand", 30)
	if throw then
		local pos = self.object:get_pos()
		core.after(0.05, function()
			if p:is_valid() then
				local dir = hb.yaw_to_dir(math.random() * math.pi * 2)
				p:add_velocity(vector.new(dir.x * 10, 9, dir.z * 10))
				hb.hurt(p, 6, self.object)
			end
		end)
		hb.sound("mobs_mc_horse_random", pos, 1.5, 0.6, 32)
	end
end

local function spawn_tamed(self, pos, owner)
	local spec = self._hb_spec
	local animal = self._hb_from or spec.animal
	local data = self._hb_animal_sd and core.deserialize(self._hb_animal_sd) or {}
	data._hb_hidden = false
	data.tamed = true
	data.owner = owner
	data.nametag = spec.tame_name
	data.health = 40
	data.hp_max = 40
	data._physics_factors = data._physics_factors or {}
	for field, value in pairs({movement_speed = 8.0, jump_height = 21}) do
		data[field] = value
		if data._physics_factors[field] then
			data._physics_factors[field].base = value
		end
	end
	local obj = core.add_entity(pos, animal, core.serialize(data))
	if obj then
		obj:set_properties({hp_max = 40})
		local ent = obj:get_luaentity()
		if ent then
			ent.hp_max = 40
			ent.health = 40
			ent.movement_speed = 8.0
			ent.jump_height = 21
			if ent.set_nametag then
				ent:set_nametag(spec.tame_name)
			end
		end
	end
	return obj
end

local function finish_taming(self, pos)
	local rt = hb.rt(self)
	local rider = rt.rider
	local name = rider and rider:is_valid() and rider:get_player_name()
	detach_rider(self, false)
	hb.drop_loot(self, pos, rider)
	hb.fling_items(pos, {ItemStack("mcl_mobitems:saddle")})
	if name then
		spawn_tamed(self, pos, name)
	end
	hb.sound("mcl_totems_totem", pos, 0.8, 1.2, 64)
	hb.sound("mobs_mc_horse_random", pos, 1.5, 0.9, 48)
	hb.burst(pos, {
		texture = "mcl_particles_totem" .. math.random(1, 4) .. ".png",
		amount = 60, radius = 1.5, y1 = 2, speed = 6, up = 8, size = 3, life = 2, glow = 10,
	})
	hb.announce(name and S("@1 has tamed @2!", name, self._hb_spec.title)
		or S("@1 has been tamed.", self._hb_spec.title))
	if rider and rider:is_valid() then
		hb.title({rider}, S("Tamed!"), S("@1 is yours now.", self._hb_spec.tame_name), "green")
	end
	hb.active[self] = nil
	self:safe_remove()
end

local function spirit_bar(n)
	return string.rep("#", n) .. string.rep("-", SPIRIT - n)
end

local function end_rodeo(self, thrown)
	detach_rider(self, thrown)
	self._hb_state = "fight"
	self._hb_rodeo = nil
	self._hb_gcd = 1.5
	hb.release(self)
end

local function rodeo_step(self, rt, pos, dtime)
	local p = rt.rider
	local r = self._hb_rodeo
	if not r or not p or not p:is_valid() or p:get_hp() <= 0 or p:get_attach() ~= self.object then
		end_rodeo(self, false)
		return
	end
	-- Wild bucking gallop.
	r.wander = (r.wander or 0) - dtime
	if r.wander <= 0 then
		r.wander = 0.7 + math.random() * 0.6
		r.dir = hb.yaw_to_dir(math.random() * math.pi * 2)
	end
	r.dir = r.dir or hb.yaw_to_dir(self:get_yaw())
	hb.drive(self, r.dir.x * 6, r.dir.z * 6)
	self:set_yaw(hb.dir_to_yaw(r.dir) + math.sin(core.get_us_time() / 1e5) * 0.35)
	hb.unstick(self, rt, pos, dtime)
	rt.wants_move = true

	local window = self._hb_phase >= 2 and 0.85 or 1.1
	if r.cue then
		r.cue_t = r.cue_t + dtime
		local ctrl = hb.get_controls(p)
		local wrong = false
		for _, k in ipairs(CUE_KEYS) do
			if k ~= r.cue and ctrl[k] and r.cue_t > 0.2 then
				wrong = true
			end
		end
		if ctrl[r.cue] and not wrong then
			r.cue = nil
			r.gap = 0.6 + math.random() * 0.7
			self._hb_spirit = self._hb_spirit - 1
			hb.sound("mobs_mc_horse_hurt", pos, 1.2, 0.6, 32)
			hb.burst(vector.offset(pos, 0, self.collisionbox[5], 0), {
				texture = "mcl_particles_crit.png", amount = 12, radius = self._hb_half, speed = 3, size = 2,
			})
			if self._hb_spirit <= 0 then
				finish_taming(self, pos)
				return
			end
			hb.actionbar(p, S("Good! Wild spirit: [@1]", spirit_bar(self._hb_spirit)), "green")
		elseif wrong or r.cue_t > window then
			hb.actionbar(p, S("@1 throws you off!", self._hb_spec.title), "red")
			end_rodeo(self, true)
			return
		end
	else
		r.gap = (r.gap or 1) - dtime
		if r.gap <= 0 then
			r.cue = CUE_KEYS[math.random(#CUE_KEYS)]
			r.cue_t = 0
			mcl_title.set(p, "title", {text = CUES[r.cue], color = "gold", bold = true, stay = 18})
			self.object:add_velocity(vector.new(0, 5, 0))
			hb.sound("mobs_mc_horse_random", pos, 1.2, 0.5, 32)
		end
	end
end

local function try_mount(self, clicker)
	local rt = hb.rt(self)
	if not clicker:is_player() or clicker:get_attach() or rt.rider then
		return
	end
	local pos = self.object:get_pos()
	if hb.edge_dist(self, pos, clicker:get_pos()) > 3 then
		return
	end
	if not self._hb_winded and not hb.stunned(self) then
		hb.hint(clicker, "horse_wild", S("It's too wild to mount now... wait until it's winded."))
		return
	end
	hb.end_ability(self, true)
	self._hb_stun = 0
	self._hb_winded = nil
	self._hb_state = "rodeo"
	self._hb_rodeo = {gap = 1.2}
	attach_rider(self, clicker)
	hb.title({clicker}, S("Hold on!"), S("Press the key it shows before it throws you!"), "gold")
end

------------------------------------------------------------------------
-- Abilities.
------------------------------------------------------------------------

local gallop = {
	name = "gallop",
	cooldown = 7,
	range = {6, 36},
	weight = 3,
	start = function(self, a, target, pos)
		a.data.dir = hb.hdir(pos, target:get_pos())
		a.data.stage = "windup"
		hb.hold(self)
		hb.sound("mobs_mc_horse_random", pos, 1.5, 0.45, 64)
	end,
	step = function(self, a, dtime, pos, target)
		local d = a.data
		if d.stage == "windup" then
			hb.hold(self)
			if target and target:is_valid() then
				d.dir = hb.hdir(pos, target:get_pos())
			end
			self:set_yaw(hb.dir_to_yaw(d.dir))
			if a.t > 0.6 then
				d.stage = "charge"
				d.charge_start = a.t
				self:set_animation("run")
			end
			return false
		elseif d.stage == "charge" then
			local res = hb.charge_step(self, a, dtime, pos, target, {
				speed = self._hb_phase >= 2 and 22 or 20, turn = 0.35, damage = 10, kb = 16, up = 7,
			})
			if res == "wall" or a.t - d.charge_start > 2.2 then
				d.stage = "winded"
				d.wt = a.t
				self._hb_winded = true
				hb.hold(self)
				self:set_animation("stand")
				hb.sound("mobs_mc_horse_hurt", pos, 1, 0.5, 32)
				for _, player in ipairs(hb.players_near(pos, 32)) do
					hb.hint(player, "horse_winded", S("@1 is winded... leap onto its back (use key)!", self._hb_spec.title))
				end
			end
			return false
		end
		hb.hold(self)
		local mouth = hb.mouth_pos(self, pos, 0.8)
		if math.floor(a.t * 4) ~= math.floor((a.t - dtime) * 4) then
			hb.burst(mouth, {texture = "mcl_particles_smoke.png", amount = 3, radius = 0.2, speed = 1, up = 1, size = 2, gravity = 0})
		end
		return a.t - d.wt > (self._hb_phase >= 2 and 2.4 or 3.2)
	end,
	finish = function(self)
		self._hb_winded = nil
		self:set_animation("walk")
	end,
}

local rear_kick = {
	name = "rear_kick",
	cooldown = 4,
	range = {0, 9},
	weight = 6,
	can_use = function(self, target, dist, pos)
		local fwd = hb.yaw_to_dir(self:get_yaw())
		local to = hb.hdir(pos, target:get_pos())
		return fwd.x * to.x + fwd.z * to.z < -0.3 and hb.edge_dist(self, pos, target:get_pos()) < 4
	end,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_horse_random", pos, 1.2, 0.7, 32)
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		if a.t > 0.35 and not a.data.kicked then
			a.data.kicked = true
			local back = vector.multiply(hb.yaw_to_dir(self:get_yaw()), -1)
			hb.burst(vector.add(pos, vector.multiply(back, self._hb_half)), {
				texture = "mcl_particles_smoke.png", amount = 12, radius = 0.6, speed = 3, size = 3,
			})
			hb.sound("default_punch", pos, 2, 0.4, 24)
			for _, obj in ipairs(hb.victims_near(pos, self._hb_half + 4, self.object, true)) do
				if hb.in_cone(pos, back, obj:get_pos(), math.rad(70), self._hb_half + 4) then
					hb.hurt(obj, 12, self.object)
					hb.knockback(obj, pos, 20, 6)
				end
			end
		end
		return a.t > 0.8
	end,
}

local function strike(self, spot)
	local lm = lightning_mod()
	if hb.settings.griefing and lm and lm.strike then
		lm.strike(spot)
		return
	end
	hb.sound("lightning_thunder", spot, 1, 1, 64)
	for i = 0, 12 do
		core.add_particle({
			pos = vector.offset(spot, (math.random() - 0.5) * 0.4, i * 1.5, (math.random() - 0.5) * 0.4),
			expirationtime = 0.3, size = 8, texture = "mcl_particles_crit.png^[colorize:#cfe8ff:200", glow = 14,
		})
	end
	for _, obj in ipairs(hb.victims_near(spot, 2.5, self.object, true)) do
		hb.hurt(obj, 8, self.object, "lightning_bolt")
		mcl_burning.set_on_fire(obj, 3)
	end
end

local thunder_call = {
	name = "thunder_call",
	cooldown = 14,
	range = {0, 40},
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_horse_random", pos, 2, 0.35, 64)
		hb.sound("lightning_thunder", pos, 0.4, 1.5, 64)
		local tpos = target:get_pos()
		local spots = {vector.copy(tpos)}
		for _ = 1, self._hb_phase >= 2 and 3 or 2 do
			spots[#spots + 1] = vector.offset(tpos, (math.random() - 0.5) * 9, 0, (math.random() - 0.5) * 9)
		end
		a.data.spots = spots
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		local d = a.data
		if not d.struck then
			if math.floor(a.t * 10) ~= math.floor((a.t - dtime) * 10) then
				for _, s in ipairs(d.spots) do
					core.add_particlespawner({
						amount = 6, time = 0.1,
						pos = {min = vector.offset(s, -0.4, 0, -0.4), max = vector.offset(s, 0.4, 3, 0.4)},
						vel = {min = vector.new(-0.5, 1, -0.5), max = vector.new(0.5, 3, 0.5)},
						exptime = {min = 0.3, max = 0.6}, size = {min = 1, max = 2.5},
						texture = "mcl_particles_crit.png^[colorize:#9fd0ff:200", glow = 14,
					})
				end
			end
			if a.t > 1.4 then
				d.struck = true
				for _, s in ipairs(d.spots) do
					strike(self, s)
				end
			end
			return false
		end
		return a.t > 1.9
	end,
}

------------------------------------------------------------------------
-- Registration (horse, donkey, mule).
------------------------------------------------------------------------

local function make_spec(animal, title, tame_name, scale, egg)
	return {
		animal = animal,
		setting = "horse",
		title = title,
		tame_name = tame_name,
		subtitle = S("No rider has ever stayed on."),
		hint = S("It's too strong to beat down... ride it while it's winded!"),
		bar_color = "blue",
		egg_colors = egg,
		scale = scale,
		hp = 300,
		damage = 10,
		reach = 1.8,
		speed = 7,
		speed_enraged = 8.5,
		melee_interval = 1.4,
		melee_knockback = 12,
		armor = 0.5,
		stun_multiplier = 2.0,
		pitch = 0.5,
		roar = "mobs_mc_horse_random",
		roar_pitch = 0.4,
		abilities = {gallop, rear_kick, thunder_call},
		on_rightclick = try_mount,
		states = {rodeo = rodeo_step},
		on_activate = function(self)
			self._hb_spirit = self._hb_spirit or SPIRIT
			self._hb_winded = nil
			if self._hb_state == "rodeo" then
				self._hb_state = "fight"
				self._hb_rodeo = nil
			end
		end,
		on_death_start = function(self)
			detach_rider(self, false)
		end,
		on_revert = function(self)
			detach_rider(self, false)
		end,
		def = {
			on_deactivate = function(self, removal)
				detach_rider(self, false)
				hb.active[self] = nil
				return mcl_mobs.mob_class.on_deactivate(self, removal)
			end,
		},
		loot = {
			{"mcl_mobitems:leather", 8, 12},
			{"mcl_core:apple_gold", 1, 2},
		},
		rewards = function()
			return {M .. "stormcaller_horseshoe", M .. "windswept_mane"}
		end,
		xp = 140,
	}
end

hb.register_boss("horse", make_spec("mobs_mc:horse", S("Stormhoof"), "Stormhoof", 2.4, {"#c09e7d", "#3fd0ff"}))
hb.register_boss("donkey", make_spec("mobs_mc:donkey", S("Old Thunder-Ears"), "Thunder-Ears", 2.6, {"#534538", "#3fd0ff"}))
hb.register_boss("mule", make_spec("mobs_mc:mule", S("The Stubborn Storm"), "Stubborn Storm", 2.5, {"#4b3525", "#3fd0ff"}))
