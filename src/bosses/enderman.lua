-- Gogglestare the Lanky (enderman).
-- Fights: teleports behind you and strikes, rips up blocks and hurls
-- them, and stares: like any enderman, meet its eyes and it shrieks,
-- teleports to you and lashes out (a carved pumpkin on your head keeps
-- you safe). When enraged it calls endermites. Arrows never touch it; it
-- teleports away from them.
-- Weakness: water, as for every enderman. Rain and water hurt it (4x),
-- stepping into water soaks it (stunned 3 s) and a splash of water
-- (splash water bottle) staggers it for 4 s.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local PORTAL = "mcl_portals_particle%d.png"
local TELEPORT = "mcl_particles_teleport.png"

local MITE = hb.register_minion("endermite", {
	animal = "mobs_mc:endermite",
	description = S("Endermite"),
	scale = 1.2,
	hp = 4,
	damage = 2,
	speed = 6,
	lifetime = 35,
	pitch = 0.9,
})

-- The purple specks every enderman gives off.
local function portal_tex()
	return PORTAL:format(math.random(1, 5))
end

local function poof(pos, self)
	hb.burst(pos, {texture = portal_tex(), amount = 30, radius = self._hb_half, y1 = self.collisionbox[5],
		speed = 1.5, size = 3, glow = 10, gravity = 0})
end

local find_stand = hb.find_stand

local function teleport(self, to)
	local from = self.object:get_pos()
	hb.sound("mobs_mc_enderman_teleport_src", from, 1.5, 0.6, 48)
	poof(from, self)
	self.object:set_pos(to)
	hb.rt(self).prev_pos = vector.copy(to)
	hb.sound("mobs_mc_enderman_teleport_dst", to, 1.5, 0.6, 48)
	poof(to, self)
end

-- Somewhere 6-10 nodes from the target.
local function blink_away(self, target)
	local tpos = target and target:is_valid() and target:get_pos() or self.object:get_pos()
	for _ = 1, 8 do
		local a = math.random() * math.pi * 2
		local r = 6 + math.random() * 4
		local spot = find_stand(vector.offset(tpos, math.cos(a) * r, 0, math.sin(a) * r))
		if spot then
			teleport(self, spot)
			return true
		end
	end
	return false
end

local blink_strike = {
	name = "blink_strike",
	cooldown = 5,
	range = {0, 32},
	weight = 4,
	start = function(self, a, target, pos)
		hb.hold(self)
		local tpos = target:get_pos()
		local look = target:is_player() and target:get_look_dir() or hb.hdir(pos, tpos)
		local back = vector.normalize(vector.new(look.x, 0, look.z))
		if vector.length(back) < 0.1 then
			back = hb.hdir(tpos, pos)
		end
		local spot = find_stand(vector.subtract(tpos, vector.multiply(back, self._hb_half + 2)))
		if spot then
			teleport(self, spot)
		end
		hb.face(self, tpos)
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local tpos = target:get_pos()
		hb.face(self, tpos)
		if a.t > 0.4 and not a.data.hit then
			a.data.hit = true
			self:set_animation("attack")
			if hb.edge_dist(self, pos, tpos) < (self._hb_spec.reach or 2) + 1.5 then
				hb.hurt(target, 10, self.object)
				hb.knockback(target, pos, 9, 5)
			end
			hb.sound("mobs_mc_enderman_hurt", pos, 1.5, 0.5, 32)
		end
		return a.t > 0.8
	end,
}

hb.register_projectile("hurled_block", {
	visual = "wielditem",
	textures = {"mcl_end:end_stone"},
	visual_size = {x = 0.6, y = 0.6},
	gravity = 14,
	lifetime = 6,
	spin = 5,
	on_hit_object = function(self, obj, pos)
		hb.hurt(obj, 9, self.owner)
		hb.knockback(obj, pos, 8, 4)
		if self.data.block then
			core.add_item(pos, self.data.block)
		end
		hb.burst(pos, {texture = "mcl_particles_smoke.png", amount = 10, radius = 0.4, speed = 2, size = 2})
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		if self.data.block then
			core.add_item(hit, self.data.block)
		end
		hb.sound("default_dig_cracky", hit, 1, 0.7, 24)
		hb.burst(hit, {texture = "mcl_particles_smoke.png", amount = 10, radius = 0.4, speed = 2, size = 2})
		return true
	end,
})

-- Takes a block from beside its feet (when it may grief).
local function rip_block(self, pos)
	if not hb.settings.griefing then
		return nil
	end
	local c = vector.round(pos)
	local r = math.ceil(self._hb_half) + 1
	for _ = 1, 10 do
		local p = vector.offset(c, math.random(-r, r), -1, math.random(-r, r))
		local node = core.get_node(p)
		if hb.solid(node) and hb.breakable(p, node, 3) and core.registered_items[node.name] then
			local above = core.get_node(vector.offset(p, 0, 1, 0))
			if not hb.solid(above) then
				core.remove_node(p)
				core.check_for_falling(p)
				return node.name, p
			end
		end
	end
	return nil
end

local block_hurl = {
	name = "block_hurl",
	cooldown = 7,
	range = {6, 36},
	weight = 3,
	start = function(self, a, target, pos)
		hb.hold(self)
		self:set_animation("attack")
		a.data.left = self._hb_phase >= 2 and 3 or 2
		a.data.next = 0.5
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local tpos = vector.offset(target:get_pos(), 0, 1, 0)
		hb.face(self, tpos)
		local d = a.data
		if d.left > 0 and a.t >= d.next then
			d.left = d.left - 1
			d.next = a.t + 0.6
			local block, from_pos = rip_block(self, pos)
			if from_pos then
				hb.burst(from_pos, {texture = "mcl_particles_smoke.png", amount = 8, radius = 0.5, speed = 1, size = 2})
			end
			local hand = vector.offset(pos, 0, self.collisionbox[5] * 0.8, 0)
			local t = vector.distance(hand, tpos) / 20
			local obj = hb.launch("hurled_block", hand, hb.ballistic(hand, tpos, t, 14), self.object, {block = block})
			if obj and block then
				obj:set_properties({textures = {block}})
			end
			hb.sound("mobs_mc_enderman_random", pos, 1, 0.6, 32)
		end
		return d.left <= 0 and a.t > d.next
	end,
}

local function looking_at(player, point)
	local eye = vector.offset(player:get_pos(), 0, player:get_properties().eye_height or 1.5, 0)
	local to = vector.subtract(point, eye)
	local len = vector.length(to)
	if len < 0.1 then
		return true
	end
	return vector.dot(player:get_look_dir(), vector.divide(to, len)) > 0.9
end

local function wears_pumpkin(player)
	local inv = player:get_inventory()
	local stack = inv and inv:get_stack("armor", 2)
	return stack ~= nil and stack:get_name() == "mcl_farming:pumpkin_face"
end

-- It stands and stares. Whoever meets its eyes (without a carved pumpkin
-- on) provokes it: it shrieks, teleports in front of them and strikes.
local stare_down = {
	name = "stare_down",
	cooldown = 14,
	range = {0, 30},
	weight = 2,
	max_time = 4,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_enderman_random", pos, 2, 0.3, 64)
		for _, player in ipairs(hb.players_near(pos, 40)) do
			hb.actionbar(player, S("Don't look at it!"), "light_purple")
			hb.hint(player, "enderman_pumpkin", S("A carved pumpkin on your head lets you meet its eyes safely."))
		end
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		local eye = vector.offset(pos, 0, self.collisionbox[5] * 0.9, 0)
		local d = a.data
		d.fx = (d.fx or 0) - dtime
		if d.fx <= 0 then
			d.fx = 0.15
			hb.burst(eye, {texture = portal_tex(), amount = 4, radius = 0.6, speed = 1, size = 2, glow = 10, gravity = 0})
		end
		if not d.victim then
			d.tick = (d.tick or 0.3) - dtime
			if d.tick <= 0 then
				d.tick = 0.2
				for _, player in ipairs(hb.fighters_near(pos, 30)) do
					if not hb.untouchable(player) and not wears_pumpkin(player) and looking_at(player, eye)
						and core.line_of_sight(eye, vector.offset(player:get_pos(), 0, 1.5, 0)) then
						d.victim = player
						d.t0 = a.t
						hb.sound("mobs_mc_enderman_random", pos, 2.5, 1.3, 64)
						local ppos = player:get_pos()
						local spot = find_stand(vector.add(ppos, vector.multiply(hb.hdir(ppos, pos), self._hb_half + 1.5)))
						if spot then
							teleport(self, spot)
						end
						break
					end
				end
			end
			return a.t > 2.4
		end
		local victim = d.victim
		if not victim:is_valid() then
			return true
		end
		local vpos = victim:get_pos()
		local here = self.object:get_pos()
		hb.face(self, vpos)
		if a.t - d.t0 > 0.35 and not d.hit then
			d.hit = true
			self:set_animation("attack")
			if hb.edge_dist(self, here, vpos) < (self._hb_spec.reach or 2) + 1.5 then
				hb.hurt(victim, 9, self.object)
				hb.knockback(victim, here, 9, 5)
			end
		end
		return a.t - d.t0 > 0.8
	end,
}

local mites = {
	name = "mites",
	cooldown = 16,
	range = {0, 30},
	phase = 2,
	weight = 2,
	start = function(self, a, target, pos)
		hb.hold(self)
		hb.sound("mobs_mc_endermite_random", pos, 2, 0.5, 32)
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		if a.t > 0.5 and not a.data.done then
			a.data.done = true
			hb.summon(self, MITE, 4, 6)
		end
		return a.t > 0.9
	end,
}

local function soak(self, label)
	local rt = hb.rt(self)
	if (rt.wet_cd or 0) > 0 or hb.stunned(self) then
		return
	end
	rt.wet_cd = 8
	core.after(0, function()
		if self.object:is_valid() and self._hb_state == "fight" then
			hb.stun(self, label == "splash" and 4 or 3,
				label == "splash" and S("Drenched! Gogglestare staggers!") or S("Soaked! Gogglestare shudders!"))
		end
	end)
end

hb.register_boss("enderman", {
	animal = "mobs_mc:enderman",
	hostile = true,
	water_sensitive = true,
	title = S("Gogglestare the Lanky"),
	short = S("Gogglestare"),
	subtitle = S("Don't meet its eyes."),
	hint = S("It slips away from your attacks... water hurts Gogglestare!"),
	bar_color = "dark_purple",
	egg_colors = {"#252525", "#d040ff"},
	scale = 2.0,
	hp = 300,
	damage = 10,
	reach = 2.4,
	speed = 6,
	speed_enraged = 7,
	melee_interval = 1.1,
	armor = 0.5,
	stun_multiplier = 2.5,
	pitch = 0.5,
	roar = "mobs_mc_enderman_random",
	roar_pitch = 0.3,
	awaken_particle = TELEPORT,
	abilities = {blink_strike, block_hurl, stare_down, mites},
	on_melee = function(self)
		self:set_animation("attack")
	end,
	damage_multiplier = function(self, reason)
		if reason.type == "environment" then
			return 4
		end
		if hb.is_projectile(reason) and not hb.stunned(self) then
			local rt = hb.rt(self)
			if (rt.dodge_cd or 0) <= 0 then
				rt.dodge_cd = 0.5
				core.after(0, function()
					if self.object:is_valid() and self._hb_state == "fight" then
						blink_away(self, rt.target)
					end
				end)
			end
			local p = hb.reason_player(reason)
			if p then
				hb.hint(p, "enderman_arrow", S("It teleports away from your arrows... try water!"))
			end
			return 0
		end
	end,
	on_punch = function(self, hitter, caps)
		local groups = caps.damage_groups or {}
		if groups.water_vulnerable then
			soak(self, "splash")
			hb.hurt(self.object, 6, nil, "environment")
		end
	end,
	on_step = function(self, rt, pos, dtime)
		rt.wet_cd = math.max(0, (rt.wet_cd or 0) - dtime)
		rt.dodge_cd = math.max(0, (rt.dodge_cd or 0) - dtime)
		local feet = core.get_node(vector.offset(pos, 0, 0.3, 0))
		if core.get_item_group(feet.name, "water") > 0 then
			if not rt.in_water then
				rt.in_water = true
				soak(self, "water")
			end
		else
			rt.in_water = false
		end
		return false
	end,
	loot = {
		{"mcl_throwing:ender_pearl", 4, 8},
		{"mcl_end:chorus_fruit", 2, 5},
	},
	rewards = function()
		return {M .. "lanky_pearl", M .. "ender_mitt"}
	end,
	xp = 140,
})
