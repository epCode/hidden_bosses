-- The Gelatinous Monarch's rewards: Royal Jelly (heals, Jump Boost II
-- and Slow Falling), Jellyhammer (hits bounce creatures high into the
-- air).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local tex, tt = hb.item_tex, hb.item_tt

local JELLY = M .. "royal_jelly"
local HAMMER = M .. "jellyhammer"

core.register_craftitem(JELLY, {
	description = S("Royal Jelly") .. "\n"
		.. tt(S("Heals 5 hearts; Leaping II and Slow Falling (60 s)")),
	_doc_items_longdesc = S("The Monarch's own royal jelly. It wobbles on the way down."),
	inventory_image = tex("royal_jelly"),
	stack_max = 16,
	_mcl_saturation = 8,
	_mcl_eat_effect = function(_, player)
		mcl_damage.heal_player(player, 10)
		hb.effect(player, "leaping", 2, 60)
		hb.effect(player, "slow_falling", 1, 60)
	end,
	groups = {food = 2, eatable = 6, can_eat_when_full = 1, hb_reward = 1},
})

core.register_tool(HAMMER, {
	description = S("Jellyhammer") .. "\n" .. tt(S("Hits bounce what they strike high into the air")),
	_doc_items_longdesc = S("A mallet of the Monarch's toughest jelly. Whatever it hits goes boing."),
	inventory_image = tex("jellyhammer"),
	wield_image = tex("jellyhammer"),
	wield_scale = mcl_vars.tool_wield_scale,
	stack_max = 1,
	groups = {weapon = 1, tool = 1, enchantability = 12, hb_reward = 1},
	tool_capabilities = {
		full_punch_interval = 1.2,
		max_drop_level = 5,
		damage_groups = {fleshy = 8},
		punch_attack_uses = 1500,
	},
	_mcl_toollike_wield = true,
})

hb.on_weapon_hit(HAMMER, function(player, target, damage)
	if damage <= 0 then
		return
	end
	local ent = target:get_luaentity()
	local resist = ent and ent.knockback_resistance or 0
	local up = 16 * (1 - math.min(resist, 1))
	if up > 0.5 then
		target:add_velocity(vector.new(0, up, 0))
	end
	local p = target:get_pos()
	if p then
		hb.sound("green_slime_jump", p, 1, 1.2, 16)
		hb.burst(p, {texture = "mcl_mobitems_slimeball.png", amount = 8, radius = 0.5, speed = 2, up = 3, size = 1.5})
	end
end)
