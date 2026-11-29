-- Rewards. Each boss drops one "power" item and one "helper" item.
-- The bosses added later keep theirs in src/rewards/<boss>.lua.
--   Cow:       Bellowmoo's Horn (party buff)     Everflowing Milk Bucket
--   Mooshroom: Spore Bomb (poison cloud)         Mumblecap Stew
--   Sheep:     Ramhorn Maul (heavy weapon, dash) Golden Fleece (no fall damage)
--   Pig:       Golden Truffle (battle food)      Truffle Snout (ore sense)
--   Chicken:   Thunder Egg (explosive)           Squallbeak's Wing (double jump, glide)
--   Rabbit:    Dunderthump's Claw (3x3 shovel)  Dunderthump's Hind Foot (jump)
--   Horse:     Stormcaller Horseshoe (lightning) Windswept Mane (speed)
--   Llama:     Spitfire Gourd (spit launcher)    Gobsnoot's Saddlebag (storage)

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local C = core.colorize

local function tex(name)
	return hb.modname .. "_" .. name .. ".png"
end

local function tt(text)
	return C("#55ff55", text)
end

local function now()
	return core.get_gametime() or 0
end

------------------------------------------------------------------------
-- Recharging items: the wear bar shows the time left.
------------------------------------------------------------------------

local rechargeable = {}

local function ready(stack)
	return stack:get_meta():get_int("hb_ready") <= now()
end

local function start_recharge(stack, seconds)
	local meta = stack:get_meta()
	meta:set_int("hb_ready", now() + seconds)
	meta:set_int("hb_total", seconds)
	stack:set_wear(65534)
	return stack
end

local function recharge_wear(stack)
	local meta = stack:get_meta()
	local left = meta:get_int("hb_ready") - now()
	if left <= 0 then
		return 0
	end
	local total = math.max(1, meta:get_int("hb_total"))
	return math.max(1, math.min(65534, math.floor(65534 * left / total)))
end

local function refresh_charges(player)
	local inv = player:get_inventory()
	for _, list in ipairs({"main", "offhand"}) do
		local size = inv:get_size(list)
		for i = 1, size do
			local stack = inv:get_stack(list, i)
			if rechargeable[stack:get_name()] then
				local wear = recharge_wear(stack)
				if stack:get_wear() ~= wear then
					stack:set_wear(wear)
					inv:set_stack(list, i, stack)
				end
			end
		end
	end
end

local function cooling_down(user, stack)
	if ready(stack) then
		return false
	end
	local left = stack:get_meta():get_int("hb_ready") - now()
	hb.actionbar(user, S("Recharging... (@1 s)", left), "gray")
	return true
end

------------------------------------------------------------------------
-- Carried items: work while in the inventory or offhand.
------------------------------------------------------------------------

function hb.carries(player, itemname)
	local inv = player:get_inventory()
	return inv:contains_item("main", itemname) or inv:contains_item("offhand", itemname)
end

-- Rewards each player carried at the last scan (every 0.5 s). Hooks that
-- run often (mob targeting) read this instead of the inventory.
local carrying = {}

local function scan_carried(player)
	local set = {}
	local inv = player:get_inventory()
	for _, list in ipairs({"main", "offhand"}) do
		for _, stack in ipairs(inv:get_list(list) or {}) do
			local name = stack:get_name()
			if name ~= "" and core.get_item_group(name, "hb_reward") > 0 then
				set[name] = true
			end
		end
	end
	carrying[player:get_player_name()] = set
end

function hb.carrying(player, itemname)
	local set = carrying[player:get_player_name()]
	return set ~= nil and set[itemname] == true
end

core.register_on_leaveplayer(function(player)
	carrying[player:get_player_name()] = nil
end)

-- Weapons with an effect on hit: fn(player, target, damage) runs after
-- the player's melee blow lands on a mob or another player.
local weapon_hits = {}

function hb.on_weapon_hit(itemname, fn)
	weapon_hits[itemname] = fn
end

local in_bonus = false

local function weapon_hit(player, target, damage)
	if in_bonus then
		return
	end
	local fn = weapon_hits[player:get_wielded_item():get_name()]
	if fn and target:is_valid() then
		fn(player, target, damage)
	end
end

-- Extra damage from a weapon's own effect, credited to the player as a
-- melee blow (without setting off the weapon's effect again).
function hb.bonus_hit(player, target, amount)
	if not target:is_valid() or amount <= 0 then
		return
	end
	local reason = {type = "player", direct = player, source = player}
	mcl_damage.finish_reason(reason)
	in_bonus = true
	local ok, err = pcall(mcl_util.deal_damage, target, amount, reason)
	in_bonus = false
	if not ok then
		core.log("warning", "[" .. hb.modname .. "] bonus hit failed: " .. tostring(err))
	end
end

-- Health before the blow that just landed (`damage` already taken).
function hb.hp_before(target, damage)
	return (mcl_util.get_hp(target) or 0) + (damage or 0)
end

function hb.max_hp(target)
	local ent = target:get_luaentity()
	if ent and ent.is_mob and ent.hp_max then
		return ent.hp_max
	end
	return target:get_properties().hp_max or 20
end

mcl_damage.register_on_damage(function(obj, damage, reason)
	local p = reason and reason.direct
	if reason.type == "player" and p and p:is_player() and reason.source == p and obj ~= p then
		weapon_hit(p, obj, damage)
	end
end)

mcl_damage.register_on_death(function(obj, reason)
	local p = reason and reason.direct
	if reason and reason.type == "player" and p and p:is_player() and reason.source == p
		and obj ~= p and not obj:is_player() then
		weapon_hit(p, obj, 0)
	end
end)

core.register_on_punchplayer(function(target, hitter, _, _, _, damage)
	if hitter and hitter:is_player() and hitter ~= target and (damage or 0) > 0 then
		weapon_hit(hitter, target, damage)
	end
end)

local carried_physics = {
	-- item -> {attribute = factor}
	[M .. "hind_foot"] = {jump = 1.4, speed = 1.08},
	[M .. "windswept_mane"] = {speed = 1.25},
}

local function update_carried_physics(player)
	for item, factors in pairs(carried_physics) do
		local has = hb.carries(player, item)
		for attr, factor in pairs(factors) do
			local id = item .. ":" .. attr
			if has then
				playerphysics.add_physics_factor(player, attr, id, factor)
			else
				playerphysics.remove_physics_factor(player, attr, id)
			end
		end
	end
end

-- Squallbeak's Wing: one flap in mid-air, then hold jump to glide.
local wing_state = {}

local function wing_step(player, dtime)
	local name = player:get_player_name()
	local st = wing_state[name]
	if not st then
		st = {flaps = 1, was_jump = true}
		wing_state[name] = st
	end
	local ctrl = player:get_player_control()
	local grounded = hb.on_ground(player)
	local attached = player:get_attach() ~= nil
	if grounded or attached then
		st.flaps = 1
		st.air = 0
	else
		st.air = (st.air or 0) + dtime
	end
	local vel = player:get_velocity()
	if not grounded and not attached and ctrl.jump and not st.was_jump
		and st.flaps > 0 and st.air > 0.15 then
		st.flaps = st.flaps - 1
		player:add_velocity(vector.new(0, 8.5 - vel.y, 0))
		hb.sound("mobs_mc_chicken_hurt", player, 0.4, 0.7, 12)
		hb.burst(player:get_pos(), {
			texture = tex("feather"), amount = 8, radius = 0.4,
			speed = 2, up = 1, size = 1.5, life = 1, gravity = -2,
		})
	elseif not grounded and not attached and ctrl.jump and vel.y < -2.5 then
		player:add_velocity(vector.new(0, -2.5 - vel.y, 0))
		st.gliding = true
	end
	st.was_jump = ctrl.jump
end

local timer = 0
core.register_globalstep(function(dtime)
	for _, player in ipairs(core.get_connected_players()) do
		if hb.carries(player, M .. "cluckening_wing") then
			wing_step(player, dtime)
		end
	end
	timer = timer + dtime
	if timer < 0.5 then
		return
	end
	timer = 0
	for _, player in ipairs(core.get_connected_players()) do
		scan_carried(player)
		update_carried_physics(player)
		refresh_charges(player)
	end
end)

core.register_on_leaveplayer(function(player)
	wing_state[player:get_player_name()] = nil
end)

-- Golden Fleece: no fall damage. The wing halves it.
mcl_damage.register_modifier(function(obj, damage, reason)
	if reason.type ~= "fall" or not obj:is_player() then
		return damage
	end
	if hb.carries(obj, M .. "golden_fleece") then
		hb.burst(obj:get_pos(), {
			texture = tex("wool_tuft") .. "^[multiply:#ffd84a", amount = 10,
			radius = 0.5, speed = 2, up = 2, size = 2, life = 0.8,
		})
		return 0
	end
	if hb.carries(obj, M .. "cluckening_wing") then
		return damage * 0.5
	end
	return damage
end, 100)

------------------------------------------------------------------------
-- Spore clouds (Spore Bomb, Dame Mumblecap).
------------------------------------------------------------------------

-- Lingering cloud at `pos`; `apply(obj)` runs every 0.5 s for each living
-- thing inside except `owner`.
function hb.cloud(pos, radius, duration, texture, owner, apply, mobs_too)
	core.add_particlespawner({
		amount = math.floor(radius * radius * duration * 6),
		time = duration,
		pos = {min = vector.offset(pos, -radius, 0, -radius), max = vector.offset(pos, radius, radius * 0.6, radius)},
		vel = {min = vector.new(-0.3, 0.1, -0.3), max = vector.new(0.3, 0.6, 0.3)},
		exptime = {min = 1, max = 2},
		size = {min = 3, max = 6},
		texture = texture,
		glow = 3,
	})
	local ticks = math.floor(duration / 0.5)
	local function tick(n)
		for _, obj in ipairs(hb.victims_near(pos, radius, owner, mobs_too)) do
			apply(obj)
		end
		if n > 1 then
			core.after(0.5, tick, n - 1)
		end
	end
	tick(ticks)
end

------------------------------------------------------------------------
-- Cow: Bellowmoo's Horn, Everflowing Milk Bucket.
------------------------------------------------------------------------

local function blow_horn(itemstack, user)
	if not user or not user:is_player() or cooling_down(user, itemstack) then
		return itemstack
	end
	local pos = user:get_pos()
	hb.sound("mesecons_noteblock_didgeridoo", pos, 2, 0.5, 48)
	hb.sound("mobs_mc_cow", pos, 1.5, 0.4, 48)
	hb.ring(pos, 6, "mcl_particles_note.png", {size = 3, up = 2})
	for _, player in ipairs(hb.players_near(pos, 16)) do
		hb.effect(player, "strength", 2, 30)
		hb.effect(player, "resistance", 1, 30)
		hb.actionbar(player, S("Bellowmoo's Horn fills you with strength!"), "gold")
	end
	if not core.is_creative_enabled(user:get_player_name()) then
		start_recharge(itemstack, 120)
	end
	return itemstack
end

core.register_tool(M .. "behemoth_horn", {
	description = S("Bellowmoo's Horn") .. "\n"
		.. tt(S("Use: Strength II and Resistance for you and allies within 16 nodes (30 s)")) .. "\n"
		.. C("#aaaaaa", S("Recharges in 2 minutes")),
	_doc_items_longdesc = S("Bellowmoo's great curled horn. One blast and everyone nearby feels ready for battle."),
	inventory_image = tex("behemoth_horn"),
	wield_image = tex("behemoth_horn"),
	stack_max = 1,
	groups = {tool = 1, hb_reward = 1},
	on_use = blow_horn,
	on_secondary_use = blow_horn,
	on_place = function(itemstack, user, pointed)
		local rc = mcl_util.call_on_rightclick(itemstack, user, pointed)
		return rc or blow_horn(itemstack, user)
	end,
})
rechargeable[M .. "behemoth_horn"] = true

core.register_craftitem(M .. "everflowing_milk", {
	description = S("Everflowing Milk Bucket") .. "\n" .. tt(S("Removes all status effects; never runs dry")),
	_doc_items_longdesc = S("A bucket of Bellowmoo's milk, so thick and rich you never seem to reach the bottom."),
	_doc_items_usagehelp = S("Use the placement key to drink."),
	inventory_image = "mcl_mobitems_bucket_milk.png^" .. tex("sparkle"),
	wield_image = "mcl_mobitems_bucket_milk.png",
	_mcl_eat_effect = function(_, player)
		mcl_potions._reset_effects(player)
	end,
	_mcl_eat_replace_with = M .. "everflowing_milk",
	stack_max = 1,
	groups = {food = 3, eatable = 0, can_eat_when_full = 1, hb_reward = 1},
})

------------------------------------------------------------------------
-- Mooshroom: Spore Bomb, Mumblecap Stew.
------------------------------------------------------------------------

local function spore_burst(pos, owner)
	hb.sound("mcl_potions_breaking_glass", pos, 1, 0.7, 24)
	hb.burst(pos, {texture = tex("spore"), amount = 40, radius = 0.5, speed = 4, up = 3, size = 3, glow = 5})
	hb.cloud(pos, 3.5, 5, tex("spore"), owner, function(obj)
		hb.effect(obj, "poison", 2, 3)
		hb.effect(obj, "slowness", 2, 2)
		local ent = obj:get_luaentity()
		if ent and ent.is_mob then
			hb.hurt(obj, 1.5, owner, "magic")
		end
	end, true)
end

hb.register_projectile("spore_bomb", {
	visual = "sprite",
	textures = {tex("spore_bomb")},
	visual_size = {x = 0.4, y = 0.4},
	gravity = 18,
	lifetime = 6,
	on_hit_object = function(self, obj, pos)
		spore_burst(pos, self.owner)
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		spore_burst(hit, self.owner)
		return true
	end,
})

local function throw(kind, speed)
	return function(itemstack, user)
		if not user or not user:is_player() then
			return itemstack
		end
		local eye = vector.offset(user:get_pos(), 0, user:get_properties().eye_height or 1.5, 0)
		local dir = user:get_look_dir()
		hb.launch(kind, vector.add(eye, vector.multiply(dir, 0.6)),
			vector.add(vector.multiply(dir, speed), vector.new(0, 2, 0)), user)
		hb.sound("mcl_bows_bow_shoot", eye, 0.4, 1.4, 16)
		if not core.is_creative_enabled(user:get_player_name()) then
			itemstack:take_item()
		end
		return itemstack
	end
end

core.register_craftitem(M .. "spore_bomb", {
	description = S("Spore Bomb") .. "\n" .. tt(S("Throw: bursts into a choking cloud of spores")),
	_doc_items_longdesc = S("A ripe sporecap from Dame Mumblecap. It bursts on impact, poisoning and slowing everything in the cloud except you."),
	inventory_image = tex("spore_bomb"),
	stack_max = 16,
	groups = {hb_reward = 1},
	on_use = throw("spore_bomb", 20),
	on_secondary_use = throw("spore_bomb", 20),
	on_place = function(itemstack, user, pointed)
		local rc = mcl_util.call_on_rightclick(itemstack, user, pointed)
		return rc or throw("spore_bomb", 20)(itemstack, user)
	end,
})

core.register_craftitem(M .. "sporemother_stew", {
	description = S("Mumblecap Stew") .. "\n"
		.. tt(S("Regeneration II (30 s), Night Vision (3 min), cures poison")),
	_doc_items_longdesc = S("A thick stew of Dame Mumblecap's glowing caps, simmered all day."),
	inventory_image = tex("sporemother_stew"),
	stack_max = 8,
	_mcl_saturation = 12,
	_mcl_eat_replace_with = "mcl_core:bowl",
	_mcl_eat_effect = function(_, player)
		mcl_potions.clear_effect(player, "poison")
		mcl_potions.clear_effect(player, "withering")
		mcl_potions.clear_effect(player, "hunger")
		hb.effect(player, "regeneration", 2, 30)
		hb.effect(player, "night_vision", 1, 180)
	end,
	groups = {food = 2, eatable = 10, can_eat_when_full = 1, hb_reward = 1},
})

------------------------------------------------------------------------
-- Sheep: Ramhorn Maul, Golden Fleece.
------------------------------------------------------------------------

local dashing = {}

local function ram_dash(itemstack, user)
	if not user or not user:is_player() or cooling_down(user, itemstack) then
		return itemstack
	end
	local name = user:get_player_name()
	local dir = user:get_look_dir()
	dir = vector.normalize(vector.new(dir.x, 0, dir.z))
	user:add_velocity(vector.new(dir.x * 16, 3, dir.z * 16))
	hb.sound("mobs_sheep", user, 1, 0.5, 24)
	dashing[name] = {t = 0.6, hit = {}, dir = dir}
	if not core.is_creative_enabled(name) then
		start_recharge(itemstack, 6)
	end
	return itemstack
end

core.register_globalstep(function(dtime)
	for name, d in pairs(dashing) do
		local player = core.get_player_by_name(name)
		d.t = d.t - dtime
		if not player or d.t <= 0 then
			dashing[name] = nil
		else
			local pos = player:get_pos()
			hb.burst(pos, {texture = tex("wool_tuft"), amount = 2, radius = 0.3, speed = 1, size = 1.5, life = 0.5})
			for _, obj in ipairs(hb.victims_near(vector.offset(pos, 0, 1, 0), 2.2, player, true)) do
				if not d.hit[obj] then
					d.hit[obj] = true
					hb.hurt(obj, 8, player, "player")
					hb.knockback(obj, pos, 14, 6)
					hb.sound("default_punch", pos, 1, 0.6, 16)
				end
			end
		end
	end
end)

core.register_tool(M .. "ramhorn_maul", {
	description = S("Ramhorn Maul") .. "\n"
		.. tt(S("Use: ram dash, bowling over everything in your way")) .. "\n"
		.. C("#aaaaaa", S("Dash recharges in 6 seconds")),
	_doc_items_longdesc = S("A war maul capped with Bramblewool's curled horns. Hits like a charging ram."),
	inventory_image = tex("ramhorn_maul"),
	wield_image = tex("ramhorn_maul"),
	wield_scale = mcl_vars.tool_wield_scale,
	stack_max = 1,
	groups = {weapon = 1, tool = 1, hb_reward = 1},
	tool_capabilities = {
		full_punch_interval = 1.3,
		max_drop_level = 5,
		damage_groups = {fleshy = 11, knockback = 5},
		punch_attack_uses = 0,
	},
	_mcl_toollike_wield = true,
	on_secondary_use = ram_dash,
	on_place = function(itemstack, user, pointed)
		local rc = mcl_util.call_on_rightclick(itemstack, user, pointed)
		return rc or ram_dash(itemstack, user)
	end,
})
rechargeable[M .. "ramhorn_maul"] = true

core.register_craftitem(M .. "golden_fleece", {
	description = S("Golden Fleece") .. "\n" .. tt(S("While carried: you take no fall damage")),
	_doc_items_longdesc = S("The springy golden heart of Bramblewool's coat. Whoever carries it lands soft as a sheep on a haystack."),
	inventory_image = tex("golden_fleece"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

------------------------------------------------------------------------
-- Pig: Golden Truffle, Truffle Snout.
------------------------------------------------------------------------

core.register_craftitem(M .. "golden_truffle", {
	description = S("Golden Truffle") .. "\n"
		.. tt(S("Strength II (90 s), Absorption II (2 min), Regeneration (10 s)")),
	_doc_items_longdesc = S("Grubgulp's private stash. One bite and you feel ready to fight a giant."),
	inventory_image = tex("golden_truffle"),
	stack_max = 16,
	_mcl_saturation = 16,
	_mcl_eat_effect = function(_, player)
		hb.effect(player, "strength", 2, 90)
		hb.effect(player, "absorption", 2, 120)
		hb.effect(player, "regeneration", 1, 10)
	end,
	groups = {food = 2, eatable = 10, can_eat_when_full = 1, hb_reward = 1},
})

local ore_colors = {
	{"coal", "#222222"}, {"iron", "#d8af93"}, {"copper", "#e0763c"}, {"gold", "#ffd700"},
	{"redstone", "#ff2020"}, {"lapis", "#2050ff"}, {"diamond", "#40f0ff"}, {"emerald", "#20e060"},
	{"quartz", "#f0f0f0"}, {"debris", "#8b5a3c"},
}
local ore_nodes, ore_color = {}, {}

core.register_on_mods_loaded(function()
	for name, def in pairs(core.registered_nodes) do
		if name:find("_with_") or name:find("ancient_debris") or name:find("_ore$") then
			for _, oc in ipairs(ore_colors) do
				if name:find(oc[1]) and not (def.groups or {}).not_in_creative_inventory then
					ore_nodes[#ore_nodes + 1] = name
					ore_color[name] = oc[2]
					break
				end
			end
		end
	end
end)

local function sniff(itemstack, user)
	if not user or not user:is_player() or cooling_down(user, itemstack) then
		return itemstack
	end
	local pos = vector.round(user:get_pos())
	local r = 12
	local found = core.find_nodes_in_area(vector.offset(pos, -r, -r, -r), vector.offset(pos, r, r, r), ore_nodes)
	table.sort(found, function(a, b) return vector.distance(a, pos) < vector.distance(b, pos) end)
	local name = user:get_player_name()
	for i = 1, math.min(#found, 80) do
		local p = found[i]
		local color = ore_color[core.get_node(p).name] or "#ffffff"
		core.add_particlespawner({
			amount = 10, time = 8, playername = name,
			pos = {min = vector.offset(p, -0.3, -0.3, -0.3), max = vector.offset(p, 0.3, 0.3, 0.3)},
			vel = {min = vector.new(0, 0.05, 0), max = vector.new(0, 0.15, 0)},
			exptime = {min = 1.5, max = 2.5},
			size = {min = 2, max = 3},
			texture = tex("sparkle_dot") .. "^[multiply:" .. color,
			glow = 14,
		})
	end
	hb.sound("mobs_pig", pos, 1, 0.8, 8)
	hb.actionbar(user, S("You sniff out @1 ores nearby.", #found), "light_purple")
	if not core.is_creative_enabled(name) then
		start_recharge(itemstack, 20)
	end
	return itemstack
end

core.register_tool(M .. "truffle_snout", {
	description = S("Truffle Snout") .. "\n" .. tt(S("Use: sniff out every ore within 12 nodes")) .. "\n"
		.. C("#aaaaaa", S("Recharges in 20 seconds")),
	_doc_items_longdesc = S("Grubgulp could smell a truffle through solid rock. Now so can you: for a few seconds, ores show through the walls."),
	inventory_image = tex("truffle_snout"),
	stack_max = 1,
	groups = {tool = 1, hb_reward = 1},
	on_use = sniff,
	on_secondary_use = sniff,
	on_place = function(itemstack, user, pointed)
		local rc = mcl_util.call_on_rightclick(itemstack, user, pointed)
		return rc or sniff(itemstack, user)
	end,
})
rechargeable[M .. "truffle_snout"] = true

------------------------------------------------------------------------
-- Chicken: Thunder Egg, Squallbeak's Wing.
------------------------------------------------------------------------

local function thunder_blast(pos, owner)
	hb.sound("tnt_explode", pos, 0.8, 1.3, 32)
	hb.burst(pos, {texture = "mcl_particles_smoke.png", amount = 30, radius = 0.6, speed = 5, size = 4})
	hb.burst(pos, {texture = "mcl_particles_crit.png^[colorize:#ffee55:180", amount = 20, radius = 0.4, speed = 6, size = 2, glow = 12})
	for _, obj in ipairs(hb.victims_near(pos, 3.5, owner, true)) do
		local d = vector.distance(obj:get_pos(), pos)
		hb.hurt(obj, 9 * (1 - d / 4.5), owner, "explosion")
		hb.knockback(obj, pos, 9, 5)
	end
end

hb.register_projectile("thunder_egg", {
	visual = "sprite",
	textures = {tex("thunder_egg")},
	visual_size = {x = 0.35, y = 0.35},
	gravity = 18,
	lifetime = 6,
	on_hit_object = function(self, obj, pos)
		thunder_blast(pos, self.owner)
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		thunder_blast(hit, self.owner)
		return true
	end,
})

core.register_craftitem(M .. "thunder_egg", {
	description = S("Thunder Egg") .. "\n" .. tt(S("Throw: explodes on impact without breaking blocks")),
	_doc_items_longdesc = S("Laid by Henrietta in a temper. Handle with care."),
	inventory_image = tex("thunder_egg"),
	stack_max = 16,
	groups = {hb_reward = 1},
	on_use = throw("thunder_egg", 22),
	on_secondary_use = throw("thunder_egg", 22),
	on_place = function(itemstack, user, pointed)
		local rc = mcl_util.call_on_rightclick(itemstack, user, pointed)
		return rc or throw("thunder_egg", 22)(itemstack, user)
	end,
})

core.register_craftitem(M .. "cluckening_wing", {
	description = S("Squallbeak's Wing") .. "\n"
		.. tt(S("While carried: jump again in mid-air, hold jump to glide")) .. "\n"
		.. tt(S("Halves fall damage")),
	_doc_items_longdesc = S("One of Henrietta Squallbeak's great wings. It still wants to fly."),
	inventory_image = tex("cluckening_wing"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

------------------------------------------------------------------------
-- Rabbit: Dunderthump's Claw, Dunderthump's Hind Foot.
------------------------------------------------------------------------

local claw_digging = {}

core.register_tool(M .. "burrow_claw", {
	description = S("Dunderthump's Claw") .. "\n"
		.. tt(S("Digs dirt, sand and gravel 3x3 (sneak for one block)")),
	_doc_items_longdesc = S("King Dunderthump's digging claw, sharp enough to burrow through anything soft in a heartbeat."),
	inventory_image = tex("burrow_claw"),
	wield_image = tex("burrow_claw"),
	wield_scale = mcl_vars.tool_wield_scale,
	stack_max = 1,
	groups = {tool = 1, shovel = 1, enchantability = 15, hb_reward = 1},
	tool_capabilities = {
		full_punch_interval = 1,
		max_drop_level = 6,
		damage_groups = {fleshy = 6},
		punch_attack_uses = 3000,
	},
	_mcl_toollike_wield = true,
	_mcl_diggroups = {
		shovely = {speed = 14, level = 6, uses = 3000},
	},
	on_place = mcl_tools.tool_place_funcs and mcl_tools.tool_place_funcs.shovel,
})

core.register_on_dignode(function(pos, oldnode, digger)
	if not digger or not digger:is_player() then
		return
	end
	local name = digger:get_player_name()
	if claw_digging[name] then
		return
	end
	local stack = digger:get_wielded_item()
	if stack:get_name() ~= M .. "burrow_claw" or digger:get_player_control().sneak then
		return
	end
	if core.get_item_group(oldnode.name, "shovely") == 0 then
		return
	end
	-- Dig the 3x3 face perpendicular to the main look axis.
	local dir = digger:get_look_dir()
	local ax = math.abs(dir.x) > math.abs(dir.y) and math.abs(dir.x) > math.abs(dir.z) and "x"
		or math.abs(dir.y) > math.abs(dir.z) and "y" or "z"
	claw_digging[name] = true
	for a = -1, 1 do
		for b = -1, 1 do
			if a ~= 0 or b ~= 0 then
				local p
				if ax == "x" then
					p = vector.offset(pos, 0, a, b)
				elseif ax == "y" then
					p = vector.offset(pos, a, 0, b)
				else
					p = vector.offset(pos, a, b, 0)
				end
				local node = core.get_node(p)
				if core.get_item_group(node.name, "shovely") > 0
					and not core.is_protected(p, name) then
					core.dig_node(p, digger)
				end
			end
		end
	end
	claw_digging[name] = nil
end)

core.register_alias(M .. "lucky_foot", M .. "hind_foot")
core.register_craftitem(M .. "hind_foot", {
	description = S("Dunderthump's Hind Foot") .. "\n" .. tt(S("While carried: jump much higher and move a little faster")),
	_doc_items_longdesc = S("King Dunderthump's own hind foot, the springiest in the meadow. (He has three more.)"),
	inventory_image = "mcl_mobitems_rabbit_foot.png^" .. tex("kings_band"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

------------------------------------------------------------------------
-- Horse: Stormcaller Horseshoe, Windswept Mane.
------------------------------------------------------------------------

local function stormcall(itemstack, user)
	if not user or not user:is_player() or cooling_down(user, itemstack) then
		return itemstack
	end
	local eye = vector.offset(user:get_pos(), 0, user:get_properties().eye_height or 1.5, 0)
	local dir = user:get_look_dir()
	local target
	for pointed in core.raycast(eye, vector.add(eye, vector.multiply(dir, 48)), true, false) do
		if pointed.type == "object" and pointed.ref ~= user then
			target = pointed.ref:get_pos()
			break
		elseif pointed.type == "node" then
			target = pointed.above
			break
		end
	end
	if not target then
		hb.actionbar(user, S("Nothing to strike."), "gray")
		return itemstack
	end
	if core.is_protected(target, user:get_player_name()) then
		core.record_protection_violation(target, user:get_player_name())
		return itemstack
	end
	-- 5 from the bolt itself plus 7: 12 in all, and it sets them alight.
	hb.lightning(target, user, {except = user, damage = 7, burn = 4})
	if not core.is_creative_enabled(user:get_player_name()) then
		start_recharge(itemstack, 25)
	end
	return itemstack
end

core.register_tool(M .. "stormcaller_horseshoe", {
	description = S("Stormcaller Horseshoe") .. "\n" .. tt(S("Use: bring lightning down where you look (48 nodes)")) .. "\n"
		.. C("#aaaaaa", S("Recharges in 25 seconds")),
	_doc_items_longdesc = S("Thrown from Thunderflank's hoof mid-gallop. Lightning has struck it so often that it draws bolts like a lightning rod."),
	inventory_image = tex("stormcaller_horseshoe"),
	stack_max = 1,
	groups = {tool = 1, hb_reward = 1},
	on_use = stormcall,
	on_secondary_use = stormcall,
	on_place = function(itemstack, user, pointed)
		local rc = mcl_util.call_on_rightclick(itemstack, user, pointed)
		return rc or stormcall(itemstack, user)
	end,
})
rechargeable[M .. "stormcaller_horseshoe"] = true

core.register_craftitem(M .. "windswept_mane", {
	description = S("Windswept Mane") .. "\n" .. tt(S("While carried: move 25% faster")),
	_doc_items_longdesc = S("A braid of Thunderflank's mane. Carry it and your feet remember how it ran."),
	inventory_image = tex("windswept_mane"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

------------------------------------------------------------------------
-- Llama: Spitfire Gourd, Gobsnoot's Saddlebag.
------------------------------------------------------------------------

hb.register_projectile("player_gob", {
	visual = "sprite",
	textures = {tex("gob")},
	visual_size = {x = 0.45, y = 0.45},
	gravity = 4,
	lifetime = 4,
	on_hit_object = function(self, obj, pos)
		hb.hurt(obj, 7, self.owner, "spit")
		hb.effect(obj, "slowness", 2, 3)
		hb.knockback(obj, pos, 6, 3)
		hb.burst(pos, {texture = tex("gob"), amount = 10, radius = 0.3, speed = 2, size = 1.5})
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		hb.burst(hit, {texture = tex("gob"), amount = 8, radius = 0.2, speed = 2, size = 1.5})
		return true
	end,
})

local gourd_cd = {}

local function spit(itemstack, user)
	if not user or not user:is_player() then
		return itemstack
	end
	local name = user:get_player_name()
	local t = core.get_us_time()
	if (gourd_cd[name] or 0) > t then
		return itemstack
	end
	gourd_cd[name] = t + 700000
	local eye = vector.offset(user:get_pos(), 0, user:get_properties().eye_height or 1.5, 0)
	local dir = user:get_look_dir()
	hb.launch("player_gob", vector.add(eye, vector.multiply(dir, 0.6)), vector.multiply(dir, 30), user)
	hb.sound("mobs_mc_llama", eye, 0.6, 1.3, 16)
	return itemstack
end

core.register_on_leaveplayer(function(player)
	gourd_cd[player:get_player_name()] = nil
end)

core.register_tool(M .. "spitfire_gourd", {
	description = S("Spitfire Gourd") .. "\n" .. tt(S("Use: hurl a gob of llama spit that slows what it hits")),
	_doc_items_longdesc = S("A gourd of Gobsnoot's spit, corked tight. There's a truly alarming amount of it in there."),
	inventory_image = tex("spitfire_gourd"),
	wield_image = tex("spitfire_gourd"),
	stack_max = 1,
	groups = {tool = 1, hb_reward = 1},
	on_use = spit,
	on_secondary_use = spit,
	on_place = function(itemstack, user, pointed)
		local rc = mcl_util.call_on_rightclick(itemstack, user, pointed)
		return rc or spit(itemstack, user)
	end,
})

-- Saddlebag: 27 slots of personal storage that travel with you.
local BAG_SIZE = 27

local function bag_inv_name(name)
	return hb.modname .. "_saddlebag_" .. name
end

local function save_bag(name, inv)
	local player = core.get_player_by_name(name)
	if not player then
		return
	end
	local list = {}
	for i, stack in ipairs(inv:get_list("main")) do
		list[i] = stack:to_string()
	end
	player:get_meta():set_string(hb.modname .. ":saddlebag", core.serialize(list))
end

local function get_bag(player)
	local name = player:get_player_name()
	local inv = core.get_inventory({type = "detached", name = bag_inv_name(name)})
	if inv then
		return inv
	end
	inv = core.create_detached_inventory(bag_inv_name(name), {
		allow_put = function(_, _, _, stack, who)
			if who:get_player_name() ~= name or core.get_item_group(stack:get_name(), "hb_saddlebag") > 0 then
				return 0
			end
			return stack:get_count()
		end,
		allow_take = function(_, _, _, stack, who)
			return who:get_player_name() == name and stack:get_count() or 0
		end,
		allow_move = function(_, _, _, _, _, count, who)
			return who:get_player_name() == name and count or 0
		end,
		on_put = function(inv) save_bag(name, inv) end,
		on_take = function(inv) save_bag(name, inv) end,
		on_move = function(inv) save_bag(name, inv) end,
	}, name)
	inv:set_size("main", BAG_SIZE)
	local data = core.deserialize(player:get_meta():get_string(hb.modname .. ":saddlebag"))
	if type(data) == "table" then
		for i, s in pairs(data) do
			inv:set_stack("main", i, ItemStack(s))
		end
	end
	return inv
end

core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	local inv = core.get_inventory({type = "detached", name = bag_inv_name(name)})
	if inv then
		save_bag(name, inv)
		core.remove_detached_inventory(bag_inv_name(name))
	end
end)

local function open_bag(itemstack, user)
	if not user or not user:is_player() then
		return itemstack
	end
	get_bag(user)
	local name = user:get_player_name()
	local list = "detached:" .. bag_inv_name(name)
	local fs = table.concat({
		"formspec_version[4]",
		"size[11.75,10.425]",
		"label[0.375,0.375;", core.formspec_escape(S("Gobsnoot's Saddlebag")), "]",
		mcl_formspec.get_itemslot_bg_v4(0.375, 0.75, 9, 3),
		"list[", list, ";main;0.375,0.75;9,3;]",
		"label[0.375,4.7;", core.formspec_escape(S("Inventory")), "]",
		mcl_formspec.get_itemslot_bg_v4(0.375, 5.1, 9, 3),
		"list[current_player;main;0.375,5.1;9,3;9]",
		mcl_formspec.get_itemslot_bg_v4(0.375, 9.05, 9, 1),
		"list[current_player;main;0.375,9.05;9,1;]",
		"listring[", list, ";main]",
		"listring[current_player;main]",
	})
	core.show_formspec(name, hb.modname .. ":saddlebag", fs)
	hb.sound("mcl_armor_equip_leather", user, 0.8, 1, 8)
	return itemstack
end

core.register_craftitem(M .. "saddlebag", {
	description = S("Gobsnoot's Saddlebag") .. "\n" .. tt(S("Use: open 27 slots of storage that go wherever you go")),
	_doc_items_longdesc = S("Gobsnoot's caravan pack. Like an ender chest, every one of them opens onto the same storage, and only yours."),
	inventory_image = tex("saddlebag"),
	stack_max = 1,
	groups = {hb_reward = 1, hb_saddlebag = 1},
	on_secondary_use = open_bag,
	on_place = function(itemstack, user, pointed)
		local rc = mcl_util.call_on_rightclick(itemstack, user, pointed)
		return rc or open_bag(itemstack, user)
	end,
})

-- Shared with src/rewards/*.lua.
hb.start_recharge = start_recharge
hb.cooling_down = cooling_down
hb.rechargeable = rechargeable
hb.carried_physics = carried_physics
hb.item_tex = tex
hb.item_tt = tt
hb.throw_item = throw

-- on_use, on_secondary_use and on_place that all run `fn` (on_place
-- still opens chests and other right-clickable nodes first).
function hb.use_handlers(fn)
	return fn, fn, function(itemstack, user, pointed)
		local rc = mcl_util.call_on_rightclick(itemstack, user, pointed)
		return rc or fn(itemstack, user, pointed)
	end
end

-- Recharge message and creative check in one: true when the item may
-- be used now.
function hb.ready_to_use(itemstack, user)
	return user and user:is_player() and not cooling_down(user, itemstack)
end

function hb.recharge(itemstack, user, seconds)
	if not core.is_creative_enabled(user:get_player_name()) then
		start_recharge(itemstack, seconds)
	end
	return itemstack
end
