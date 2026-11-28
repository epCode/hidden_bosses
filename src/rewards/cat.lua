-- The Prowler's rewards: Nine Lives Collar (cheats death, then
-- recharges), Shadowpaw Charm (vanish and slip away from everything).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local C = core.colorize
local tex, tt = hb.item_tex, hb.item_tt

local COLLAR = M .. "nine_lives_collar"
local CHARM = M .. "shadowpaw_charm"
local COLLAR_RECHARGE = 300

------------------------------------------------------------------------
-- Nine Lives Collar.
------------------------------------------------------------------------

core.register_tool(COLLAR, {
	description = S("Nine Lives Collar") .. "\n"
		.. tt(S("While carried: a blow that would kill you leaves you at half a heart instead")) .. "\n"
		.. C("#aaaaaa", S("Recharges in 5 minutes")),
	_doc_items_longdesc = S("The Prowler's jewelled collar. It has saved its owner more than eight times already."),
	inventory_image = tex("nine_lives_collar"),
	stack_max = 1,
	groups = {tool = 1, hb_reward = 1},
})
hb.rechargeable[COLLAR] = true

local function ready_collar(player)
	local inv = player:get_inventory()
	local now = core.get_gametime() or 0
	for _, list in ipairs({"offhand", "main"}) do
		for i, stack in ipairs(inv:get_list(list) or {}) do
			if stack:get_name() == COLLAR and stack:get_meta():get_int("hb_ready") <= now then
				return inv, list, i, stack
			end
		end
	end
	return nil
end

-- Runs after armor and the Totem of Undying (higher priority = later).
mcl_damage.register_modifier(function(obj, damage, reason)
	if not obj:is_player() or (reason.flags and reason.flags.bypasses_totem) then
		return damage
	end
	local hp = mcl_util.get_hp(obj)
	if hp - damage > 0 then
		return damage
	end
	local inv, list, i, stack = ready_collar(obj)
	if not inv then
		return damage
	end
	hb.start_recharge(stack, COLLAR_RECHARGE)
	inv:set_stack(list, i, stack)
	core.after(0, function()
		if obj:is_valid() then
			hb.effect(obj, "regeneration", 2, 10)
			hb.effect(obj, "absorption", 2, 30)
			hb.effect(obj, "resistance", 1, 5)
		end
	end)
	local pos = obj:get_pos()
	hb.sound("mcl_totems_totem", pos, 0.8, 1.4, 16)
	hb.sound("mobs_mc_cat_idle", pos, 1, 1, 16)
	hb.burst(vector.offset(pos, 0, 1, 0), {texture = "mcl_particles_totem2.png", amount = 40, radius = 0.5,
		speed = 3, up = 4, size = 2, glow = 10})
	hb.actionbar(obj, S("The Nine Lives Collar saves you!"), "gold")
	return math.max(0, hp - 1)
end, 1000)

------------------------------------------------------------------------
-- Shadowpaw Charm.
------------------------------------------------------------------------

local SHADOW_TIME = 12
local shadow_until = {}

local function vanish(itemstack, user)
	if not hb.ready_to_use(itemstack, user) then
		return itemstack
	end
	local name = user:get_player_name()
	local pos = user:get_pos()
	shadow_until[name] = core.get_us_time() + SHADOW_TIME * 1e6
	hb.effect(user, "invisibility", 1, SHADOW_TIME)
	hb.effect(user, "swiftness", 2, SHADOW_TIME)
	hb.burst(pos, {texture = "mcl_particles_smoke.png", amount = 30, radius = 0.6, y1 = 1.8, speed = 1, size = 3})
	hb.sound("mobs_mc_cat_hiss", pos, 0.6, 1.3, 12)
	-- Everything hunting you loses the trail.
	for obj in core.objects_inside_radius(pos, 48) do
		local ent = obj:get_luaentity()
		if ent and ent.is_mob then
			if ent.attack == user then
				ent.attack = nil
			end
			if ent._hb_boss and hb.rt(ent).target == user then
				hb.rt(ent).target = nil
			end
		end
	end
	hb.actionbar(user, S("You melt into the shadows."), "dark_gray")
	return hb.recharge(itemstack, user, 45)
end

local on_use, on_secondary_use, on_place = hb.use_handlers(vanish)

core.register_tool(CHARM, {
	description = S("Shadowpaw Charm") .. "\n"
		.. tt(S("Use: vanish for 12 seconds; monsters lose your trail unless they're right beside you")) .. "\n"
		.. C("#aaaaaa", S("Recharges in 45 seconds")),
	_doc_items_longdesc = S("A tuft of the Prowler's fur. Nobody ever saw it coming, and now nobody sees you."),
	inventory_image = tex("shadowpaw_charm"),
	stack_max = 1,
	groups = {tool = 1, hb_reward = 1},
	on_use = on_use,
	on_secondary_use = on_secondary_use,
	on_place = on_place,
})
hb.rechargeable[CHARM] = true

local mob_class = mcl_mobs.mob_class
local orig_allowed = mob_class.attack_player_allowed

function mob_class:attack_player_allowed(player)
	if not orig_allowed(self, player) then
		return false
	end
	local t = shadow_until[player:get_player_name()]
	if t and core.get_us_time() < t then
		local p = self.object:get_pos()
		if p and vector.distance(p, player:get_pos()) > (self._hb_boss and 6 or 3) then
			return false
		end
	end
	return true
end

core.register_on_leaveplayer(function(player)
	shadow_until[player:get_player_name()] = nil
end)
