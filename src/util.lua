-- Shared helpers: runtime state, targeting, damage, effects, block smashing.

local hb = mcla_hidden_bosses
local S = hb.S

local vector_new, vector_distance = vector.new, vector.distance
local floor, random, sqrt, sin, cos, pi = math.floor, math.random, math.sqrt, math.sin, math.cos, math.pi

------------------------------------------------------------------------
-- Runtime state that must never be serialized (ObjectRefs and the like).
-- mcl_mobs serializes every plain field of a mob, so anything holding an
-- ObjectRef lives here instead, keyed weakly by the luaentity.
------------------------------------------------------------------------

local runtime = setmetatable({}, {__mode = "k"})

function hb.rt(self)
	local r = runtime[self]
	if not r then
		r = {}
		runtime[self] = r
	end
	return r
end

------------------------------------------------------------------------
-- Small maths helpers.
------------------------------------------------------------------------

function hb.hdist(a, b)
	local dx, dz = a.x - b.x, a.z - b.z
	return sqrt(dx * dx + dz * dz)
end

function hb.hdir(from, to)
	local dx, dz = to.x - from.x, to.z - from.z
	local l = sqrt(dx * dx + dz * dz)
	if l < 1e-4 then
		return vector_new(0, 0, 1)
	end
	return vector_new(dx / l, 0, dz / l)
end

function hb.yaw_to_dir(yaw)
	return vector_new(-sin(yaw), 0, cos(yaw))
end

function hb.dir_to_yaw(dir)
	return math.atan2(dir.z, dir.x) - pi / 2
end

-- Rotates horizontal unit vector `dir` toward `want` by at most `max_angle`.
function hb.steer(dir, want, max_angle)
	local a = math.atan2(dir.z, dir.x)
	local b = math.atan2(want.z, want.x)
	local d = math.atan2(sin(b - a), cos(b - a))
	if d > max_angle then
		d = max_angle
	elseif d < -max_angle then
		d = -max_angle
	end
	a = a + d
	return vector_new(cos(a), 0, sin(a))
end

function hb.weighted_choice(list, weight_of)
	local total = 0
	for _, item in ipairs(list) do
		total = total + weight_of(item)
	end
	if total <= 0 then
		return nil
	end
	local r = random() * total
	for _, item in ipairs(list) do
		r = r - weight_of(item)
		if r <= 0 then
			return item
		end
	end
	return list[#list]
end

------------------------------------------------------------------------
-- Players.
------------------------------------------------------------------------

function hb.players_near(pos, radius)
	local out = {}
	for _, player in ipairs(core.get_connected_players()) do
		local ppos = player:get_pos()
		if player:get_hp() > 0 and vector_distance(ppos, pos) <= radius then
			out[#out + 1] = player
		end
	end
	return out
end

-- Living players and mobs (other than `except`) within `radius`. When
-- `except` is a boss or minion, peaceful players are left out.
function hb.victims_near(pos, radius, except, include_mobs)
	local out = {}
	local spare = hb.boss_side(except)
	for obj in core.objects_inside_radius(pos, radius) do
		if obj ~= except then
			if obj:is_player() then
				if obj:get_hp() > 0 and not (spare and hb.is_peaceful(obj)) then
					out[#out + 1] = obj
				end
			elseif include_mobs then
				local ent = obj:get_luaentity()
				if ent and ent.is_mob and not ent.dead and not ent._hb_boss
					and (ent.health or 0) > 0 then
					out[#out + 1] = obj
				end
			end
		end
	end
	return out
end

function hb.on_ground(obj)
	local pos = obj:get_pos()
	local vel = obj:get_velocity() or vector.zero()
	if math.abs(vel.y) > 1.5 then
		return false
	end
	for _, dx in ipairs({-0.3, 0.3}) do
		for _, dz in ipairs({-0.3, 0.3}) do
			local node = core.get_node_or_nil(vector_new(pos.x + dx, pos.y - 0.3, pos.z + dz))
			local def = node and core.registered_nodes[node.name]
			if def and def.walkable then
				return true
			end
		end
	end
	return false
end

-- True when the object is a player who can't be hurt (creative / dead).
function hb.untouchable(obj)
	if not obj or not obj:is_player() then
		return false
	end
	return obj:get_hp() <= 0 or mcl_gamemode.get_gamemode(obj) == "creative"
end

------------------------------------------------------------------------
-- Damage and knockback.
------------------------------------------------------------------------

-- Deals `amount` damage of mcl damage type `typ` (default "mob") to
-- `target`, caused by `source` (an ObjectRef, usually the boss).
function hb.hurt(target, amount, source, typ)
	if not target or not target:is_valid() or amount <= 0 then
		return 0
	end
	if target:is_player() then
		amount = amount * hb.settings.damage_mult
	end
	local reason = {type = typ or "mob", direct = source, source = source}
	mcl_damage.finish_reason(reason)
	return mcl_util.deal_damage(target, amount, reason) or 0
end

-- Pushes `obj` away from `from` horizontally by `horiz` and up by `up`.
function hb.knockback(obj, from, horiz, up)
	if not obj or not obj:is_valid() then
		return
	end
	local pos = obj:get_pos()
	local dir = hb.hdir(from, pos)
	local ent = obj:get_luaentity()
	local resist = ent and ent.knockback_resistance or 0
	local f = 1 - math.min(resist, 1)
	obj:add_velocity(vector_new(dir.x * horiz * f, up * f, dir.z * horiz * f))
end

-- Gives a potion effect if mcl_potions knows it; silently skips otherwise.
function hb.effect(obj, name, level, duration)
	if obj and obj:is_valid() and mcl_potions.registered_effects[name] then
		mcl_potions.give_effect_by_level(name, obj, level, duration)
	end
end

------------------------------------------------------------------------
-- Lightning.
------------------------------------------------------------------------

local function is_living(obj)
	if obj:is_player() then
		return obj:get_hp() > 0
	end
	local ent = obj:get_luaentity()
	return ent and ent.is_mob and not ent.dead
end

-- A lightning bolt at `pos` that strikes anywhere. mcl_weather cancels
-- mcl_lightning.strike() wherever rain can't fall: dry biomes (desert,
-- savanna, badlands), under a roof, underground and outside the
-- Overworld. So this calls its strike effect (bolt, flash, thunder, mob
-- transformations, 5 damage) directly.
-- opts: except (object it never hurts), damage (extra damage, credited
-- to `source`), burn (seconds victims burn), fire (false: no fire where
-- it lands), hit (a table shared by several bolts so each victim is only
-- struck once). Returns the struck ground position.
function hb.lightning(pos, source, opts)
	opts = opts or {}
	local clear, ground = core.line_of_sight(vector.offset(pos, 0, 1, 0), vector.offset(pos, 0, -24, 0))
	if clear or not ground then
		ground = vector.offset(pos, 0, -1, 0)
	end
	ground = vector.round(ground)
	local victims = {}
	local spare = hb.boss_side(source) or hb.boss_side(opts.except)
	for obj in core.objects_inside_radius(ground, 3.5) do
		if obj ~= opts.except and is_living(obj) and not (opts.hit and opts.hit[obj])
			and not (spare and hb.is_peaceful(obj)) then
			victims[#victims + 1] = obj
			if opts.hit then
				opts.hit[obj] = true
			end
		end
	end
	local above = vector.offset(ground, 0, 1, 0)
	local was = core.get_node(above).name
	local lm = rawget(_G, "mcl_lightning")
	local ok = false
	if lm and lm.strike_func then
		local err
		ok, err = pcall(lm.strike_func, vector.offset(ground, 0, 50, 0), vector.copy(ground), victims, true)
		if not ok then
			core.log("warning", "[mcla_hidden_bosses] lightning failed: " .. tostring(err))
		end
	end
	if not ok then
		hb.sound("lightning_thunder", ground, 1, 1, 64)
		for i = 0, 12 do
			core.add_particle({
				pos = vector.offset(ground, (random() - 0.5) * 0.4, 0.5 + i * 1.5, (random() - 0.5) * 0.4),
				expirationtime = 0.3, size = 8, glow = 14,
				texture = "mcl_particles_crit.png^[colorize:#cfe8ff:200",
			})
		end
		for _, obj in ipairs(victims) do
			hb.hurt(obj, 5, nil, "lightning_bolt")
		end
	end
	if opts.fire == false and was == "air" and core.get_node(above).name == "mcl_fire:fire" then
		core.remove_node(above)
	end
	for _, obj in ipairs(victims) do
		if obj:is_valid() and is_living(obj) then
			if (opts.damage or 0) > 0 then
				hb.hurt(obj, opts.damage, source, "lightning_bolt")
			end
			if (opts.burn or 0) > 0 then
				mcl_burning.set_on_fire(obj, opts.burn)
			end
		end
	end
	return ground
end

------------------------------------------------------------------------
-- Sounds and particles.
------------------------------------------------------------------------

function hb.sound(name, where, gain, pitch, dist)
	local spec = {gain = gain or 1, pitch = pitch or 1, max_hear_distance = dist or 32}
	if type(where) == "userdata" then
		spec.object = where
	else
		spec.pos = where
	end
	core.sound_play(name, spec, true)
end

function hb.burst(pos, opts)
	opts = opts or {}
	local r = opts.radius or 1
	local speed = opts.speed or 3
	core.add_particlespawner({
		amount = opts.amount or 24,
		time = opts.time or 0.1,
		pos = {
			min = vector.offset(pos, -r, opts.y0 or 0, -r),
			max = vector.offset(pos, r, opts.y1 or r, r),
		},
		vel = {
			min = vector_new(-speed, opts.up_min or 0, -speed),
			max = vector_new(speed, opts.up or speed, speed),
		},
		acc = {x = 0, y = opts.gravity or -6, z = 0},
		exptime = {min = opts.life_min or 0.6, max = opts.life or 1.4},
		size = {min = opts.size_min or 1, max = opts.size or 3},
		collisiondetection = opts.collide or false,
		texture = opts.texture or "mcl_particles_smoke.png",
		glow = opts.glow or 0,
		playername = opts.playername,
	})
end

-- A flat ring of particles at height pos.y, used for shockwaves.
function hb.ring(pos, radius, texture, opts)
	opts = opts or {}
	local n = opts.count or math.max(16, floor(radius * 10))
	local spread = opts.spread or 4
	for i = 1, n do
		local a = i / n * 2 * pi
		local d = vector_new(cos(a), 0, sin(a))
		core.add_particle({
			pos = vector.offset(pos, d.x * radius * 0.25, 0.1, d.z * radius * 0.25),
			velocity = vector_new(d.x * radius * spread * 0.4, opts.up or 1, d.z * radius * spread * 0.4),
			acceleration = vector_new(-d.x * radius, -2, -d.z * radius),
			expirationtime = opts.life or 0.6,
			size = opts.size or 4,
			texture = texture or "mcl_particles_smoke.png",
			glow = opts.glow or 0,
		})
	end
end

-- Spawner that follows an object until `time` runs out.
function hb.attached_spawner(obj, texture, opts)
	opts = opts or {}
	local r = opts.radius or 1
	return core.add_particlespawner({
		amount = opts.amount or 20,
		time = opts.time or 1,
		attached = obj,
		pos = {min = vector_new(-r, opts.y0 or 0, -r), max = vector_new(r, opts.y1 or r * 2, r)},
		vel = {min = vector_new(-0.5, opts.up_min or 0.5, -0.5), max = vector_new(0.5, opts.up or 1.5, 0.5)},
		acc = {x = 0, y = opts.gravity or 0, z = 0},
		exptime = {min = 0.5, max = opts.life or 1.2},
		size = {min = opts.size_min or 1, max = opts.size or 2.5},
		texture = texture,
		glow = opts.glow or 0,
	})
end

------------------------------------------------------------------------
-- HUD messages.
------------------------------------------------------------------------

function hb.title(players, title, subtitle, color)
	for _, player in ipairs(players) do
		if player:is_player() then
			mcl_title.set(player, "title", {text = title, color = color or "red", bold = true, stay = 50})
			if subtitle then
				mcl_title.set(player, "subtitle", {text = subtitle, color = "gold", stay = 50})
			end
		end
	end
end

function hb.actionbar(player, text, color)
	if player and player:is_player() then
		mcl_title.set(player, "actionbar", {text = text, color = color or "gold", stay = 60})
	end
end

local hint_times = {}

-- Shows `text` to the player at most once every 10 s per hint key.
function hb.hint(player, key, text)
	if not hb.settings.hints or not player or not player:is_player() then
		return
	end
	local name = player:get_player_name()
	local now = core.get_us_time() / 1e6
	hint_times[name] = hint_times[name] or {}
	if (hint_times[name][key] or -100) + 10 > now then
		return
	end
	hint_times[name][key] = now
	hb.actionbar(player, text, "gold")
end

core.register_on_leaveplayer(function(player)
	hint_times[player:get_player_name()] = nil
end)

function hb.announce(text)
	if hb.settings.announce then
		core.chat_send_all(core.colorize("#ffaa00", text))
	end
end

------------------------------------------------------------------------
-- Block smashing.
------------------------------------------------------------------------

local function node_hardness(def)
	return def._mcl_hardness or 0
end

-- Returns true if a boss may destroy this node. `max_hardness` caps it.
function hb.breakable(pos, node, max_hardness)
	if not hb.settings.griefing then
		return false
	end
	node = node or core.get_node(pos)
	local name = node.name
	if name == "air" or name == "ignore" then
		return false
	end
	local def = core.registered_nodes[name]
	if not def or def.liquidtype ~= "none" or not def.diggable then
		return false
	end
	local groups = def.groups or {}
	-- Containers are left alone so a rampage never deletes a chest's
	-- contents.
	if groups.unbreakable or groups.indestructible or groups.container then
		return false
	end
	local hardness = node_hardness(def)
	if hardness < 0 then
		return false
	end
	if hardness > math.min(max_hardness or math.huge, hb.settings.break_hardness) then
		return false
	end
	if (def._mcl_blast_resistance or 0) >= 1200 then
		return false
	end
	if core.is_protected(pos, "") then
		return false
	end
	return true
end

-- Whether a node blocks movement (worth breaking or bumping into).
function hb.solid(node)
	local def = core.registered_nodes[node.name]
	return def and def.walkable
end

-- A spot near `around` where something can stand: free above solid
-- ground and out of liquid. Returns its feet position or nil.
function hb.find_stand(around, up, down)
	local base = vector.round(around)
	for dy = up or 3, -(down or 4), -1 do
		local p = vector.offset(base, 0, dy, 0)
		local below = core.get_node_or_nil(vector.offset(p, 0, -1, 0))
		local here = core.get_node_or_nil(p)
		local above = core.get_node_or_nil(vector.offset(p, 0, 1, 0))
		if below and here and above and hb.solid(below) and not hb.solid(here) and not hb.solid(above)
			and core.get_item_group(here.name, "liquid") == 0 then
			return vector.offset(p, 0, -0.5, 0)
		end
	end
	return nil
end

local break_sound_time = {}

function hb.break_node(pos, digger)
	local node = core.get_node(pos)
	local dug = false
	if hb.settings.block_drops then
		local ok, res = pcall(core.dig_node, pos, digger)
		dug = ok and res
		if not ok then
			core.log("warning", "[mcla_hidden_bosses] dig_node failed at "
				.. core.pos_to_string(pos) .. ": " .. tostring(res))
		end
	end
	if not dug and core.get_node(pos).name == node.name then
		core.remove_node(pos)
		core.check_for_falling(pos)
	end
	-- One crunch sound per area every 0.15 s keeps big smashes audible
	-- without flooding clients.
	local key = floor(pos.x / 4) .. ":" .. floor(pos.y / 4) .. ":" .. floor(pos.z / 4)
	local now = core.get_us_time()
	if (break_sound_time[key] or 0) + 150000 < now then
		break_sound_time[key] = now
		local def = core.registered_nodes[node.name]
		local snd = def and def.sounds and def.sounds.dug
		hb.sound(type(snd) == "table" and snd.name or "default_dig_cracky", pos, 0.8, 0.8, 24)
	end
	return true
end

-- Breaks every breakable solid node inside the box [minp, maxp]
-- (inclusive, node coordinates). `classify(pos, node)` may return "skip"
-- to keep a node or "stop" to abort and report the blocking node.
-- Returns count, stopped_at.
function hb.smash_box(minp, maxp, digger, opts)
	opts = opts or {}
	local limit = opts.limit or 64
	local count = 0
	for y = maxp.y, minp.y, -1 do
		for x = minp.x, maxp.x do
			for z = minp.z, maxp.z do
				local p = vector_new(x, y, z)
				local node = core.get_node_or_nil(p)
				if node and hb.solid(node) then
					local verdict = opts.classify and opts.classify(p, node)
					if verdict == "stop" then
						return count, p
					end
					if verdict ~= "skip" and hb.breakable(p, node, opts.max_hardness) then
						hb.break_node(p, digger)
						count = count + 1
						if count >= limit then
							return count
						end
					elseif verdict ~= "skip" and opts.stop_on_unbreakable then
						return count, p
					end
				end
			end
		end
	end
	return count
end

-- Node-coordinate bounds of an entity collision box at `pos`.
function hb.box_bounds(pos, cbox, grow, ahead)
	grow = grow or 0
	local ax, az = 0, 0
	if ahead then
		ax, az = ahead.x, ahead.z
	end
	local minp = vector_new(
		floor(pos.x + math.min(cbox[1], cbox[1] + ax) - grow + 0.5),
		floor(pos.y + cbox[2] + 0.5),
		floor(pos.z + math.min(cbox[3], cbox[3] + az) - grow + 0.5))
	local maxp = vector_new(
		floor(pos.x + math.max(cbox[4], cbox[4] + ax) + grow + 0.5),
		floor(pos.y + cbox[5] + 0.5),
		floor(pos.z + math.max(cbox[6], cbox[6] + az) + grow + 0.5))
	return minp, maxp
end

------------------------------------------------------------------------
-- Explosions and temporary nodes.
------------------------------------------------------------------------

-- An explosion at `pos` that hurts every living thing within `radius`,
-- bosses included (so bosses can be blown up by their own minions).
-- opts: except (object it spares), knock, up, gain, pitch, particles,
-- break_radius (blocks broken when the griefing setting allows),
-- max_hardness, limit.
function hb.blast(pos, radius, damage, source, opts)
	opts = opts or {}
	hb.sound("tnt_explode", pos, opts.gain or 1, opts.pitch or 1, 64)
	hb.burst(pos, {texture = "mcl_particles_smoke.png", amount = math.floor(radius * 10),
		radius = radius * 0.4, speed = radius * 1.2, up = radius, size = 5, life = 1})
	core.add_particle({pos = pos, expirationtime = 0.4, size = radius * 8, glow = 14,
		texture = opts.flash or "mcl_particles_smoke.png^[colorize:#ffffff:200"})
	local hit = {}
	local spare = hb.boss_side(source) or hb.boss_side(opts.except)
	for obj in core.objects_inside_radius(pos, radius) do
		if obj ~= opts.except and is_living(obj) and not (spare and hb.is_peaceful(obj)) then
			local d = vector_distance(obj:get_pos(), pos)
			local f = math.max(0.25, 1 - d / (radius + 0.5))
			hb.hurt(obj, damage * f, source, "explosion")
			hb.knockback(obj, pos, (opts.knock or 10) * f, (opts.up or 6) * f)
			hit[#hit + 1] = obj
		end
	end
	local br = opts.break_radius
	if br and br > 0 and hb.settings.griefing then
		local c = vector.round(pos)
		local r = math.ceil(br)
		hb.smash_box(vector.offset(c, -r, -r, -r), vector.offset(c, r, r, r), source, {
			limit = opts.limit or 40, max_hardness = opts.max_hardness,
			classify = function(p)
				if vector_distance(p, c) > br + 0.3 then
					return "skip"
				end
			end,
		})
	end
	return hit
end

local TEMP_KEY = "mcla_hidden_bosses:until"

local function clear_temp(pos)
	local meta = core.get_meta(pos)
	local t = meta:get_int(TEMP_KEY)
	if t > 0 and t <= core.get_gametime() + 1 then
		meta:set_string(TEMP_KEY, "")
		core.remove_node(pos)
	end
end

-- Places `node` at `pos` for `seconds` if the spot is free (air or
-- something replaceable) and not protected against `who`. Used for webs.
function hb.place_temp(pos, node, seconds, who)
	pos = vector.round(pos)
	local cur = core.get_node_or_nil(pos)
	local def = cur and core.registered_nodes[cur.name]
	if not def or not (cur.name == "air" or (def.buildable_to and def.liquidtype == "none")) then
		return false
	end
	if core.is_protected(pos, who or "") then
		return false
	end
	core.set_node(pos, type(node) == "table" and node or {name = node})
	core.get_meta(pos):set_int(TEMP_KEY, core.get_gametime() + seconds)
	core.after(seconds, clear_temp, pos)
	return true
end

-- Leftovers from before a restart.
core.register_lbm({
	name = hb.modname .. ":clear_temporary_nodes",
	nodenames = {"mcl_core:cobweb"},
	run_at_every_load = true,
	action = clear_temp,
})

------------------------------------------------------------------------
-- Loot.
------------------------------------------------------------------------

function hb.fling_items(pos, stacks)
	for _, stack in ipairs(stacks) do
		stack = ItemStack(stack)
		if not stack:is_empty() then
			local obj = core.add_item(vector.offset(pos, 0, 1, 0), stack)
			if obj then
				obj:set_velocity(vector_new((random() - 0.5) * 6, 4 + random() * 4, (random() - 0.5) * 6))
			end
		end
	end
end

-- Expands a loot table {{name, min, max[, chance]}...} into ItemStacks.
function hb.roll_loot(loot)
	local out = {}
	for _, entry in ipairs(loot) do
		local name, lo, hi, chance = entry[1], entry[2] or 1, entry[3] or entry[2] or 1, entry[4] or 1
		if core.registered_items[name] and random() <= chance then
			local count = random(lo, hi)
			local max = ItemStack(name):get_stack_max()
			while count > 0 do
				local n = math.min(count, max)
				out[#out + 1] = ItemStack(name .. " " .. n)
				count = count - n
			end
		end
	end
	return out
end

hb.S = S
