-- One projectile entity drives every boss missile and thrown reward.
-- Each kind is a table of callbacks registered with hb.register_projectile.

local hb = mcla_hidden_bosses

local ENTITY = hb.modname .. ":projectile"

hb.projectile_kinds = {}

-- def fields:
--   visual, textures, mesh, visual_size, glow  object appearance
--   gravity       downward acceleration (default 0)
--   lifetime      seconds before it expires (default 8)
--   pointable     players can punch it (default false)
--   spin          rotate the sprite/item while flying
--   orient        "arrow": point Mineclonia's arrow mesh along the flight
--   on_hit_object(self, obj, pos) -> true to remove the projectile
--   on_hit_node(self, node_pos, node, hit_pos) -> true to remove
--   on_step(self, dtime, pos)     extra per-step logic
--   on_punch(self, puncher)       e.g. deflection
--   on_expire(self, pos)
function hb.register_projectile(kind, def)
	def.lifetime = def.lifetime or 8
	def.gravity = def.gravity or 0
	hb.projectile_kinds[kind] = def
end

-- Rotation that points Mineclonia's arrow mesh (mcl_bows_arrow.b3d, with
-- visual_size x negative as Mineclonia uses it) along velocity `v`.
function hb.arrow_rotation(v)
	return vector.new(0, core.dir_to_yaw(v) - math.pi / 2,
		math.atan2(v.y, math.sqrt(v.x * v.x + v.z * v.z)))
end

-- Launches a projectile of `kind` from `pos` with velocity `vel`.
-- `owner` (ObjectRef) is never hit by it unless it gets deflected.
function hb.launch(kind, pos, vel, owner, data)
	local def = hb.projectile_kinds[kind]
	if not def then
		return nil
	end
	local obj = core.add_entity(pos, ENTITY, kind)
	if not obj then
		return nil
	end
	local ent = obj:get_luaentity()
	ent.owner = owner
	ent.data = data or {}
	obj:set_velocity(vel)
	obj:set_acceleration(vector.new(0, -def.gravity, 0))
	if def.orient == "arrow" and vector.length(vel) > 0.1 then
		obj:set_rotation(hb.arrow_rotation(vel))
	end
	return obj, ent
end

-- Direction-and-speed needed to hit `target` from `from` under `gravity`,
-- flying for about `time` seconds.
function hb.ballistic(from, target, time, gravity)
	local d = vector.subtract(target, from)
	return vector.new(d.x / time, d.y / time + 0.5 * gravity * time, d.z / time)
end

local function ignore_object(self, obj)
	if obj == self.object then
		return true
	end
	if obj == self.owner and not self.deflected then
		return true
	end
	local ent = obj:get_luaentity()
	if ent then
		if ent._hb_projectile or ent.name == "__builtin:item"
			or ent.name == "mcl_experience:orb" then
			return true
		end
		if ent._hb_minion and self.owner and not self.deflected then
			-- Bosses don't shoot their own minions.
			local oent = self.owner:get_luaentity()
			if oent and oent._hb_boss then
				return true
			end
		end
	end
	if obj:is_player() and (obj:get_hp() <= 0
		or (not self.deflected and hb.boss_side(self.owner) and hb.is_peaceful(obj))) then
		return true
	end
	return false
end

core.register_entity(ENTITY, {
	initial_properties = {
		physical = false,
		collide_with_objects = false,
		pointable = false,
		visual = "sprite",
		textures = {"blank.png"},
		visual_size = {x = 0.5, y = 0.5},
		collisionbox = {-0.15, -0.15, -0.15, 0.15, 0.15, 0.15},
		selectionbox = {-0.3, -0.3, -0.3, 0.3, 0.3, 0.3},
		static_save = false,
	},
	_hb_projectile = true,

	on_activate = function(self, staticdata)
		local def = hb.projectile_kinds[staticdata]
		if not def then
			self.object:remove()
			return
		end
		self.kind = staticdata
		self.def = def
		self.age = 0
		self.data = self.data or {}
		local props = {
			visual = def.visual or "sprite",
			textures = def.textures or {"blank.png"},
			visual_size = def.visual_size or {x = 0.5, y = 0.5},
			glow = def.glow or 0,
			pointable = def.pointable or false,
		}
		if def.mesh then
			props.mesh = def.mesh
		end
		if def.selectionbox then
			props.selectionbox = def.selectionbox
		end
		self.object:set_properties(props)
		self.object:set_armor_groups({immortal = 1, punch_operable = 1})
	end,

	on_step = function(self, dtime)
		local def = self.def
		local pos = self.object:get_pos()
		if not def or not pos then
			return
		end
		self.age = self.age + dtime
		if self.age > def.lifetime then
			if def.on_expire then
				def.on_expire(self, pos)
			end
			self.object:remove()
			return
		end
		if def.on_step and def.on_step(self, dtime, pos) then
			self.object:remove()
			return
		end
		if not self.object:is_valid() then
			return
		end
		local vel = self.object:get_velocity()
		if def.spin then
			local rot = self.object:get_rotation()
			rot.z = rot.z + dtime * def.spin
			self.object:set_rotation(rot)
		elseif vector.length(vel) > 0.1 then
			if def.orient == "arrow" then
				self.object:set_rotation(hb.arrow_rotation(vel))
			elseif def.visual == "mesh" then
				self.object:set_rotation(vector.dir_to_rotation(vel))
			end
		end

		local last = self.last_pos or vector.subtract(pos, vector.multiply(vel, dtime))
		self.last_pos = pos
		for pointed in core.raycast(last, pos, true, false) do
			if pointed.type == "object" then
				local obj = pointed.ref
				if not ignore_object(self, obj) then
					if def.on_hit_object and def.on_hit_object(self, obj, pos) then
						self.object:remove()
						return
					end
				end
			elseif pointed.type == "node" then
				local node = core.get_node(pointed.under)
				local ndef = core.registered_nodes[node.name]
				if ndef and ndef.walkable then
					local stop = true
					if def.on_hit_node then
						stop = def.on_hit_node(self, pointed.under, node, pointed.intersection_point or pos)
					end
					if stop ~= false then
						self.object:remove()
						return
					end
				end
			end
		end
	end,

	on_punch = function(self, puncher)
		if self.def and self.def.on_punch then
			self.def.on_punch(self, puncher)
		end
		return true
	end,
})
