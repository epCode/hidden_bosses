-- Tabbitha Pounceworth's rewards: Creeper-Shoo Collar (creepers smell
-- cat on you and keep away, as they do from real cats), Velvet Paws
-- (while you sneak, monsters don't notice you until you're close).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local tex, tt = hb.item_tex, hb.item_tt

local COLLAR = M .. "creeper_shoo_collar"
local PAWS = M .. "velvet_paws"
core.register_alias(M .. "nine_lives_collar", COLLAR)
core.register_alias(M .. "shadowpaw_charm", PAWS)

local CREEPERS = {"mobs_mc:creeper", "mobs_mc:creeper_charged"}
local SHOO_RANGE = 8
local PAWS_RANGE = 3

local function is_creeper(name)
	return name == CREEPERS[1] or name == CREEPERS[2]
end

------------------------------------------------------------------------
-- Creeper-Shoo Collar.
------------------------------------------------------------------------

core.register_craftitem(COLLAR, {
	description = S("Creeper-Shoo Collar") .. "\n"
		.. tt(S("While carried: creepers won't come for you, and run if you get close")),
	_doc_items_longdesc = S("Tabbitha's bell collar. Creepers are terrified of cats, and this smells very strongly of one."),
	inventory_image = tex("creeper_shoo_collar"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

-- The nearest collar carrier within `range` of `pos`, if any.
local function collar_near(pos, range)
	local best, bestd
	for _, player in ipairs(core.get_connected_players()) do
		if hb.carrying(player, COLLAR) then
			local d = vector.distance(pos, player:get_pos())
			if d <= range and (not bestd or d < bestd) then
				best, bestd = player, d
			end
		end
	end
	return best, bestd
end

-- Creepers already run from cats (check_avoid); add collar carriers.
local function shoo_avoid(orig)
	return function(self, self_pos)
		local r = orig(self, self_pos)
		if r or self.avoiding then
			return r
		end
		local player, d = collar_near(self_pos, SHOO_RANGE)
		if not player then
			return false
		end
		local ppos = player:get_pos()
		local away = self:target_away_from(self_pos, ppos)
		if away and vector.distance(away, ppos) > d then
			self.attack = nil
			-- Let a lit fuse fizzle out.
			if self._swell_dir == 1 and self._swell_time then
				self._swell_dir = -1
			end
			self:gopath(away, self.runaway_bonus_near)
			self.avoiding = player
			return "avoiding"
		end
		return false
	end
end

core.register_on_mods_loaded(function()
	local orig = mcl_mobs.mob_class.check_avoid
	for _, name in ipairs(CREEPERS) do
		local def = core.registered_entities[name]
		if def and def.ai_functions then
			for i, fn in ipairs(def.ai_functions) do
				if fn == orig then
					def.ai_functions[i] = shoo_avoid(orig)
				end
			end
		end
	end
end)

------------------------------------------------------------------------
-- Velvet Paws.
------------------------------------------------------------------------

core.register_craftitem(PAWS, {
	description = S("Velvet Paws") .. "\n"
		.. tt(S("While carried and sneaking: monsters don't notice you until you're within 3 nodes")),
	_doc_items_longdesc = S("Soft pads from Tabbitha's paws. Nobody ever heard her coming, and now nobody hears you."),
	inventory_image = tex("velvet_paws"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

-- (A function of its own so the self-test can stand in for the keys.)
function hb.sneaking(player)
	return player:get_player_control().sneak
end

local mob_class = mcl_mobs.mob_class
local orig_allowed = mob_class.attack_player_allowed

function mob_class:attack_player_allowed(player)
	if not orig_allowed(self, player) then
		return false
	end
	if is_creeper(self.name) and self.last_player_hit_name ~= player:get_player_name()
		and hb.carrying(player, COLLAR) then
		return false
	end
	-- Bosses are already on to you; ordinary mobs keep chasing once they
	-- have spotted you.
	if not self._hb_boss and self.attack ~= player and hb.carrying(player, PAWS)
		and hb.sneaking(player) then
		local p = self.object:get_pos()
		if p and vector.distance(p, player:get_pos()) > PAWS_RANGE then
			return false
		end
	end
	return true
end
