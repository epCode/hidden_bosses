-- The Spitting Despot (llama).
-- Fights: rapid spit volleys, a slow homing Great Gob that sickens and
-- slows whoever it hits, kicks, and (enraged) a caravan of biting crias.
-- Weakness: its woolly bulk takes only 25% damage. But the Great Gob can
-- be sent back: punch it or block it with a raised shield and it flies
-- home. A returned gob hits the Despot for heavy damage and leaves it
-- choking (stunned, taking 250%).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local GOB = "mcla_hidden_bosses_gob.png"
local REFLECT_DAMAGE = 40

local function shields()
	return rawget(_G, "mcl_shields")
end

local CRIA = hb.register_minion("despot_cria", {
	animal = "mobs_mc:llama",
	description = S("Despot's Cria"),
	scale = 0.5,
	hp = 10,
	damage = 3,
	speed = 5,
	lifetime = 45,
})

hb.register_projectile("boss_spit", {
	visual = "sprite",
	textures = {GOB},
	visual_size = {x = 0.35, y = 0.35},
	gravity = 3,
	lifetime = 4,
	on_hit_object = function(self, obj, pos)
		hb.hurt(obj, 3, self.owner, "spit")
		hb.effect(obj, "slowness", 1, 2)
		hb.burst(pos, {texture = GOB, amount = 6, radius = 0.2, speed = 2, size = 1.5})
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		hb.burst(hit, {texture = GOB, amount = 5, radius = 0.2, speed = 1.5, size = 1.5})
		return true
	end,
})

local function deflect(self, by)
	if self.deflected then
		return
	end
	local boss = self.owner and self.owner:is_valid() and self.owner
	if not boss then
		return
	end
	self.deflected = true
	self.deflected_by = by
	local pos = self.object:get_pos()
	local bpos = boss:get_pos()
	local bent = boss:get_luaentity()
	local aim = vector.offset(bpos, 0, bent and bent.collisionbox[5] * 0.6 or 1.5, 0)
	self.object:set_velocity(vector.multiply(vector.direction(pos, aim), 20))
	self.object:set_properties({textures = {GOB .. "^[brighten"}})
	hb.sound("mcl_block", pos, 1, 1.2, 24)
	hb.burst(pos, {texture = "mcl_particles_crit.png", amount = 14, radius = 0.4, speed = 4, size = 2})
	if by and by:is_player() then
		hb.actionbar(by, S("Return to sender!"), "green")
	end
end

hb.register_projectile("great_gob", {
	visual = "sprite",
	textures = {GOB},
	visual_size = {x = 1.6, y = 1.6},
	glow = 3,
	gravity = 0,
	lifetime = 7,
	pointable = true,
	selectionbox = {-0.7, -0.7, -0.7, 0.7, 0.7, 0.7},
	on_step = function(self, dtime, pos)
		local boss = self.owner and self.owner:is_valid() and self.owner
		local vel = self.object:get_velocity()
		if self.deflected then
			if boss then
				-- Home in on the Despot.
				local bent = boss:get_luaentity()
				local aim = vector.offset(boss:get_pos(), 0, bent and bent.collisionbox[5] * 0.6 or 1.5, 0)
				local want = vector.multiply(vector.direction(pos, aim), 20)
				self.object:set_velocity(vector.add(vector.multiply(vel, 0.7), vector.multiply(want, 0.3)))
			end
			return false
		end
		-- Lazy homing on the target.
		local target = self.data.target
		if target and target:is_valid() and self.age < 3.5 then
			local aim = vector.offset(target:get_pos(), 0, 1, 0)
			local want = vector.multiply(vector.direction(pos, aim), 11)
			self.object:set_velocity(vector.add(vector.multiply(vel, 0.93), vector.multiply(want, 0.07)))
		end
		-- Shield block sends it back.
		local sh = shields()
		if sh and sh.is_blocking then
			for _, player in ipairs(hb.players_near(pos, 2.6)) do
				if sh.is_blocking(player) then
					local look = player:get_look_dir()
					local to = vector.direction(player:get_pos(), pos)
					if look.x * to.x + look.z * to.z > 0.2 then
						deflect(self, player)
						return false
					end
				end
			end
		end
		if math.floor(self.age * 8) ~= math.floor((self.age - dtime) * 8) then
			hb.burst(pos, {texture = GOB, amount = 2, radius = 0.4, speed = 0.5, size = 1.5, life = 0.6, gravity = -4})
		end
		return false
	end,
	on_punch = function(self, puncher)
		if puncher and puncher:is_player() then
			deflect(self, puncher)
		end
	end,
	on_hit_object = function(self, obj, pos)
		local ent = obj:get_luaentity()
		if self.deflected then
			if obj == self.owner and ent and ent._hb_boss then
				local by = self.deflected_by
				local reason = {
					type = "spit", direct = self.object,
					source = by and by:is_valid() and by or self.object,
					_hb_reflected = true,
				}
				mcl_damage.finish_reason(reason)
				mcl_util.deal_damage(obj, REFLECT_DAMAGE, reason)
				hb.burst(pos, {texture = GOB, amount = 40, radius = 0.8, speed = 5, size = 3})
				hb.sound("watersplash", pos, 1.5, 0.5, 32)
				if ent._hb_state == "fight" then
					hb.stun(ent, 4, S("The Despot chokes on its own spit! Strike now!"))
				end
				return true
			end
			if obj:is_player() then
				return false
			end
		end
		hb.hurt(obj, 10, self.owner, "spit")
		hb.effect(obj, "nausea", 1, 6)
		hb.effect(obj, "slowness", 3, 3)
		hb.knockback(obj, pos, 8, 4)
		hb.burst(pos, {texture = GOB, amount = 30, radius = 0.6, speed = 4, size = 3})
		hb.sound("watersplash", pos, 1, 0.8, 24)
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		hb.burst(hit, {texture = GOB, amount = 20, radius = 0.5, speed = 3, size = 2.5})
		hb.sound("watersplash", hit, 0.8, 0.8, 24)
		return true
	end,
})

local volley = {
	name = "spit_volley",
	cooldown = 3.5,
	range = {4, 36},
	weight = 3,
	start = function(self, a)
		hb.hold(self)
		a.data.left = self._hb_phase >= 2 and 6 or 4
		a.data.next = 0.2
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local tpos = vector.offset(target:get_pos(), 0, 1.2, 0)
		hb.face(self, tpos)
		if a.t >= a.data.next and a.data.left > 0 then
			a.data.left = a.data.left - 1
			a.data.next = a.t + 0.18
			local mouth = hb.mouth_pos(self, pos, 0.9)
			local dir = vector.direction(mouth, tpos)
			dir = vector.normalize(vector.offset(dir, (math.random() - 0.5) * 0.08, 0.02, (math.random() - 0.5) * 0.08))
			hb.launch("boss_spit", mouth, vector.multiply(dir, 26), self.object)
			hb.sound("mobs_mc_llama", pos, 0.6, 1.1, 24)
		end
		return a.data.left <= 0 and a.t > a.data.next
	end,
}

local great_gob = {
	name = "great_gob",
	cooldown = 9,
	range = {6, 36},
	weight = 4,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_llama", pos, 1.5, 0.4, 48)
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local tpos = vector.offset(target:get_pos(), 0, 1, 0)
		hb.face(self, tpos)
		local mouth = hb.mouth_pos(self, pos, 0.9)
		if not a.data.fired then
			core.add_particle({
				pos = vector.offset(mouth, (math.random() - 0.5) * 2, (math.random() - 0.5) * 2, (math.random() - 0.5) * 2),
				velocity = vector.zero(), expirationtime = 0.3, size = 2, texture = GOB,
			})
			if a.t > 1.2 then
				a.data.fired = true
				hb.launch("great_gob", mouth, vector.multiply(vector.direction(mouth, tpos), 11),
					self.object, {target = target})
				hb.sound("mobs_mc_llama", pos, 2, 0.3, 64)
				for _, player in ipairs(hb.players_near(pos, 40)) do
					hb.hint(player, "llama_gob", S("A Great Gob! Punch it or raise a shield to send it back!"))
				end
			end
			return false
		end
		return a.t > 1.6
	end,
}

local caravan = {
	name = "caravan",
	cooldown = 22,
	range = {0, 36},
	phase = 2,
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_llama", pos, 2, 0.6, 48)
		hb.summon(self, CRIA, 2, 4)
	end,
	step = function(self, a)
		hb.hold(self)
		return a.t > 0.8
	end,
}

-- Keeps 8-15 nodes away to spit; kicks anyone who closes in.
local function kite(self, rt, target, pos, dtime)
	local tpos = target:get_pos()
	local d = hb.hdist(pos, tpos)
	if hb.edge_dist(self, pos, tpos) <= self._hb_spec.reach + 0.5 then
		hb.chase(self, rt, target, pos, dtime)
		return
	end
	rt.forced = nil
	if d < 8 then
		local away = hb.hdir(tpos, pos)
		self:go_to_pos(vector.add(pos, vector.multiply(away, 4)), self._hb_speed, "walk")
		rt.wants_move = true
	elseif d > 15 then
		self:go_to_pos(tpos, self._hb_speed, "walk")
		rt.wants_move = true
	else
		self:halt_in_tracks(false, true)
		hb.face(self, tpos)
		rt.wants_move = false
	end
	hb.unstick(self, rt, pos, dtime, target)
end

hb.register_boss("llama", {
	animal = "mobs_mc:llama",
	title = S("The Spitting Despot"),
	subtitle = S("It does not take kindly to being touched."),
	hint = S("Your blows sink into its wool... give it a taste of its own spit!"),
	bar_color = "dark_purple",
	egg_colors = {"#c09e7d", "#995f40"},
	scale = 2.8,
	hp = 280,
	damage = 7,
	reach = 1.8,
	speed = 4,
	speed_enraged = 5,
	melee_interval = 1.4,
	melee_knockback = 10,
	armor = 0.25,
	stun_multiplier = 2.5,
	pitch = 0.5,
	roar = "mobs_mc_llama",
	roar_pitch = 0.35,
	abilities = {volley, great_gob, caravan},
	chase = kite,
	damage_multiplier = function(self, reason)
		if reason._hb_reflected then
			return 1
		end
		return 0.25
	end,
	loot = {
		{"mcl_mobitems:leather", 6, 10},
		{"mcl_wool:white_carpet", 4, 8},
	},
	rewards = function()
		return {M .. "spitfire_gourd", M .. "saddlebag"}
	end,
	xp = 140,
})
