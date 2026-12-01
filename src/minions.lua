-- Minions: small hostile copies of an animal that a boss calls in. They
-- use Mineclonia's own melee AI and crumble after a while.

local hb = mcla_hidden_bosses
local mob_class = mcl_mobs.mob_class

local function scale_box(box, s)
	return {box[1] * s, box[2] * s, box[3] * s, box[4] * s, box[5] * s, box[6] * s}
end

local function crumble(self)
	local pos = self.object:get_pos()
	if pos then
		hb.burst(pos, {texture = "mcl_particles_smoke.png", amount = 12, radius = 0.3, speed = 1.5, size = 2})
	end
	self:safe_remove()
end

function hb.register_minion(key, spec)
	local adef = mcl_mobs.registered_mobs[spec.animal]
	if not adef then
		return nil
	end
	local ip = adef.initial_properties
	local s = spec.scale or 0.5
	local vs = ip.visual_size or {x = 1, y = 1}
	local sounds = table.copy(adef.sounds or {})
	sounds.base_pitch = spec.pitch or 1.4
	local name = hb.modname .. ":" .. key
	local def = {
		description = spec.description,
		type = "monster",
		_spawn_category = "misc",
		persist_in_peaceful = false,
		hp_min = spec.hp or 8,
		hp_max = spec.hp or 8,
		xp_min = 1,
		xp_max = 2,
		visual = ip.visual,
		mesh = ip.mesh,
		textures = spec.textures or table.copy(adef.child_texture and {adef.child_texture} or adef.texture_list),
		visual_size = {x = vs.x * s, y = vs.y * s},
		collisionbox = scale_box(ip.collisionbox, s),
		selectionbox = scale_box(ip.selectionbox or ip.collisionbox, s),
		animation = table.copy(spec.animation or adef._child_animations or adef.animation or {}),
		sounds = sounds,
		makes_footstep_sound = true,
		damage = spec.damage or 3,
		reach = spec.reach or 1.6,
		attack_type = "melee",
		melee_interval = spec.melee_interval or 1.0,
		movement_speed = spec.speed or 6,
		view_range = 24,
		tracking_distance = 32,
		knockback_resistance = 0,
		drops = spec.drops or {},
		_hb_minion = true,
		_hb_life = spec.lifetime or 45,
		head_swivel = adef.head_swivel,
		bone_eye_height = adef.bone_eye_height,
		horizontal_head_height = adef.horizontal_head_height,
		head_yaw = adef.head_yaw,
		curiosity = adef.curiosity,
		rotate = math.deg(adef.rotate or 0),
		ai_functions = {
			mob_class.check_attack,
			mob_class.check_pace,
		},
		_targeting_rules = {
			mcl_mobs.build_retaliation_target_rule(nil, false),
			mcl_mobs.build_nearest_target_rule("player", nil, nil, nil, nil),
			mcl_mobs.build_alert_receiver_rule(),
		},
		do_custom = function(self, dtime)
			self._hb_life = (self._hb_life or 45) - dtime
			if self._hb_life <= 0 then
				crumble(self)
				return false
			end
			if spec.do_custom then
				return spec.do_custom(self, dtime)
			end
		end,
		on_die = spec.on_die,
	}
	if spec.def then
		for k, v in pairs(spec.def) do
			def[k] = v
		end
	end
	mcl_mobs.register_mob(name, def)
	return name
end

-- The boss's minions that are still alive (dying ones lie there a moment
-- longer but don't count, or a fresh call would find the pack full).
local function living(rt)
	local alive = {}
	for _, obj in ipairs(rt.minions or {}) do
		local ent = obj:is_valid() and obj:get_luaentity()
		if ent and not ent.dead then
			alive[#alive + 1] = obj
		end
	end
	rt.minions = alive
	return alive
end

-- Spawns up to `count` minions of `name` around the boss (or around
-- `at`), keeping at most `cap` alive per boss. Returns how many spawned.
function hb.summon(self, name, count, cap, radius, at)
	local rt = hb.rt(self)
	local alive = living(rt)
	local pos = at or self.object:get_pos()
	local n = 0
	radius = radius or (at and 0.5 or self._hb_half + 2)
	for _ = 1, count do
		if #alive >= (cap or 4) then
			break
		end
		local a = math.random() * math.pi * 2
		local p = vector.offset(pos, math.cos(a) * radius, 0.5, math.sin(a) * radius)
		local node = core.get_node(p)
		if not hb.solid(node) then
			local obj = core.add_entity(p, name)
			if obj then
				alive[#alive + 1] = obj
				n = n + 1
				hb.burst(p, {texture = "mcl_particles_smoke.png", amount = 8, radius = 0.3, speed = 1, size = 2})
				local target = rt.target
				local ent = obj:get_luaentity()
				if ent and target and target:is_valid() then
					ent:receive_attack(target)
				end
			end
		end
	end
	return n
end

-- Like hb.summon, but the minions come running in from `near`-`far`
-- nodes away from `around` (default: the boss), on solid ground, instead
-- of appearing beside the boss. Returns how many came.
function hb.call_in(self, name, count, cap, near, far, around)
	local rt = hb.rt(self)
	local alive = living(rt)
	local pos = around or self.object:get_pos()
	local n = 0
	for _ = 1, count do
		if #alive >= (cap or 4) then
			break
		end
		local spot
		for _ = 1, 6 do
			local a = math.random() * math.pi * 2
			local r = near + math.random() * (far - near)
			spot = hb.find_stand(vector.offset(pos, math.cos(a) * r, 0, math.sin(a) * r), 6, 8)
			if spot then
				break
			end
		end
		local obj = spot and core.add_entity(vector.offset(spot, 0, 0.5, 0), name)
		if obj then
			alive[#alive + 1] = obj
			n = n + 1
			local target = rt.target
			local ent = obj:get_luaentity()
			if ent and target and target:is_valid() then
				ent:receive_attack(target)
			end
		end
	end
	return n
end

-- How many of this boss's minions are alive (optionally only `name`).
function hb.alive_minions(self, name)
	local n = 0
	for _, obj in ipairs(hb.rt(self).minions or {}) do
		local ent = obj:is_valid() and obj:get_luaentity()
		if ent and not ent.dead and (not name or ent.name == name) then
			n = n + 1
		end
	end
	return n
end
