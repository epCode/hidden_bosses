-- Old Snarlbuckle's rewards: Snarlbuckle's Fang (a quick blade that
-- bites deep into anything already hurt), Pack Whistle (wolves from
-- nearby come running to fight beside you for a while).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local C = core.colorize
local tex, tt = hb.item_tex, hb.item_tt

local FANG = M .. "snarlbuckle_fang"
core.register_alias(M .. "alpha_fang", FANG)

------------------------------------------------------------------------
-- Snarlbuckle's Fang.
------------------------------------------------------------------------

-- Wolves go for whatever is already limping.
local WOUNDED = 0.5
local BONUS = 0.75

core.register_tool(FANG, {
	description = S("Snarlbuckle's Fang") .. "\n"
		.. tt(S("Deals 75% more damage to anything below half health")),
	_doc_items_longdesc = S("Old Snarlbuckle's own fang, set in a bone hilt. Like the pack, it goes for whatever is already limping."),
	inventory_image = tex("snarlbuckle_fang"),
	wield_image = tex("snarlbuckle_fang"),
	wield_scale = mcl_vars.tool_wield_scale,
	stack_max = 1,
	groups = {weapon = 1, sword = 1, enchantability = 15, hb_reward = 1},
	tool_capabilities = {
		full_punch_interval = 0.625,
		max_drop_level = 5,
		damage_groups = {fleshy = 7},
		punch_attack_uses = 2000,
	},
	_mcl_toollike_wield = true,
	_mcl_diggroups = {
		swordy_cobweb = {speed = 15, level = 1, uses = 2000},
		swordy_bamboo = {speed = 45, level = 1, uses = 2000},
	},
})

hb.on_weapon_hit(FANG, function(player, target, damage)
	if damage <= 0 or hb.hp_before(target, damage) > hb.max_hp(target) * WOUNDED then
		return
	end
	hb.bonus_hit(player, target, damage * BONUS)
	local p = target:is_valid() and target:get_pos()
	if p then
		hb.burst(vector.offset(p, 0, 1, 0), {
			texture = "mcl_particles_crit.png^[colorize:#a00000:160", amount = 8, radius = 0.4, speed = 2, size = 2, life = 0.5,
		})
	end
end)

------------------------------------------------------------------------
-- Pack Whistle.
------------------------------------------------------------------------

local PACK_TIME = 90
local PACK_SIZE = 3

local function call_pack(itemstack, user)
	if not hb.ready_to_use(itemstack, user) then
		return itemstack
	end
	local pos = user:get_pos()
	local name = user:get_player_name()
	local n = 0
	for i = 1, PACK_SIZE do
		-- They hear the whistle and come running from nearby (not too far:
		-- tamed wolves more than 12 nodes off teleport to their owner).
		local p
		for _ = 1, 6 do
			local a = i / PACK_SIZE * math.pi * 2 + math.random()
			local r = 7 + math.random() * 4
			p = hb.find_stand(vector.offset(pos, math.cos(a) * r, 0, math.sin(a) * r), 6, 8)
			if p then
				break
			end
		end
		if p then
			p = vector.offset(p, 0, 0.5, 0)
			local obj = core.add_entity(p, "mobs_mc:wolf", core.serialize({
				tamed = true,
				owner = name,
				_collar_color = "#FFD700",
				_hb_hidden = false,
				_hb_summoned_until = core.get_gametime() + PACK_TIME,
			}))
			local ent = obj and obj:get_luaentity()
			if ent then
				if ent.after_tame then
					ent:after_tame()
				end
				if ent.compute_textures then
					ent.base_texture = ent:compute_textures()
					ent:set_textures(ent.base_texture)
				end
				if ent.go_to_pos then
					ent:go_to_pos(pos, 7, "run")
				end
				n = n + 1
			end
		end
	end
	if n == 0 then
		hb.actionbar(user, S("No wolves can reach you here."), "gray")
		return itemstack
	end
	hb.sound("mobs_mc_wolf_growl", pos, 1.2, 0.8, 32)
	hb.sound("mobs_mc_wolf_bark", pos, 1, 1, 32)
	hb.actionbar(user, S("Wolves come running to your whistle!"), "gold")
	return hb.recharge(itemstack, user, 120)
end

local on_use, on_secondary_use, on_place = hb.use_handlers(call_pack)

core.register_tool(M .. "pack_whistle", {
	description = S("Pack Whistle") .. "\n"
		.. tt(S("Use: three wolves come running to fight beside you for 90 seconds")) .. "\n"
		.. C("#aaaaaa", S("Recharges in 2 minutes")),
	_doc_items_longdesc = S("Old Snarlbuckle's hunting whistle, carved from bone. Every wolf within earshot knows its call and comes running."),
	inventory_image = tex("pack_whistle"),
	stack_max = 1,
	groups = {tool = 1, hb_reward = 1},
	on_use = on_use,
	on_secondary_use = on_secondary_use,
	on_place = on_place,
})
hb.rechargeable[M .. "pack_whistle"] = true

-- Summoned wolves leave when their time is up (also after a restart).
core.register_on_mods_loaded(function()
	local def = core.registered_entities["mobs_mc:wolf"]
	if not def then
		return
	end
	local orig = def.do_custom
	def.do_custom = function(self, dtime, moveresult)
		local expires = self._hb_summoned_until
		if expires and core.get_gametime() >= expires then
			-- Back to the woods.
			self:safe_remove()
			return false
		end
		if orig then
			return orig(self, dtime, moveresult)
		end
	end
end)
