-- Hooks the animals and hostile mobs that have a boss: the first time a
-- player hurts one, roll whether it is secretly a boss. If it is, the blow is cancelled and the
-- animal is swapped for its boss, which then grows out of it.

local hb = mcla_hidden_bosses
local random = math.random

local function is_pet(self)
	return self.tamed
		or (self.owner and self.owner ~= "")
		or (self.nametag and self.nametag ~= "")
end

local function room_for_boss(pos)
	if hb.count_active() >= hb.settings.max_active then
		return false
	end
	if hb.settings.spacing > 0 and hb.boss_near(pos, hb.settings.spacing) then
		return false
	end
	return true
end

-- May this animal awaken right now? Doesn't roll the dice.
function hb.can_awaken(self)
	if self.dead or self._hb_boss or self.removed then
		return false
	end
	if mcl_vars.difficulty <= 0 then
		return false
	end
	if self.child and not hb.settings.allow_babies then
		return false
	end
	if is_pet(self) and not hb.settings.allow_pets then
		return false
	end
	if self.driver then
		return false
	end
	local pos = self.object:get_pos()
	if not pos or not room_for_boss(pos) then
		return false
	end
	-- Nothing awakens near someone who doesn't want to fight.
	local r = hb.settings.peaceful_radius
	return not (r > 0 and hb.peaceful_near(pos, r))
end

-- Rolls once per animal; the answer is saved with the animal.
function hb.is_hidden_boss(self)
	if self._hb_hidden == nil then
		local spec = hb.registered_bosses[hb.animal_to_boss[self.name] or ""]
		local chance = spec and spec.hostile and hb.settings.hostile_chance or hb.settings.chance
		self._hb_hidden = random() < chance
	end
	return self._hb_hidden
end

-- Replaces the animal with its awakening boss. Returns the boss object.
function hb.awaken(self, provoker)
	local boss_name = hb.animal_to_boss[self.name]
	local pos = self.object:get_pos()
	if not boss_name or not pos then
		return nil
	end
	self._hb_hidden = true
	local animal_sd = self:get_staticdata()
	local data = {
		_hb_state = "awaken",
		_hb_from = self.name,
		_hb_animal_sd = animal_sd,
		_hb_textures = self.base_texture and table.copy(self.base_texture)
			or self.object:get_properties().textures,
		_hb_provoker = provoker and provoker:is_player() and provoker:get_player_name() or nil,
		_hb_yaw = self:get_yaw(),
		color = self.color,
	}
	local obj = core.add_entity(pos, boss_name, core.serialize(data))
	if not obj then
		return nil
	end
	if self.driver then
		self:detach(self.driver)
	end
	self:safe_remove()
	return obj
end

local function hook(animal)
	local def = core.registered_entities[animal]
	if not def then
		return
	end
	local orig = def.receive_damage
	def.receive_damage = function(self, reason, damage)
		local src = reason and reason.source
		if damage > 0 and src and src:is_valid() and src:is_player()
			and not hb.is_peaceful(src) and hb.can_awaken(self) and hb.is_hidden_boss(self) then
			if hb.awaken(self, src) then
				return false
			end
		end
		return orig(self, reason, damage)
	end
end

core.register_on_mods_loaded(function()
	for animal in pairs(hb.animal_to_boss) do
		hook(animal)
	end
end)
