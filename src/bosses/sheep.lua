-- Bramblewool the Unshorn (sheep).
-- Fights: ram charges with huge knockback, wool blocks hurled in arcs that
-- pile up where they land, and grazing to regrow its coat. Enraged, it
-- flashes through every colour and hurls more wool.
-- Weakness: four layers of wool swallow 85% of every blow. Shear it
-- (use shears on it up close) to strip a layer; fire burns layers away
-- too. Shorn bare it takes 150% damage, until the wool grows back.

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"

local MAX_WOOL = 4
local REGROW = 14

-- Every dye that has a matching wool block.
local DYES = {}
for dye in pairs(mcl_dyes.colors) do
	if core.registered_items["mcl_wool:" .. dye] then
		DYES[#DYES + 1] = dye
	end
end
table.sort(DYES)

local function wool_item(self)
	local d = self.color and mcl_dyes.unicolor_to_dye(self.color)
	local item = d and ("mcl_wool:" .. d:gsub("^mcl_dyes:", "")) or "mcl_wool:white"
	if not core.registered_items[item] then
		item = "mcl_wool:white"
	end
	return item
end

local function random_wool()
	local item = "mcl_wool:" .. DYES[math.random(#DYES)]
	return core.registered_items[item] and item or "mcl_wool:white"
end

-- Fur texture fades with each layer sheared; bare shows only the body.
local function update_coat(self)
	local base = self._hb_textures or self.base_texture
	if not base then
		return
	end
	local tex = table.copy(base)
	local wool = self._hb_wool or MAX_WOOL
	if self._hb_rainbow then
		tex[1] = "mobs_mc_sheep_fur.png^[colorize:" .. self._hb_rainbow .. ":200"
	end
	if wool <= 0 then
		tex[1] = "blank.png"
	elseif wool < MAX_WOOL then
		tex[1] = "(" .. tex[1] .. ")^[opacity:" .. (80 + math.floor(175 * wool / MAX_WOOL))
	end
	self.base_texture = tex
	self:set_textures(tex)
end

local function lose_wool(self, n, who)
	local before = self._hb_wool
	self._hb_wool = math.max(0, before - n)
	self._hb_regrow = REGROW
	if self._hb_wool == before then
		return
	end
	local pos = self.object:get_pos()
	hb.burst(vector.offset(pos, 0, self.collisionbox[5] * 0.6, 0), {
		texture = "mcla_hidden_bosses_wool_tuft.png", amount = 30,
		radius = self._hb_half, speed = 5, up = 5, size = 3,
	})
	hb.fling_items(pos, {ItemStack(wool_item(self) .. " " .. math.random(2, 3) * (before - self._hb_wool))})
	update_coat(self)
	self:mob_sound("damage")
	local msg = self._hb_wool == 0 and S("Bramblewool is shorn bare! Strike now!")
		or S("Sheared! @1 of @2 wool layers left.", self._hb_wool, MAX_WOOL)
	for _, player in ipairs(hb.players_near(pos, 40)) do
		hb.actionbar(player, msg, self._hb_wool == 0 and "green" or "yellow")
	end
	if who and who:is_player() and hb.rt(self).ability and hb.rt(self).ability.def.name == "graze" then
		hb.end_ability(self, true)
	end
end

local function grow_wool(self, n)
	if self._hb_wool >= MAX_WOOL then
		return
	end
	self._hb_wool = math.min(MAX_WOOL, self._hb_wool + n)
	update_coat(self)
	local pos = self.object:get_pos()
	hb.burst(vector.offset(pos, 0, self.collisionbox[5] * 0.6, 0), {
		texture = "mcla_hidden_bosses_wool_tuft.png", amount = 12,
		radius = self._hb_half, speed = 1, up = 1, size = 2, gravity = 0,
	})
end

hb.register_projectile("wool_block", {
	visual = "wielditem",
	textures = {"mcl_wool:white"},
	visual_size = {x = 0.45, y = 0.45},
	gravity = 20,
	lifetime = 6,
	spin = 6,
	on_hit_object = function(self, obj, pos)
		hb.hurt(obj, 5, self.owner)
		hb.knockback(obj, pos, 7, 4)
		hb.sound("mobs_sheep", pos, 0.5, 0.6, 16)
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		local above = vector.offset(npos, 0, 1, 0)
		local anode = core.get_node(above)
		local adef = core.registered_nodes[anode.name]
		if hb.settings.griefing and adef and adef.buildable_to and not core.is_protected(above, "") then
			core.set_node(above, {name = self.data.item or "mcl_wool:white"})
		end
		hb.burst(hit, {texture = "mcla_hidden_bosses_wool_tuft.png", amount = 10, radius = 0.4, speed = 2, size = 2})
		return true
	end,
})

local function shears_in_hand(player)
	local stack = player:get_wielded_item()
	return core.get_item_group(stack:get_name(), "shears") > 0, stack
end

local ram = {
	name = "ram",
	cooldown = 6,
	range = {4, 24},
	weight = 3,
	start = function(self, a, target, pos)
		a.data.dir = hb.hdir(pos, target:get_pos())
		hb.hold(self)
		hb.sound("mobs_sheep", pos, 1.5, 0.35, 48)
	end,
	step = function(self, a, dtime, pos, target)
		local d = a.data
		if a.t < 0.7 then
			hb.hold(self)
			if target and target:is_valid() then
				d.dir = hb.hdir(pos, target:get_pos())
			end
			self:set_yaw(hb.dir_to_yaw(d.dir))
			return false
		end
		d.charge_start = d.charge_start or a.t
		local res = hb.charge_step(self, a, dtime, pos, target, {
			speed = 18, turn = 0.3, damage = 10, kb = 22, up = 8,
		})
		return res == "wall" or a.t - d.charge_start > 1.4
	end,
}

local barrage = {
	name = "wool_barrage",
	cooldown = 8,
	range = {6, 32},
	weight = 3,
	start = function(self, a)
		hb.hold(self)
		a.data.left = self._hb_phase >= 2 and 5 or 3
		a.data.next = 0.35
	end,
	step = function(self, a, dtime, pos, target)
		hb.hold(self)
		if not target or not target:is_valid() then
			return true
		end
		local tpos = target:get_pos()
		hb.face(self, tpos)
		if a.t >= a.data.next and a.data.left > 0 then
			a.data.left = a.data.left - 1
			a.data.next = a.t + 0.3
			local spot = vector.offset(tpos, (math.random() - 0.5) * 3, 0.5, (math.random() - 0.5) * 3)
			local from = vector.offset(pos, 0, self.collisionbox[5] * 0.9, 0)
			local dist = vector.distance(from, spot)
			local item = self._hb_phase >= 2 and random_wool() or wool_item(self)
			local obj = hb.launch("wool_block", from, hb.ballistic(from, spot, 0.5 + dist / 30, 20), self.object, {item = item})
			if obj then
				obj:set_properties({textures = {item}})
			end
			hb.sound("mobs_sheep", pos, 0.7, 0.5, 32)
		end
		return a.data.left <= 0 and a.t > a.data.next
	end,
}

local graze = {
	name = "graze",
	cooldown = 14,
	range = {0, 64},
	weight = 4,
	can_use = function(self, target, dist, pos)
		if self._hb_wool >= MAX_WOOL or dist < 5 then
			return false
		end
		local below = core.get_node(vector.offset(pos, 0, -0.5, 0)).name
		return core.get_item_group(below, "grass_block") > 0 or below == "mcl_core:dirt_with_grass"
	end,
	start = function(self, a, target, pos)
		hb.hold(self)
		self:set_animation("eat")
		hb.sound("mobs_mc_animal_eat_generic", pos, 1.5, 0.5, 32)
	end,
	step = function(self, a, dtime, pos)
		hb.hold(self)
		if a.t > 2.2 then
			local below = vector.round(vector.offset(pos, 0, -0.5, 0))
			if hb.settings.griefing and not core.is_protected(below, "") then
				core.set_node(below, {name = "mcl_core:dirt"})
			end
			grow_wool(self, 2)
			return true
		end
		return false
	end,
	finish = function(self)
		self:set_animation("stand")
	end,
}

hb.register_boss("sheep", {
	animal = "mobs_mc:sheep",
	title = S("Bramblewool the Unshorn"),
	short = S("Bramblewool"),
	subtitle = S("Four coats of wool. One bad temper."),
	hint = S("Its wool swallows your blows... shear it off!"),
	bar_color = "yellow",
	egg_colors = {"#e7e7e7", "#ffb5b5"},
	scale = 3.0,
	hp = 260,
	damage = 8,
	reach = 1.8,
	speed = 4.6,
	speed_enraged = 5.6,
	melee_interval = 1.3,
	melee_knockback = 12,
	armor = 0.15,
	stun_multiplier = 1.5,
	pitch = 0.5,
	roar = "mobs_sheep",
	roar_pitch = 0.3,
	awaken_particle = "mcla_hidden_bosses_wool_tuft.png",
	abilities = {ram, barrage, graze},
	damage_multiplier = function(self)
		return self._hb_wool > 0 and 0.15 or 1.5
	end,
	on_rightclick = function(self, clicker)
		if not clicker:is_player() or self._hb_wool <= 0 then
			return
		end
		local ok, stack = shears_in_hand(clicker)
		if not ok then
			hb.hint(clicker, "sheep_hand", S("You'll need shears for that wool."))
			return
		end
		local pos = self.object:get_pos()
		if hb.edge_dist(self, pos, clicker:get_pos()) > 3.5 then
			return
		end
		local rt = hb.rt(self)
		rt.shear_cd = rt.shear_cd or {}
		local name = clicker:get_player_name()
		local t = core.get_us_time()
		if (rt.shear_cd[name] or 0) > t then
			return
		end
		rt.shear_cd[name] = t + 600000
		hb.sound("mcl_tools_shears_cut", pos, 1, 0.8, 16)
		lose_wool(self, 1, clicker)
		if not core.is_creative_enabled(name) then
			stack:add_wear(math.floor(65535 / 238) * 4)
			clicker:set_wielded_item(stack)
		end
	end,
	on_step = function(self, rt, pos, dtime)
		-- Regrowth, and fire burning the coat away.
		if self._hb_wool < MAX_WOOL then
			self._hb_regrow = (self._hb_regrow or REGROW) - dtime * (self._hb_phase >= 2 and 1.6 or 1)
			if self._hb_regrow <= 0 then
				self._hb_regrow = REGROW
				grow_wool(self, 1)
			end
		end
		if mcl_burning.is_burning(self.object) and self._hb_wool > 0 then
			rt.burn_t = (rt.burn_t or 0) + dtime
			if rt.burn_t > 2 then
				rt.burn_t = 0
				lose_wool(self, 1)
			end
		end
		if self._hb_phase >= 2 then
			rt.rainbow_t = (rt.rainbow_t or 0) - dtime
			if rt.rainbow_t <= 0 then
				rt.rainbow_t = 1.2
				local d = DYES[math.random(#DYES)]
				local color = mcl_dyes.colors[d] and mcl_dyes.colors[d].rgb or "#ffffff"
				self._hb_rainbow = color
				update_coat(self)
			end
		end
	end,
	on_activate = function(self)
		self._hb_wool = self._hb_wool or MAX_WOOL
		self._hb_regrow = self._hb_regrow or REGROW
		update_coat(self)
	end,
	loot = {
		{"mcl_mobitems:cooked_mutton", 6, 10},
	},
	rewards = function(self)
		local out = {M .. "golden_fleece", M .. "ramhorn_maul", wool_item(self) .. " 16"}
		for _ = 1, 4 do
			out[#out + 1] = random_wool() .. " 4"
		end
		return out
	end,
	xp = 130,
})
