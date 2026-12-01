-- The boss engine. Every boss is an mcl_mobs mob built from its animal's
-- own model, so Mineclonia's weapons, arrows, potions and explosions all
-- work on it, while this file replaces its brain:
--   awaken -> fight (abilities, chase, smash) -> dying  (or -> revert)

local hb = mcla_hidden_bosses
local S = hb.S
local mob_class = mcl_mobs.mob_class

local random, floor, max, min, abs = math.random, math.floor, math.max, math.min, math.abs
local vector_new, vector_distance = vector.new, vector.distance

local GROW_TIME = 4.0
local DEATH_TIME = 3.2
local REVERT_TIME = 2.5
local PHASE2_FRACTION = 0.5
local ENRAGE_COOLDOWN = 0.7 -- ability cooldowns are multiplied by this in phase 2

hb.GROW_TIME = GROW_TIME

-- Awake (or awakening) bosses, for the max-active and spacing rules.
hb.active = setmetatable({}, {__mode = "k"})

function hb.count_active()
	local n = 0
	for ent in pairs(hb.active) do
		if ent.object:is_valid() then
			n = n + 1
		else
			hb.active[ent] = nil
		end
	end
	return n
end

function hb.boss_near(pos, radius)
	for ent in pairs(hb.active) do
		local p = ent.object:is_valid() and ent.object:get_pos()
		if p and vector_distance(p, pos) <= radius then
			return ent
		end
	end
	return nil
end

------------------------------------------------------------------------
-- Size.
------------------------------------------------------------------------

local function scale_box(box, s)
	return {box[1] * s, box[2] * s, box[3] * s, box[4] * s, box[5] * s, box[6] * s}
end

function hb.apply_scale(self, s)
	local b = self._hb_base
	local cbox = scale_box(b.cbox, s)
	local step = min(b.step * s, 2.1)
	self.collisionbox = cbox
	self._initial_step_height = step
	self.head_eye_height = b.eye * s
	self._hb_scale = s
	self._hb_half = max(abs(cbox[1]), abs(cbox[3]), cbox[4], cbox[6])
	self.object:set_properties({
		collisionbox = cbox,
		selectionbox = scale_box(b.sbox, s),
		visual_size = {x = b.vs.x * s, y = b.vs.y * s, z = (b.vs.z or b.vs.x) * s},
		stepheight = step,
	})
end

-- Breaks whatever the (growing) body now overlaps, leaving the floor.
local function burst_out(self, pos)
	local cbox = self.collisionbox
	if not hb.settings.griefing then
		self:prevent_phasing(cbox)
		return
	end
	local minp, maxp = hb.box_bounds(pos, cbox, 0.1)
	minp.y = floor(pos.y + 0.6)
	hb.smash_box(minp, maxp, self.object, {limit = 24, max_hardness = 100})
end

------------------------------------------------------------------------
-- Movement control. The boss's motion_step applies these after the mcl
-- physics step, so knockback, gravity and step-up keep working.
------------------------------------------------------------------------

-- Hold still (horizontal velocity forced to zero).
function hb.hold(self)
	self:cancel_navigation()
	self:halt_in_tracks(false, true)
	hb.rt(self).forced = {x = 0, z = 0}
end

-- Drive horizontally at velocity (vx, vz); vy (optional) is a one-off
-- vertical impulse for the next physics step.
function hb.drive(self, vx, vz, vy)
	self:cancel_navigation()
	self:halt_in_tracks(false, true)
	hb.rt(self).forced = {x = vx, z = vz, y = vy}
end

function hb.release(self)
	local rt = hb.rt(self)
	rt.forced = nil
	rt.fly = nil
	self._acc_no_gravity = false
end

-- Full velocity control without gravity (flying bosses).
function hb.fly(self, vel)
	self:cancel_navigation()
	self:halt_in_tracks(false, true)
	local rt = hb.rt(self)
	rt.forced = nil
	rt.fly = vel
end

function hb.face(self, pos)
	self:look_at(pos)
end

------------------------------------------------------------------------
-- Targeting.
------------------------------------------------------------------------

local function valid_target(self, player, self_pos, range)
	return player and player:is_valid() and player:is_player()
		and not hb.is_peaceful(player)
		and self:attack_player_allowed(player)
		and vector_distance(player:get_pos(), self_pos) <= range
end

function hb.update_target(self, rt, self_pos)
	local spec = self._hb_spec
	local keep = spec.leash or 64
	local cur = rt.target
	-- Switch to whoever hurt us most recently, now and then.
	if rt.last_hitter and rt.last_hitter ~= cur and random() < 0.3 then
		if valid_target(self, rt.last_hitter, self_pos, keep) then
			cur = rt.last_hitter
		end
		rt.last_hitter = nil
	end
	if valid_target(self, cur, self_pos, keep) then
		rt.target = cur
		return cur
	end
	local provoker = self._hb_provoker and core.get_player_by_name(self._hb_provoker)
	if valid_target(self, provoker, self_pos, keep) then
		rt.target = provoker
		return provoker
	end
	local best, bestd = nil, spec.view_range or 32
	for _, player in ipairs(core.get_connected_players()) do
		local d = vector_distance(player:get_pos(), self_pos)
		if d < bestd and not hb.is_peaceful(player) and self:attack_player_allowed(player) then
			best, bestd = player, d
		end
	end
	rt.target = best
	return best
end

------------------------------------------------------------------------
-- Abilities.
------------------------------------------------------------------------

function hb.cooldown_factor(self)
	return self._hb_phase >= 2 and ENRAGE_COOLDOWN or 1
end

function hb.end_ability(self, interrupted)
	local rt = hb.rt(self)
	local a = rt.ability
	if not a then
		return
	end
	rt.ability = nil
	if a.def.finish then
		a.def.finish(self, a, interrupted)
	end
	hb.release(self)
	self._hb_cd[a.def.name] = (a.def.cooldown or 6) * hb.cooldown_factor(self)
	self._hb_gcd = (self._hb_spec.ability_gap or 1.5) * hb.cooldown_factor(self)
end

function hb.start_ability(self, adef, target, self_pos)
	local rt = hb.rt(self)
	if rt.ability then
		hb.end_ability(self, true)
	end
	local a = {def = adef, t = 0, target = target, data = {}}
	rt.ability = a
	if adef.start then
		adef.start(self, a, target, self_pos)
	end
	return a
end

-- Starts the named ability right away (used by passives and chains).
function hb.force_ability(self, name, target, self_pos)
	for _, adef in ipairs(self._hb_spec.abilities or {}) do
		if adef.name == name then
			return hb.start_ability(self, adef, target, self_pos)
		end
	end
end

local function pick_ability(self, target, self_pos)
	local spec = self._hb_spec
	local tpos = target:get_pos()
	local dist = vector_distance(self_pos, tpos)
	local options = {}
	for _, adef in ipairs(spec.abilities or {}) do
		local range = adef.range or {0, 64}
		if (self._hb_cd[adef.name] or 0) <= 0
			and self._hb_phase >= (adef.phase or 1)
			and dist >= range[1] and dist <= range[2]
			and (not adef.can_use or adef.can_use(self, target, dist, self_pos)) then
			options[#options + 1] = adef
		end
	end
	return hb.weighted_choice(options, function(a) return a.weight or 1 end)
end

------------------------------------------------------------------------
-- Stuns.
------------------------------------------------------------------------

function hb.stun(self, seconds, label)
	hb.end_ability(self, true)
	self._hb_stun = max(self._hb_stun or 0, seconds)
	hb.hold(self)
	local pos = self.object:get_pos()
	hb.sound("mcl_bells_bell_stroke", pos, 0.8, 0.5, 40)
	local spec = self._hb_spec
	if spec.on_stun then
		spec.on_stun(self, seconds)
	end
	if label then
		for _, player in ipairs(hb.players_near(pos, 40)) do
			hb.actionbar(player, label, "green")
		end
	end
end

function hb.stunned(self)
	return (self._hb_stun or 0) > 0
end

local function dizzy_particles(self, pos)
	local top = self.collisionbox[5]
	for i = 1, 3 do
		local a = (core.get_us_time() / 3e5) + i * 2.1
		local r = self._hb_half * 0.7
		core.add_particle({
			pos = vector.offset(pos, math.cos(a) * r, top + 0.3, math.sin(a) * r),
			velocity = vector_new(0, 0.3, 0),
			expirationtime = 0.4,
			size = 3,
			texture = "mcla_hidden_bosses_star.png",
			glow = 8,
		})
	end
end

------------------------------------------------------------------------
-- Melee and chasing.
------------------------------------------------------------------------

-- keep_facing: don't turn to the target (bosses that turn slowly).
function hb.melee(self, target, self_pos, keep_facing)
	local spec = self._hb_spec
	self._hb_melee_cd = (spec.melee_interval or 1.4) * (self._hb_phase >= 2 and 0.8 or 1)
	if not keep_facing then
		hb.face(self, target:get_pos())
	end
	if spec.on_melee and spec.on_melee(self, target, self_pos) then
		return
	end
	hb.hurt(target, spec.damage or 6, self.object)
	hb.knockback(target, self_pos, spec.melee_knockback or 7, 4)
	self:mob_sound("random")
end

-- Distance from the boss's edge to a point (horizontal).
function hb.edge_dist(self, self_pos, pos)
	return hb.hdist(self_pos, pos) - (self._hb_half or 0.5)
end

local function horizontal_block(moveresult)
	if not moveresult then
		return false
	end
	for _, c in ipairs(moveresult.collisions or {}) do
		if c.type == "node" and (c.axis == "x" or c.axis == "z") then
			return true
		end
	end
	return false
end

-- Smashes the slab of nodes just ahead of the boss (in `dir`). The one
-- node it can step onto is kept unless opts.keep_step == false, and the
-- slab reaches one node above its head so it has room to step up.
-- opts.down: also break the row under its feet ahead, so it steps down
-- (tunnelling down a slope after someone below).
function hb.smash_ahead(self, pos, dir, opts)
	opts = opts or {}
	local cbox = self.collisionbox
	local ahead = vector.multiply(dir, opts.reach or 1.0)
	local minp, maxp = hb.box_bounds(pos, cbox, 0, ahead)
	local step_over = (self._initial_step_height or 0.6) >= 1.05 and 1 or 0
	local feet = floor(pos.y + 0.6)
	local head = floor(pos.y + cbox[5] + 0.5)
	if opts.down then
		minp.y, maxp.y = feet - 1, head
	else
		minp.y = feet + (opts.keep_step == false and 0 or step_over)
		maxp.y = head + step_over
	end
	return hb.smash_box(minp, maxp, self.object, opts)
end

-- Is `target` hidden below the boss: lower than it could step down to,
-- with ground in the way? Bosses dig after such targets instead of using
-- their abilities.
function hb.buried(self, self_pos, target)
	if not target or not target:is_valid() then
		return false
	end
	local tpos = target:get_pos()
	if tpos.y - self_pos.y > -2.5 then
		return false
	end
	local eye = vector.offset(self_pos, 0, self.collisionbox[5] * 0.8, 0)
	return not core.line_of_sight(eye, vector.offset(tpos, 0, 1.5, 0))
end

-- Digs straight down through the ground under the boss when its target
-- is right below it. Returns true while it is digging (or about to).
local function dig_down(self, rt, self_pos, dtime, target)
	rt.dig_cd = max(0, (rt.dig_cd or 0) - dtime)
	if not target or not hb.settings.griefing or rt.fly then
		rt.below = 0
		return false
	end
	-- "Right below" reaches as far as the chase closes in, or it would
	-- stop short and never dig.
	local tpos = target:get_pos()
	local near = self._hb_half + max(1.5, self._hb_spec.reach or 2)
	if tpos.y - self_pos.y > -2.5 or hb.hdist(tpos, self_pos) > near then
		rt.below = 0
		return false
	end
	rt.below = (rt.below or 0) + dtime
	local mr = rt.moveresult
	if rt.below < 0.5 or rt.dig_cd > 0 or not (mr and mr.touching_ground) then
		return true
	end
	rt.dig_cd = 0.4
	-- The floor under its whole body, one layer at a time.
	local minp, maxp = hb.box_bounds(self_pos, self.collisionbox, -0.05)
	local floor_y = floor(self_pos.y + 0.6) - 1
	minp.y, maxp.y = floor_y, floor_y
	if hb.smash_box(minp, maxp, self.object, {limit = 30}) > 0 then
		hb.sound("mobs_mc_zombie_door_break", self_pos, 0.8, 0.5, 32)
		hb.burst(self_pos, {texture = "mcl_particles_smoke.png", amount = 8,
			radius = self._hb_half, speed = 1.5, up = 2, size = 3, life = 0.6})
	end
	return true
end

-- Gets the boss unstuck: smash what blocks it, break pillars it can't
-- climb, hop out of holes, and dig after targets hiding underground.
-- Without a target it tunnels as before; with one it digs toward it:
-- down a slope when the target is below, level when it is level, and
-- leaving a step to climb when it is above.
function hb.unstick(self, rt, self_pos, dtime, target)
	if target and dig_down(self, rt, self_pos, dtime, target) then
		rt.blocked = 0
		return
	end
	local moving = rt.wants_move
	local speed = rt.real_speed or 0
	if moving and (horizontal_block(rt.moveresult) or speed < 0.5) then
		rt.blocked = (rt.blocked or 0) + dtime
	else
		rt.blocked = 0
	end
	rt.smash_cd = max(0, (rt.smash_cd or 0) - dtime)
	if rt.blocked > 0.35 and rt.smash_cd <= 0 then
		rt.smash_cd = 0.35
		local dir = hb.yaw_to_dir(self:get_yaw())
		-- dig_node costs about 1.4 ms a node; 20 keeps a step under 30 ms.
		local first = {limit = 20}
		local dy = target and target:is_valid() and target:get_pos().y - self_pos.y
		if dy and dy < -1.5 then
			first.down = true
		elseif dy and dy < 1.5 then
			first.keep_step = false
		end
		local n = hb.smash_ahead(self, self_pos, dir, first)
		if n == 0 and rt.blocked > 1.5 then
			-- Can't step up: break the foot-level row too.
			n = hb.smash_ahead(self, self_pos, dir, {limit = 20, keep_step = false})
		end
		if n == 0 and rt.blocked > 3 then
			-- Nothing breakable in front: hop over it.
			hb.drive(self, dir.x * 3, dir.z * 3, 9 + self._hb_scale)
			rt.blocked = 0
			core.after(0.4, function()
				if self.object:is_valid() and not hb.rt(self).ability then
					hb.rt(self).forced = nil
				end
			end)
		end
	end

	-- Targets towering above us on a pillar: knock the pillar out.
	if target and hb.settings.griefing then
		local tpos = target:get_pos()
		local dy = tpos.y - self_pos.y
		if dy > self.collisionbox[5] + 1 and hb.hdist(tpos, self_pos) < self._hb_half + 3 then
			rt.pillar = (rt.pillar or 0) + dtime
			if rt.pillar > 2.5 then
				rt.pillar = 0
				local base = vector_new(floor(tpos.x + 0.5), floor(self_pos.y + 0.5), floor(tpos.z + 0.5))
				local top = vector_new(base.x, floor(tpos.y - 0.5), base.z)
				hb.smash_box(base, top, self.object, {limit = 12})
				hb.sound("mobs_mc_zombie_door_break", self_pos, 1, 0.6, 40)
			end
		else
			rt.pillar = 0
		end
	end
end

-- One step of a straight-line charge. a.data.dir is the heading (set it
-- in start). opts: speed, turn (rad/s toward target), damage, kb, up,
-- classify(pos, node) for smash_box, on_hit(self, a, obj).
-- Returns "wall" (and the node pos) when something stopped the charge.
function hb.charge_step(self, a, dtime, pos, target, opts)
	local d = a.data
	d.hit = d.hit or {}
	if target and target:is_valid() and (opts.turn or 0) > 0 then
		d.dir = hb.steer(d.dir, hb.hdir(pos, target:get_pos()), opts.turn * dtime)
	end
	self:set_yaw(hb.dir_to_yaw(d.dir))
	hb.drive(self, d.dir.x * opts.speed, d.dir.z * opts.speed)
	d.smash_t = (d.smash_t or 0) - dtime
	if d.smash_t <= 0 then
		d.smash_t = 0.08
		local _, stop = hb.smash_ahead(self, pos, d.dir, {
			reach = 1.3, limit = 24, classify = opts.classify,
			max_hardness = opts.max_hardness,
		})
		if stop then
			return "wall", stop
		end
	end
	-- Real movement, not the velocity we asked for: a blocked charge keeps
	-- its requested velocity.
	local sp = hb.rt(self).real_speed or opts.speed
	if (a.t - (d.charge_start or 0)) > 0.35 and sp < opts.speed * 0.25 then
		d.slow = (d.slow or 0) + dtime
		if d.slow > 0.2 then
			return "wall"
		end
	else
		d.slow = 0
	end
	local center = vector.offset(pos, 0, self.collisionbox[5] * 0.4, 0)
	for _, obj in ipairs(hb.victims_near(center, self._hb_half + 1.3, self.object, true)) do
		if not d.hit[obj] and not hb.untouchable(obj) then
			d.hit[obj] = true
			hb.hurt(obj, opts.damage or 10, self.object)
			hb.knockback(obj, pos, opts.kb or 14, opts.up or 6)
			if opts.on_hit then
				local r = opts.on_hit(self, a, obj)
				if r then
					return r
				end
			end
		end
	end
	return nil
end

-- Is `p` inside a horizontal cone from `origin` along `dir`?
function hb.in_cone(origin, dir, p, half_angle, range)
	local dx, dz = p.x - origin.x, p.z - origin.z
	local l = math.sqrt(dx * dx + dz * dz)
	if l > range then
		return false
	end
	if l < 0.5 then
		return true
	end
	return (dx * dir.x + dz * dir.z) / l >= math.cos(half_angle)
end

-- Point at the boss's mouth (front, near the top of its body).
function hb.mouth_pos(self, pos, height_frac)
	local dir = hb.yaw_to_dir(self:get_yaw())
	return vector.offset(pos, dir.x * (self._hb_half + 0.2),
		self.collisionbox[5] * (height_frac or 0.75), dir.z * (self._hb_half + 0.2)), dir
end

-- Builds a telegraphed leap onto the target that lands with a shockwave.
-- opts: name, cooldown, range, weight, phase, windup (s), vy (launch
-- speed), radius (beyond the body), damage, kb, up, mark (ring texture),
-- windup_sound / leap_sound / land_sound ({name, gain, pitch}),
-- land_texture, grounded_only, recover (s), on_hit(self, obj),
-- on_land(self, pos).
function hb.leap_ability(opts)
	local function play(snd, pos)
		if snd then
			hb.sound(snd[1], pos, snd[2] or 1.5, snd[3] or 0.5, 48)
		end
	end
	return {
		name = opts.name,
		cooldown = opts.cooldown or 8,
		range = opts.range or {4, 20},
		weight = opts.weight or 3,
		phase = opts.phase,
		start = function(self, a, target, pos)
			hb.hold(self)
			a.data.spot = vector.copy(target:get_pos())
			play(opts.windup_sound, pos)
		end,
		step = function(self, a, dtime, pos, target)
			local d = a.data
			local rt = hb.rt(self)
			if not d.leapt then
				hb.hold(self)
				if target and target:is_valid() then
					d.spot = vector.copy(target:get_pos())
				end
				hb.face(self, d.spot)
				d.mark = (d.mark or 0) - dtime
				if d.mark <= 0 then
					d.mark = 0.15
					hb.ring(d.spot, 2.5, opts.mark or "mcl_particles_angry_villager.png",
						{count = 12, size = 2, spread = 0.2, up = 0.5, life = 0.4})
				end
				if a.t > (opts.windup or 0.7) * (self._hb_phase >= 2 and 0.75 or 1) then
					d.leapt = true
					d.leap_t = a.t
					local vy = opts.vy or 14
					-- mcl_mobs gravity is about 32 m/s².
					local flight = 2 * vy / 32
					local h = math.max(0, hb.hdist(pos, d.spot) - self._hb_half * 0.5)
					local dir = hb.hdir(pos, d.spot)
					d.vel = {x = dir.x * h / flight, z = dir.z * h / flight}
					hb.drive(self, d.vel.x, d.vel.z, vy)
					play(opts.leap_sound, pos)
				end
				return false
			end
			if not d.landed then
				rt.forced = {x = d.vel.x, z = d.vel.z}
				local mr = rt.moveresult
				if a.t - d.leap_t > 0.3 and mr and mr.touching_ground then
					d.landed = true
					d.land_t = a.t
					hb.hold(self)
					local radius = (opts.radius or 4) + self._hb_half
					play(opts.land_sound or {"tnt_explode", 0.8, 0.6}, pos)
					hb.ring(pos, radius, opts.land_texture or "mcl_particles_smoke.png", {size = 6, spread = 4})
					for _, obj in ipairs(hb.victims_near(pos, radius, self.object, true)) do
						if not opts.grounded_only or hb.on_ground(obj) then
							local dist = vector_distance(obj:get_pos(), pos)
							hb.hurt(obj, (opts.damage or 10) * max(0.3, 1 - dist / radius), self.object)
							hb.knockback(obj, pos, opts.kb or 8, opts.up or 6)
							if opts.on_hit then
								opts.on_hit(self, obj)
							end
						end
					end
					if opts.on_land then
						opts.on_land(self, pos)
					end
				end
				return a.t - d.leap_t > 3
			end
			hb.hold(self)
			return a.t - d.land_t > (opts.recover or 0.5)
		end,
	}
end

function hb.chase(self, rt, target, self_pos, dtime, speed)
	local spec = self._hb_spec
	local tpos = target:get_pos()
	local edge = hb.edge_dist(self, self_pos, tpos)
	local reach = spec.reach or 2
	speed = speed or self._hb_speed
	if edge > reach * 0.6 then
		rt.forced = nil
		self:go_to_pos(tpos, speed, "walk")
		rt.wants_move = true
	else
		self:halt_in_tracks(false, true)
		hb.face(self, tpos)
		rt.wants_move = false
	end
	if edge <= reach and (self._hb_melee_cd or 0) <= 0
		and tpos.y - self_pos.y < self.collisionbox[5] + 1.5
		and self_pos.y - tpos.y < 3 then
		hb.melee(self, target, self_pos)
	end
	hb.unstick(self, rt, self_pos, dtime, target)
end

-- One hop of a hopping chase.
function hb.hop(self, rt, dir, hspeed, vy)
	hb.drive(self, dir.x * hspeed, dir.z * hspeed, vy)
	rt.hop = {x = dir.x * hspeed, z = dir.z * hspeed, t = 0}
	self._current_animation = nil
	self:set_animation("jump")
end

-- Bounding chase: hop toward the target, bite on arrival.
-- opts: vy (hop height), speed (multiplier), cd / cd_enraged (rest between
-- hops), land(self, pos) when a hop lands.
function hb.hop_chase(self, rt, target, self_pos, dtime, opts)
	opts = opts or {}
	local spec = self._hb_spec
	local tpos = target:get_pos()
	local mr = rt.moveresult
	local grounded = mr and mr.touching_ground
	if rt.hop then
		rt.hop.t = rt.hop.t + dtime
		if rt.hop.t > 0.25 and grounded then
			rt.hop = nil
			hb.hold(self)
			if opts.land then
				opts.land(self, self_pos)
			end
			rt.hop_cd = self._hb_phase >= 2 and (opts.cd_enraged or 0.25) or (opts.cd or 0.45)
		else
			rt.forced = {x = rt.hop.x, z = rt.hop.z}
		end
	else
		hb.hold(self)
		hb.face(self, tpos)
		rt.hop_cd = (rt.hop_cd or 0) - dtime
		local edge = hb.edge_dist(self, self_pos, tpos)
		if grounded and rt.hop_cd <= 0 and edge > (spec.reach or 2) then
			local dir = hb.hdir(self_pos, tpos)
			local sp = self._hb_speed * (opts.speed or 1.6)
			hb.hop(self, rt, dir, math.min(sp, edge * 1.6 + 2), opts.vy or 10)
		end
	end
	if hb.edge_dist(self, self_pos, tpos) <= (spec.reach or 2) and (self._hb_melee_cd or 0) <= 0
		and math.abs(tpos.y - self_pos.y) < 3 then
		hb.melee(self, target, self_pos)
	end
	rt.wants_move = rt.hop ~= nil
	hb.unstick(self, rt, self_pos, dtime, target)
end

-- Keeps `near`..`far` nodes from the target (ranged bosses); melees
-- anyone who closes in anyway.
function hb.kite(self, rt, target, self_pos, dtime, near, far)
	local tpos = target:get_pos()
	local d = hb.hdist(self_pos, tpos)
	if hb.edge_dist(self, self_pos, tpos) <= (self._hb_spec.reach or 2) + 0.5
		or hb.buried(self, self_pos, target) then
		hb.chase(self, rt, target, self_pos, dtime)
		return
	end
	rt.forced = nil
	if d < near then
		local away = hb.hdir(tpos, self_pos)
		self:go_to_pos(vector.add(self_pos, vector.multiply(away, 4)), self._hb_speed, "walk")
		rt.wants_move = true
	elseif d > far then
		self:go_to_pos(tpos, self._hb_speed, "walk")
		rt.wants_move = true
	else
		self:halt_in_tracks(false, true)
		hb.face(self, tpos)
		rt.wants_move = false
	end
	hb.unstick(self, rt, self_pos, dtime, target)
end

-- Chase that turns at most `turn_rate` rad/s and slows while turning,
-- so players can get behind the boss. Melee only hits what it faces.
function hb.steer_chase(self, rt, target, self_pos, dtime, turn_rate)
	local spec = self._hb_spec
	local tpos = target:get_pos()
	local want = hb.hdir(self_pos, tpos)
	local dir = hb.steer(hb.yaw_to_dir(self:get_yaw()), want, turn_rate * dtime)
	self:set_yaw(hb.dir_to_yaw(dir))
	local facing = dir.x * want.x + dir.z * want.z
	local edge = hb.edge_dist(self, self_pos, tpos)
	local reach = spec.reach or 2
	if edge > reach * 0.6 then
		local sp = self._hb_speed * max(0.25, facing)
		hb.drive(self, dir.x * sp, dir.z * sp)
		self:set_animation("walk")
		rt.wants_move = true
	else
		hb.hold(self)
		self:set_animation("stand")
		rt.wants_move = false
	end
	if edge <= reach and facing > 0.6 and (self._hb_melee_cd or 0) <= 0
		and tpos.y - self_pos.y < self.collisionbox[5] + 1.5
		and self_pos.y - tpos.y < 3 then
		hb.melee(self, target, self_pos, true)
	end
	hb.unstick(self, rt, self_pos, dtime, target)
end

-- Where a blow came from: the arrow or fist itself, else its owner.
function hb.blow_pos(reason)
	for _, k in ipairs({"direct", "source"}) do
		local o = reason and reason[k]
		if o and o:is_valid() then
			return o:get_pos()
		end
	end
	return nil
end

------------------------------------------------------------------------
-- Damage. All damage reaching a boss passes through here.
------------------------------------------------------------------------

-- Reason helpers for weakness checks.
function hb.reason_player(reason)
	local src = reason and reason.source
	if src and src:is_valid() and src:is_player() then
		return src
	end
	return nil
end

function hb.is_melee(reason)
	return reason and reason.type == "player" and reason.direct and reason.direct:is_player()
end

function hb.is_projectile(reason)
	return reason and (reason.type == "arrow" or reason.type == "trident"
		or (reason.flags and reason.flags.is_projectile))
end

function hb.is_fire(reason)
	return reason and reason.flags and reason.flags.is_fire
end

function hb.wielded(reason)
	local p = reason and reason.direct
	if p and p:is_valid() and p:is_player() then
		return p:get_wielded_item()
	end
	return ItemStack()
end

local function deflect_feedback(self, reason, mult)
	local pos = self.object:get_pos()
	if mult < 0.6 then
		hb.burst(vector.offset(pos, 0, self.collisionbox[5] * 0.5, 0), {
			texture = "mcl_particles_crit.png^[colorize:#bbbbbb:200",
			amount = 6, radius = self._hb_half * 0.6, speed = 4, size = 1.5, life = 0.4,
		})
		hb.sound("mcl_block", pos, 0.5, 0.6 + random() * 0.2, 16)
	end
	local player = hb.reason_player(reason)
	if player and mult < 0.6 and self._hb_spec.hint then
		hb.hint(player, self.name, self._hb_spec.hint)
	end
end

function hb.refuse_peaceful(player)
	hb.actionbar(player, S("You're on the peaceful list, so you can't fight bosses."), "gold")
end

function hb.boss_receive_damage(self, reason, damage)
	local state = self._hb_state
	if state ~= "fight" then
		return false
	end
	if damage <= 0 then
		return mob_class.receive_damage(self, reason, damage)
	end
	local attacker = hb.reason_player(reason)
	if attacker and hb.is_peaceful(attacker) then
		hb.refuse_peaceful(attacker)
		return false
	end
	local spec = self._hb_spec
	local mult = spec.armor or 1
	if spec.damage_multiplier then
		mult = spec.damage_multiplier(self, reason, damage) or mult
	end
	if hb.stunned(self) and spec.stun_multiplier then
		mult = max(mult, spec.stun_multiplier)
	end
	deflect_feedback(self, reason, mult)
	damage = damage * mult
	if damage <= 0.05 then
		return false
	end
	local rt = hb.rt(self)
	local player = hb.reason_player(reason)
	if player then
		rt.last_hitter = player
		rt.killer = player:get_player_name()
	end
	if spec.on_damaged then
		spec.on_damaged(self, reason, damage)
	end
	if self.health - damage <= 0 then
		self.health = 1
		hb.begin_death(self, reason)
		return false
	end
	return mob_class.receive_damage(self, reason, damage)
end

------------------------------------------------------------------------
-- Life cycle.
------------------------------------------------------------------------

local function nearby_players(self, r)
	return hb.players_near(self.object:get_pos(), r or 48)
end

local function awaken_step(self, spec, rt, pos, dtime)
	local t0 = self._hb_t
	local t = t0 + dtime
	self._hb_t = t
	hb.hold(self)
	local f = min(1, t / GROW_TIME)
	-- Grows in three heaving pulses.
	local ease = f * f * (3 - 2 * f)
	local pulse = math.sin(f * math.pi * 6) * 0.06 * (1 - f)
	hb.apply_scale(self, 1 + (spec.scale - 1) * ease + pulse * spec.scale)
	local provoker = self._hb_provoker and core.get_player_by_name(self._hb_provoker)
	if provoker then
		hb.face(self, provoker:get_pos())
	end
	if floor(t0 * 5) ~= floor(t * 5) then
		burst_out(self, pos)
		hb.burst(pos, {
			texture = spec.awaken_particle or "mcl_particles_smoke.png",
			amount = 10, radius = self._hb_half + 0.3, y1 = self.collisionbox[5],
			speed = 2, up = 3, size = 3, life = 1.2,
		})
	end
	if t0 == 0 then
		self:mob_sound("damage")
		hb.sound("mobs_mc_wither_spawn", pos, 0.6, 1.4, 64)
		self:add_texture_mod("^[colorize:#ff000040")
	end
	if t0 < GROW_TIME * 0.5 and t >= GROW_TIME * 0.5 then
		hb.sound("lightning_thunder", pos, 0.5, 0.6, 64)
	end
	if f >= 1 then
		self:remove_texture_mod("^[colorize:#ff000040")
		self._hb_state = "fight"
		self._hb_t = 0
		self._hb_gcd = 1.5
		hb.apply_scale(self, spec.scale)
		burst_out(self, pos)
		hb.sound(spec.roar or "mobs_mc_ender_dragon_attack", pos, 1.0, spec.roar_pitch or 0.5, 64)
		hb.ring(pos, self._hb_half + 4, "mcl_particles_smoke.png", {size = 6})
		hb.title(nearby_players(self, 48), spec.short or spec.title, spec.subtitle, spec.title_color or "red")
		if spec.on_awake then
			spec.on_awake(self, pos)
		end
	end
end

function hb.begin_death(self, reason)
	local rt = hb.rt(self)
	hb.end_ability(self, true)
	self._hb_state = "dying"
	self._hb_t = 0
	self._hb_stun = 0
	hb.hold(self)
	local p = hb.reason_player(reason)
	if p then
		rt.killer = p:get_player_name()
	end
	self._hb_killer = rt.killer or self.last_player_hit_name
	local spec = self._hb_spec
	if spec.on_death_start then
		spec.on_death_start(self)
	end
end

-- Flings the boss's loot, rewards and XP at `pos`.
function hb.drop_loot(self, pos, player)
	local spec = self._hb_spec
	local loot = {}
	if spec.loot then
		for _, stack in ipairs(hb.roll_loot(spec.loot)) do
			loot[#loot + 1] = stack
		end
	end
	if spec.rewards then
		for _, stack in ipairs(spec.rewards(self, player) or {}) do
			loot[#loot + 1] = ItemStack(stack)
		end
	end
	hb.fling_items(pos, loot)
	local xp = spec.xp or 100
	if xp > 0 then
		mcl_experience.throw_xp(vector.offset(pos, 0, 1, 0), xp)
	end
end

local function finish_death(self, spec, pos)
	local killer = self._hb_killer
	local player = killer and core.get_player_by_name(killer)
	hb.drop_loot(self, pos, player)
	hb.sound("tnt_explode", pos, 0.8, 1.2, 64)
	hb.sound("mcl_totems_totem", pos, 0.7, 0.8, 64)
	hb.burst(pos, {
		texture = "mcl_particles_totem" .. random(1, 4) .. ".png",
		amount = 80, radius = 1.5, y1 = 2, speed = 7, up = 9, size = 3, life = 2.5, glow = 10,
	})
	hb.burst(pos, {texture = "mcl_particles_mob_death.png", amount = 40, radius = 1.5, speed = 4, size = 5})
	if spec.on_death then
		spec.on_death(self, pos, player)
	end
	if killer then
		hb.announce(S("@1 has defeated @2!", killer, spec.title))
	else
		hb.announce(S("@1 has fallen.", spec.title))
	end
	hb.active[self] = nil
	self:safe_remove()
end

local function dying_step(self, spec, rt, pos, dtime)
	local t0 = self._hb_t
	local t = t0 + dtime
	self._hb_t = t
	hb.hold(self)
	self:set_yaw(self:get_yaw() + (random() - 0.5) * 0.5)
	local f = min(1, t / DEATH_TIME)
	hb.apply_scale(self, spec.scale - (spec.scale - 1) * f * f)
	if floor(t0 * 6) ~= floor(t * 6) then
		hb.burst(pos, {
			texture = "mcl_particles_smoke.png", amount = 12,
			radius = self._hb_half, y1 = self.collisionbox[5], speed = 2, up = 4, size = 4,
		})
		self:mob_sound("damage")
	end
	if t0 == 0 then
		self:add_texture_mod("^[colorize:#ffffff60")
		hb.sound("mobs_mc_wither_spawn", pos, 0.5, 0.6, 64)
	end
	if f >= 1 then
		finish_death(self, spec, pos)
	end
end

function hb.begin_revert(self)
	hb.end_ability(self, true)
	self._hb_state = "revert"
	self._hb_t = 0
	hb.hold(self)
	if self._hb_spec.on_revert then
		self._hb_spec.on_revert(self)
	end
end

local function finish_revert(self, spec, pos)
	local animal = self._hb_from or spec.animal
	local sd = self._hb_animal_sd
	local data = sd and core.deserialize(sd) or {}
	data._hb_hidden = true
	data._hb_reverted = (data._hb_reverted or 0) + 1
	local obj = core.add_entity(pos, animal, core.serialize(data))
	if obj then
		local ent = obj:get_luaentity()
		if ent and ent.set_yaw then
			ent:set_yaw(self:get_yaw())
		end
	end
	hb.burst(pos, {texture = "mcl_particles_smoke.png", amount = 30, radius = 1, speed = 2, size = 3})
	hb.active[self] = nil
	self:safe_remove()
end

local function revert_step(self, spec, rt, pos, dtime)
	local t = self._hb_t + dtime
	self._hb_t = t
	hb.hold(self)
	local f = min(1, t / REVERT_TIME)
	hb.apply_scale(self, spec.scale - (spec.scale - 1) * f)
	if f >= 1 then
		finish_revert(self, spec, pos)
	end
end

local function enrage(self, spec, pos)
	self._hb_phase = 2
	self._hb_speed = spec.speed_enraged or (spec.speed or 4) * 1.25
	hb.end_ability(self, true)
	self._hb_gcd = 0.5
	hb.sound(spec.roar or "mobs_mc_ender_dragon_attack", pos, 1.0, (spec.roar_pitch or 0.5) * 0.85, 64)
	hb.ring(pos, self._hb_half + 6, "mcl_particles_angry_villager.png", {size = 5})
	for _, player in ipairs(nearby_players(self, 48)) do
		hb.actionbar(player, spec.enrage_text or S("@1 is enraged!", spec.short or spec.title), "red")
	end
	if spec.on_enrage then
		spec.on_enrage(self, pos)
	end
end

local function fight_step(self, spec, rt, pos, dtime)
	-- Timers.
	self._hb_gcd = max(0, (self._hb_gcd or 0) - dtime)
	self._hb_melee_cd = max(0, (self._hb_melee_cd or 0) - dtime)
	for k, v in pairs(self._hb_cd) do
		if v > 0 then
			self._hb_cd[k] = v - dtime
		end
	end
	rt.wants_move = false

	if spec.on_step and spec.on_step(self, rt, pos, dtime) then
		return
	end
	if self._hb_state ~= "fight" then
		return
	end

	if self._hb_phase < 2 and self.health <= self.object:get_properties().hp_max * PHASE2_FRACTION then
		enrage(self, spec, pos)
	end

	if (self._hb_stun or 0) > 0 then
		self._hb_stun = self._hb_stun - dtime
		hb.hold(self)
		dizzy_particles(self, pos)
		if self._hb_stun <= 0 then
			self._hb_stun = 0
			hb.release(self)
			if spec.on_stun_end then
				spec.on_stun_end(self)
			end
		end
		return
	end

	local target = hb.update_target(self, rt, pos)
	if not target then
		if rt.ability then
			hb.end_ability(self, true)
		end
		self._hb_calm = (self._hb_calm or 0) + dtime
		hb.release(self)
		self:halt_in_tracks()
		if self._hb_calm > hb.settings.calm_time then
			hb.begin_revert(self)
		end
		return
	end
	self._hb_calm = 0

	local a = rt.ability
	if a then
		a.t = a.t + dtime
		local done = a.def.step and a.def.step(self, a, dtime, pos, a.target or target)
		if done or a.t > (a.def.max_time or 12) then
			hb.end_ability(self, false)
		end
		return
	end

	-- Hiding underground? No point roaring at the dirt: dig after them.
	if self._hb_gcd <= 0 and not (hb.settings.griefing and hb.buried(self, pos, target)) then
		local adef = pick_ability(self, target, pos)
		if adef then
			hb.start_ability(self, adef, target, pos)
			return
		end
	end

	if spec.chase then
		spec.chase(self, rt, target, pos, dtime)
	else
		hb.chase(self, rt, target, pos, dtime)
	end
end

local function boss_ai(self, pos, dtime, moveresult)
	local spec = self._hb_spec
	local rt = hb.rt(self)
	rt.moveresult = moveresult
	if rt.prev_pos and dtime > 0 then
		rt.real_speed = hb.hdist(pos, rt.prev_pos) / dtime
	end
	rt.prev_pos = vector.copy(pos)
	local state = self._hb_state
	if state ~= "dying" then
		mcl_bossbars.update_boss(self.object, spec.title, spec.bar_color or "red")
	end
	if state == "awaken" then
		awaken_step(self, spec, rt, pos, dtime)
	elseif state == "dying" then
		dying_step(self, spec, rt, pos, dtime)
	elseif state == "revert" then
		revert_step(self, spec, rt, pos, dtime)
	elseif spec.states and spec.states[state] then
		spec.states[state](self, rt, pos, dtime)
	else
		fight_step(self, spec, rt, pos, dtime)
	end
	return true
end

------------------------------------------------------------------------
-- Activation.
------------------------------------------------------------------------

local function init_boss(self)
	local spec = self._hb_spec
	self._hb_state = self._hb_state or "awaken"
	self._hb_t = self._hb_t or 0
	self._hb_cd = self._hb_cd or {}
	self._hb_stun = self._hb_stun or 0
	self._hb_phase = self._hb_phase or 1
	self._hb_gcd = self._hb_gcd or 2
	self._hb_melee_cd = 0
	self._hb_calm = self._hb_calm or 0
	self._hb_speed = self._hb_phase >= 2 and (spec.speed_enraged or spec.speed * 1.25) or spec.speed
	if self._hb_textures then
		self.base_texture = table.copy(self._hb_textures)
		self:set_textures(self.base_texture)
	end
	if self._hb_yaw then
		self:set_yaw(self._hb_yaw)
		self._hb_yaw = nil
	end
	local scale = self._hb_scale or 1
	if self._hb_state == "fight" then
		scale = spec.scale
	end
	hb.apply_scale(self, scale)
	if spec.wield and self.can_wield_items and self:get_wielditem():get_name() ~= spec.wield then
		self:set_wielditem(ItemStack(spec.wield), 0)
	end
	if self._hb_state == "dying" then
		self._hb_t = 0
	end
	hb.active[self] = true
	if spec.on_activate then
		spec.on_activate(self)
	end
end

local COPY_FIELDS = {
	"head_swivel", "bone_eye_height", "head_eye_height", "horizontal_head_height",
	"head_yaw", "head_yaw_offset", "head_pitch_multiplier", "curiosity",
	"_head_rot_limit", "_head_pitch_offset", "head_bone_position",
	"rotate", "_child_mesh", "_naked_texture",
}

-- spec fields:
--   animal          mobs_mc entity whose model and skin the boss wears
--   also            more mobs that awaken into this boss (same model)
--   hostile         uses the hostile-mob chance setting
--   textures        skin used when spawned from an egg (default: the
--                   animal's first texture set)
--   wield           item held in hand, shown the way the animal shows it
--                   (the animal must be able to wield items)
--   water_sensitive hurt by water and rain like an enderman
--   title, subtitle, hint, bar_color, title_color
--   short           short name for the big awakening title and messages
--                   (the full title is on the boss bar; long ones don't fit)
--   scale, hp, damage, reach, speed, speed_enraged, melee_interval,
--   melee_knockback, armor (damage multiplier), stun_multiplier
--   pitch           voice pitch (low = huge)
--   abilities       list of ability tables (see pick_ability)
--   damage_multiplier(self, reason, damage) -> multiplier
--   on_step(self, rt, pos, dtime) -> true skips the rest of the AI step
--   on_activate, on_awake, on_enrage, on_stun, on_stun_end, on_death,
--   on_revert, on_rightclick, on_melee, chase, states
--   on_punch(self, hitter, tool_capabilities, dir) -> false cancels it
--   loot            {{item, min, max, chance}...}
--   rewards(self, killer) -> list of ItemStacks (the special drops)
--   xp
--   def             extra mob definition fields / method overrides
function hb.register_boss(key, spec)
	if not hb.boss_enabled(spec.setting or key) then
		return
	end
	local adef = mcl_mobs.registered_mobs[spec.animal]
	if not adef then
		core.log("warning", "[mcla_hidden_bosses] " .. spec.animal
			.. " is not registered; " .. key .. " boss disabled")
		return
	end
	local name = hb.modname .. ":" .. key
	spec.key = key
	spec.name = name
	spec.scale = spec.scale or 3
	spec.speed = spec.speed or 4
	local ip = adef.initial_properties
	local hp = floor((spec.hp or 250) * hb.settings.health_mult)

	local sounds = table.copy(adef.sounds or {})
	sounds.base_pitch = spec.pitch or 0.55
	sounds.distance = 48

	local def = {
		description = spec.title,
		type = "monster",
		_spawn_category = "misc",
		persistent = true,
		can_despawn = false,
		persist_in_peaceful = false,
		hp_min = hp,
		hp_max = hp,
		xp_min = 0,
		xp_max = 0,
		visual = ip.visual,
		mesh = ip.mesh,
		textures = spec.textures and {table.copy(spec.textures)} or table.copy(adef.texture_list),
		visual_size = table.copy(ip.visual_size or {x = 1, y = 1}),
		collisionbox = table.copy(ip.collisionbox),
		selectionbox = table.copy(ip.selectionbox or ip.collisionbox),
		stepheight = ip.stepheight or 0.6,
		makes_footstep_sound = true,
		animation = table.copy(adef.animation or {}),
		sounds = sounds,
		damage = spec.damage or 6,
		reach = spec.reach or 2,
		attack_type = "melee",
		movement_speed = spec.speed,
		knockback_resistance = spec.knockback_resistance or 0.85,
		_no_fall_damage = not spec.fall_damage,
		fall_damage = spec.fall_damage and 1 or 0,
		suffocation = false,
		_max_air_supply = 600,
		floats = 1,
		view_range = spec.view_range or 32,
		tracking_distance = 64,
		pushable = false,
		mob_pushable = false,
		ignores_nametag = true,
		can_ride_boat = false,
		does_not_prevent_sleep = false,
		fire_resistant = spec.fire_resistant or false,
		_water_sensitive = spec.water_sensitive or false,
		drops = {},
		_hb_boss = true,
		_hb_spec = spec,
		_hb_base = {
			cbox = table.copy(ip.collisionbox),
			sbox = table.copy(ip.selectionbox or ip.collisionbox),
			vs = table.copy(ip.visual_size or {x = 1, y = 1}),
			eye = adef.head_eye_height or (ip.collisionbox[5] * 0.85),
			step = ip.stepheight or 0.6,
		},
		ai_functions = {boss_ai},
		_targeting_rules = {},
	}
	for _, field in ipairs(COPY_FIELDS) do
		if adef[field] ~= nil then
			def[field] = type(adef[field]) == "table" and table.copy(adef[field]) or adef[field]
		end
	end
	-- register_mob converts degrees to radians; adef already holds radians.
	def.rotate = math.deg(adef.rotate or 0)

	if spec.wield and adef.wielditem_info then
		-- Shown only: bosses never pick items up or drop what they hold.
		def.can_wield_items = "no_pickup"
		def.wielditem_info = table.copy(adef.wielditem_info)
		def.wielditem_transform = adef.wielditem_transform
		def.wielditem_drop_probability = 0
	end

	function def.after_activate(self)
		init_boss(self)
	end

	function def:receive_damage(reason, damage)
		return hb.boss_receive_damage(self, reason, damage)
	end

	function def:motion_step(dtime, moveresult, self_pos)
		local rt = hb.rt(self)
		if rt.fly then
			self.object:set_velocity(rt.fly)
			self._was_touching_ground = false
			return
		end
		mob_class.motion_step(self, dtime, moveresult, self_pos)
		local f = rt.forced
		if f then
			local v = self.object:get_velocity()
			v.x, v.z = f.x, f.z
			if f.y then
				v.y = f.y
				f.y = nil
			end
			self.object:set_velocity(v)
		end
	end

	function def:should_drive()
		return false
	end

	-- Sees every punch before damage: snowballs and splash water arrive
	-- here as damage groups (snowball_vulnerable, water_vulnerable).
	function def:do_punch(hitter, tflp, caps, dir)
		if hb.is_peaceful(hitter) then
			hb.refuse_peaceful(hitter)
			return false
		end
		if spec.on_punch and self._hb_state == "fight" then
			return spec.on_punch(self, hitter, caps or {}, dir, tflp)
		end
	end

	function def:on_rightclick(clicker)
		if spec.on_rightclick and self._hb_state == "fight" and not hb.is_peaceful(clicker) then
			spec.on_rightclick(self, clicker)
		end
	end

	function def:on_deactivate(removal)
		hb.active[self] = nil
		return mob_class.on_deactivate(self, removal)
	end

	-- Bosses shrug off the "eat grass", breeding and following brains.
	function def:check_head_swivel(self_pos, dtime, clear)
		if self._hb_state == "dying" then
			clear = true
		end
		return mob_class.check_head_swivel(self, self_pos, dtime, clear)
	end

	if spec.def then
		for k, v in pairs(spec.def) do
			def[k] = v
		end
	end

	mcl_mobs.register_mob(name, def)
	mcl_mobs.register_egg(name, spec.title, spec.egg_colors and spec.egg_colors[1] or "#5a1010",
		spec.egg_colors and spec.egg_colors[2] or "#ffcc00", 0)
	hb.registered_bosses[name] = spec
	hb.animal_to_boss[spec.animal] = name
	for _, other in ipairs(spec.also or {}) do
		if mcl_mobs.registered_mobs[other] then
			hb.animal_to_boss[other] = name
		end
	end
	return name
end
