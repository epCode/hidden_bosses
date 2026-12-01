-- Sizzlebottom the Unstable (creeper).
-- Fights: swells up and detonates around itself, lobs sizzling powder
-- kegs, and lets loose creeperlings that chase you and blow up. When
-- enraged it becomes charged: bigger blasts, more creeperlings.
-- Weakness: explosions. Ordinary blows do 50%, but blasts (TNT, Thunder
-- Eggs, its own creeperlings) do 300%, and a creeperling going off next
-- to it leaves it stunned for 4 s.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local SKIN = {"mobs_mc_creeper.png", "mobs_mc_empty.png"}
local CHARGED = {"mobs_mc_creeper.png", "mobs_mc_creeper_charge.png"}
local FLASH = "^[brighten"

local CREEPERLING

local function creeperling_step(self, dtime)
	local pos = self.object:get_pos()
	if not pos then
		return
	end
	if self._hb_fuse then
		self._hb_fuse = self._hb_fuse - dtime
		local on = math.floor(self._hb_fuse * 8) % 2 == 0
		if on ~= self._hb_flash then
			self._hb_flash = on
			self.object:set_texture_mod(on and FLASH or "")
		end
		if self._hb_fuse <= 0 then
			-- A small creeper's blast: it digs a crater like one too.
			hb.blast(pos, 3.5, 9, self.object, {except = self.object, gain = 0.8, pitch = 1.4,
				break_radius = 2.2, limit = 40})
			self:safe_remove()
			return false
		end
		return
	end
	for _, obj in ipairs(hb.fighters_near(pos, 2.6)) do
		if not hb.untouchable(obj) then
			self._hb_fuse = 1.2
			hb.sound("tnt_ignite", pos, 1, 1.3, 16)
			return
		end
	end
end

CREEPERLING = hb.register_minion("creeperling", {
	animal = "mobs_mc:creeper",
	description = S("Creeperling"),
	scale = 0.55,
	hp = 6,
	damage = 1,
	speed = 5.5,
	lifetime = 40,
	pitch = 1.6,
	textures = {SKIN},
	do_custom = creeperling_step,
})

local function is_charged(self)
	return self._hb_phase >= 2
end

local detonate = {
	name = "detonate",
	cooldown = 10,
	range = {0, 9},
	weight = 4,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("tnt_ignite", pos, 2, 0.5, 48)
		for _, player in ipairs(hb.players_near(pos, 24)) do
			hb.actionbar(player, S("Sizzlebottom swells... run!"), "red")
		end
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		local fuse = is_charged(self) and 1.3 or 1.8
		local spec = self._hb_spec
		if a.t < fuse then
			local f = a.t / fuse
			hb.apply_scale(self, spec.scale * (1 + 0.12 * f))
			local on = math.floor(a.t * (6 + f * 10)) % 2 == 0
			if on ~= a.data.flash then
				a.data.flash = on
				if on then
					self:add_texture_mod(FLASH)
				else
					self:remove_texture_mod(FLASH)
				end
			end
			return false
		end
		if not a.data.boom then
			a.data.boom = true
			self:remove_texture_mod(FLASH)
			hb.apply_scale(self, spec.scale)
			local r = is_charged(self) and 9 or 7
			-- 16 at the centre: a full-health player in no armour survives.
			hb.blast(pos, r, 16, self.object, {
				except = self.object, knock = 16, up = 9, gain = 1.5, pitch = 0.6,
				break_radius = is_charged(self) and 4 or 3, limit = 30,
			})
			hb.ring(pos, r, "mcl_particles_smoke.png", {size = 8, spread = 5})
		end
		return a.t > fuse + 0.6
	end,
	finish = function(self)
		self:remove_texture_mod(FLASH)
		hb.apply_scale(self, self._hb_spec.scale)
	end,
}

local release_creeperlings = {
	name = "creeperlings",
	cooldown = 13,
	range = {0, 30},
	weight = 3,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("tnt_ignite", pos, 1, 1.6, 32)
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		if a.t > 0.5 and not a.data.done then
			a.data.done = true
			local charged = is_charged(self)
			hb.summon(self, CREEPERLING, charged and 5 or 3, charged and 7 or 5)
		end
		return a.t > 0.9
	end,
}

hb.register_projectile("powder_keg", {
	visual = "wielditem",
	textures = {"mcl_tnt:tnt"},
	visual_size = {x = 0.3, y = 0.3},
	gravity = 18,
	lifetime = 8,
	spin = 6,
	on_step = function(self, dtime, pos)
		local d = self.data
		if not d.fuse then
			return false
		end
		d.fuse = d.fuse - dtime
		if math.floor(d.fuse * 8) % 2 == 0 then
			hb.burst(pos, {texture = "mcl_particles_smoke.png", amount = 1, radius = 0.1, speed = 0.3, size = 1.5, life = 0.4})
		end
		if d.fuse <= 0 then
			hb.blast(pos, 3, 8, self.owner, {except = self.owner, gain = 0.8, pitch = 1.1})
			return true
		end
		return false
	end,
	on_hit_object = function(self, obj, pos)
		hb.blast(pos, 3, 8, self.owner, {except = self.owner, gain = 0.8, pitch = 1.1})
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		if not self.data.fuse then
			self.data.fuse = 1.0
			self.object:set_velocity(vector.zero())
			self.object:set_acceleration(vector.zero())
			self.object:set_pos(hit)
			hb.sound("tnt_ignite", hit, 0.6, 1.4, 16)
		end
		return false
	end,
})

local mortar = {
	name = "mortar",
	cooldown = 8,
	range = {8, 40},
	weight = 3,
	start = function(self, a)
		hb.hold(self)
		a.data.left = is_charged(self) and 4 or 3
		a.data.next = 0.3
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local d = a.data
		if d.left > 0 and a.t >= d.next then
			d.left = d.left - 1
			d.next = a.t + 0.35
			local from = vector.offset(pos, 0, self.collisionbox[5] + 0.5, 0)
			local tpos = target:get_pos()
			local spot = vector.offset(tpos, (math.random() - 0.5) * 4, 0, (math.random() - 0.5) * 4)
			hb.launch("powder_keg", from, hb.ballistic(from, spot, 1.4, 18), self.object)
			hb.sound("mcl_bows_bow_shoot", pos, 1, 0.5, 32)
		end
		return d.left <= 0 and a.t > d.next
	end,
}

hb.register_boss("creeper", {
	animal = "mobs_mc:creeper",
	hostile = true,
	textures = SKIN,
	title = S("Sizzlebottom the Unstable"),
	short = S("Sizzlebottom"),
	subtitle = S("That's a very big creeper."),
	hint = S("It shrugs off your blows... blast it! Lead its creeperlings back to it."),
	bar_color = "green",
	egg_colors = {"#0da70a", "#000000"},
	scale = 3.0,
	hp = 260,
	damage = 7,
	reach = 1.8,
	speed = 4.5,
	speed_enraged = 5.5,
	melee_interval = 1.4,
	melee_knockback = 12,
	armor = 0.5,
	stun_multiplier = 2.5,
	pitch = 0.5,
	roar = "tnt_ignite",
	roar_pitch = 0.4,
	abilities = {detonate, release_creeperlings, mortar},
	damage_multiplier = function(self, reason)
		if reason.flags and reason.flags.is_explosion then
			local src = reason.source and reason.source:is_valid() and reason.source:get_luaentity()
			if src and src.name == CREEPERLING and not hb.stunned(self) then
				core.after(0, function()
					if self.object:is_valid() and self._hb_state == "fight" then
						hb.stun(self, 4, S("Caught in the blast! Sizzlebottom is stunned!"))
					end
				end)
			end
			return 3.0
		end
	end,
	on_enrage = function(self)
		self.base_texture = table.copy(CHARGED)
		self:set_textures(self.base_texture)
		local pos = self.object:get_pos()
		hb.lightning(pos, self.object, {except = self.object, fire = false})
	end,
	on_activate = function(self)
		if self._hb_phase >= 2 then
			self.base_texture = table.copy(CHARGED)
			self:set_textures(self.base_texture)
		end
	end,
	loot = {
		{"mcl_mobitems:gunpowder", 12, 24},
		{"mcl_tnt:tnt", 2, 4},
	},
	rewards = function()
		return {M .. "blastproof_hide", M .. "mining_charge 10"}
	end,
	xp = 130,
})
