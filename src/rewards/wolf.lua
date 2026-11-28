-- Greyfang's rewards: Alpha's Fang (lifesteal blade), Pack Whistle
-- (calls tamed wolves to fight beside you for a while).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local C = core.colorize
local tex, tt = hb.item_tex, hb.item_tt

------------------------------------------------------------------------
-- Alpha's Fang.
------------------------------------------------------------------------

core.register_tool(M .. "alpha_fang", {
	description = S("Alpha's Fang") .. "\n" .. tt(S("Heals you for a third of the damage you deal")),
	_doc_items_longdesc = S("Greyfang's own fang, set in a bone hilt. Every bite it takes feeds its wielder."),
	inventory_image = tex("alpha_fang"),
	wield_image = tex("alpha_fang"),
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

local last_heal_fx = {}

hb.on_weapon_hit(M .. "alpha_fang", function(player, _, damage)
	local heal = damage > 0 and math.max(0.5, damage / 3) or 1
	mcl_damage.heal_player(player, heal)
	local name = player:get_player_name()
	local now = core.get_us_time()
	if (last_heal_fx[name] or 0) + 400000 < now then
		last_heal_fx[name] = now
		hb.burst(vector.offset(player:get_pos(), 0, 1, 0), {
			texture = "heart.png", amount = 3, radius = 0.4, speed = 0.5, up = 1, size = 1.5, life = 0.8, gravity = 0,
		})
	end
end)

core.register_on_leaveplayer(function(player)
	last_heal_fx[player:get_player_name()] = nil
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
		local a = i / PACK_SIZE * math.pi * 2 + math.random()
		local p = vector.offset(pos, math.cos(a) * 2, 0.5, math.sin(a) * 2)
		if not hb.solid(core.get_node(p)) then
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
				hb.burst(p, {texture = "mcl_particles_smoke.png", amount = 10, radius = 0.4, speed = 1, size = 2})
				n = n + 1
			end
		end
	end
	if n == 0 then
		hb.actionbar(user, S("There's no room for the pack here."), "gray")
		return itemstack
	end
	hb.sound("mobs_mc_wolf_growl", pos, 1.2, 0.8, 32)
	hb.sound("mobs_mc_wolf_bark", pos, 1, 1, 32)
	hb.actionbar(user, S("The pack answers your call!"), "gold")
	return hb.recharge(itemstack, user, 120)
end

local on_use, on_secondary_use, on_place = hb.use_handlers(call_pack)

core.register_tool(M .. "pack_whistle", {
	description = S("Pack Whistle") .. "\n"
		.. tt(S("Use: three tamed wolves fight beside you for 90 seconds")) .. "\n"
		.. C("#aaaaaa", S("Recharges in 2 minutes")),
	_doc_items_longdesc = S("Carved from one of Greyfang's bones. Every wolf within earshot knows its call."),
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
			local p = self.object:get_pos()
			if p then
				hb.burst(p, {texture = "mcl_particles_smoke.png", amount = 12, radius = 0.4, speed = 1, size = 2})
			end
			self:safe_remove()
			return false
		end
		if orig then
			return orig(self, dtime, moveresult)
		end
	end
end)
