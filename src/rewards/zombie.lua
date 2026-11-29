-- Groanwallop's rewards: Noggin Knocker (a club that hits twice as hard
-- on the head), Iron Stomach (no food poisoning; rotten flesh fills you).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local tex, tt = hb.item_tex, hb.item_tt

local KNOCKER = M .. "noggin_knocker"
local STOMACH = M .. "iron_stomach"
core.register_alias(M .. "gravewalker_shroud", KNOCKER)

------------------------------------------------------------------------
-- Noggin Knocker.
------------------------------------------------------------------------

core.register_tool(KNOCKER, {
	description = S("Noggin Knocker") .. "\n"
		.. tt(S("Hits to the head deal double damage")),
	_doc_items_longdesc = S("A knobbly club of Groanwallop's, worn smooth on one side. You learned where to aim from fighting it."),
	inventory_image = tex("noggin_knocker"),
	wield_image = tex("noggin_knocker"),
	wield_scale = mcl_vars.tool_wield_scale,
	stack_max = 1,
	groups = {weapon = 1, tool = 1, enchantability = 12, hb_reward = 1},
	tool_capabilities = {
		full_punch_interval = 0.9,
		max_drop_level = 5,
		damage_groups = {fleshy = 7},
		punch_attack_uses = 1500,
	},
	_mcl_toollike_wield = true,
})

-- Did the player's line of sight cross the top quarter of the target?
local function on_the_head(player, target)
	local props = target:get_properties()
	local box = props.collisionbox or props.selectionbox
	if not box then
		return false
	end
	local tpos = target:get_pos()
	local eye = vector.offset(player:get_pos(), 0, player:get_properties().eye_height or 1.5, 0)
	local look = player:get_look_dir()
	local h = math.sqrt(look.x * look.x + look.z * look.z)
	local y
	if h < 0.05 then
		y = eye.y
	else
		local half = math.max(math.abs(box[1]), math.abs(box[4]))
		local dist = math.max(0, hb.hdist(eye, tpos) - half)
		y = eye.y + look.y * dist / h
	end
	local rel = y - (tpos.y + box[2])
	return rel >= (box[5] - box[2]) * 0.75
end

hb.on_weapon_hit(KNOCKER, function(player, target, damage)
	if damage <= 0 or not on_the_head(player, target) then
		return
	end
	hb.bonus_hit(player, target, damage)
	local p = target:is_valid() and target:get_pos()
	if p then
		local top = (target:get_properties().collisionbox or {0, 0, 0, 0, 1.8})[5]
		hb.burst(vector.offset(p, 0, top, 0), {texture = "mcl_particles_crit.png", amount = 10, radius = 0.4, speed = 2, up = 2, size = 2, life = 0.5})
		hb.sound("default_punch", p, 1.2, 0.5, 16)
	end
	hb.actionbar(player, S("Bonk!"), "green")
end)

------------------------------------------------------------------------
-- Iron Stomach.
------------------------------------------------------------------------

core.register_craftitem(STOMACH, {
	description = S("Iron Stomach") .. "\n"
		.. tt(S("While carried: food never makes you sick")) .. "\n"
		.. tt(S("Rotten flesh is as filling as steak")),
	_doc_items_longdesc = S("Whatever Groanwallop ate, and it ate everything, it never once got a stomach ache."),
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
