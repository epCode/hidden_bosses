-- The Rotting Colossus's rewards: Gravewalker's Shroud (the undead
-- ignore you), Iron Stomach (no food poisoning; rotten flesh fills you).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local tex, tt = hb.item_tex, hb.item_tt

local SHROUD = M .. "gravewalker_shroud"
local STOMACH = M .. "iron_stomach"

------------------------------------------------------------------------
-- Gravewalker's Shroud.
------------------------------------------------------------------------

core.register_craftitem(SHROUD, {
	description = S("Gravewalker's Shroud") .. "\n"
		.. tt(S("While carried: zombies, skeletons and other undead ignore you")) .. "\n"
		.. tt(S("...until you hurt them")),
	_doc_items_longdesc = S("A burial cloth from the Rotting Colossus. Wrapped in it, you smell like one of them."),
	inventory_image = tex("gravewalker_shroud"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

-- Every mob asks attack_player_allowed before targeting a player.
local mob_class = mcl_mobs.mob_class
local orig_allowed = mob_class.attack_player_allowed

function mob_class:attack_player_allowed(player)
	if not orig_allowed(self, player) then
		return false
	end
	if self.harmed_by_heal and not self._hb_boss and hb.carrying(player, SHROUD)
		and self.last_player_hit_name ~= player:get_player_name() then
		return false
	end
	return true
end

------------------------------------------------------------------------
-- Iron Stomach.
------------------------------------------------------------------------

core.register_craftitem(STOMACH, {
	description = S("Iron Stomach") .. "\n"
		.. tt(S("While carried: food never makes you sick")) .. "\n"
		.. tt(S("Rotten flesh is as filling as steak")),
	_doc_items_longdesc = S("Whatever the Rotting Colossus ate, it never once got a stomach ache."),
	inventory_image = tex("iron_stomach"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

local SICKNESS = {"hunger", "poison", "nausea"}

local function settle_stomach(user, name)
	-- After the food's own effects (and Mineclonia's spider-eye poison,
	-- applied once eating is done) have taken hold.
	core.after(0, function()
		if not user:is_valid() then
			return
		end
		for _, effect in ipairs(SICKNESS) do
			if mcl_potions.has_effect(user, effect) then
				mcl_potions.clear_effect(user, effect)
			end
		end
		if name == "mcl_mobitems:rotten_flesh" then
			-- Rotten flesh gives 4; steak gives 8 and 12.8 saturation.
			local hunger = math.min(20, mcl_hunger.get_hunger(user) + 4)
			mcl_hunger.set_hunger(user, hunger)
			mcl_hunger.set_saturation(user, math.min(hunger, mcl_hunger.get_saturation(user) + 12))
		end
	end)
end

-- Every food's eat effect runs before the item is used up (on_item_eat
-- callbacks only see the emptied stack), so hook those. override_item:
-- the engine ignores new fields written straight into a definition.
core.register_on_mods_loaded(function()
	local foods = {}
	for name, def in pairs(core.registered_items) do
		if (def.groups or {}).food then
			foods[name] = def._mcl_eat_effect or false
		end
	end
	for name, orig in pairs(foods) do
		core.override_item(name, {
			_mcl_eat_effect = function(itemstack, user, ...)
				local result
				if orig then
					result = orig(itemstack, user, ...)
				end
				if user and user:is_player() and hb.carries(user, STOMACH) then
					settle_stomach(user, name)
				end
				return result
			end,
		})
	end
end)
