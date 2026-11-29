-- Rattleshanks' rewards: Rattleshanks' Quiver (every bow or crossbow
-- shot looses two extra arrows, like Multishot), Bone Meal Sack (bone
-- meal for a whole 7x7 patch at once).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local tex, tt = hb.item_tex, hb.item_tt

local QUIVER = M .. "sovereign_quiver"
local SACK = M .. "bone_meal_sack"
core.register_alias(M .. "ossuary_staff", SACK)
-- The old bone walls crumble away.
core.register_alias(M .. "bone_wall", "air")

------------------------------------------------------------------------
-- Rattleshanks' Quiver.
------------------------------------------------------------------------

core.register_craftitem(QUIVER, {
	description = S("Rattleshanks' Quiver") .. "\n"
		.. tt(S("While carried: every bow and crossbow shot fires two extra arrows")),
	_doc_items_longdesc = S("Rattleshanks' quiver is rigged to nock three arrows at once, like Multishot. The two extras are bone splinters that break where they land."),
	inventory_image = tex("sovereign_quiver"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

local function rotate_y(v, a)
	local c, s = math.cos(a), math.sin(a)
	return vector.new(v.x * c - v.z * s, v.y, v.x * s + v.z * c)
end

local SPREAD = math.rad(8)

-- Wraps a mcl_bows shooting function; the extras can't be picked up.
local function with_volley(orig)
	return function(arrow_item, pos, dir, yaw, shooter, ...)
		local obj = orig(arrow_item, pos, dir, yaw, shooter, ...)
		if shooter and type(shooter) ~= "string" and shooter.is_player and shooter:is_player()
			and hb.carrying(shooter, QUIVER) then
			local args = {...}
			-- args: power/speed, damage, is_critical, bow_stack, collectable
			for _, a in ipairs({-SPREAD, SPREAD}) do
				orig(arrow_item, pos, rotate_y(dir, a), yaw - a, shooter, args[1], args[2], args[3], args[4], false)
			end
		end
		return obj
	end
end

core.register_on_mods_loaded(function()
	local bows = rawget(_G, "mcl_bows")
	if not bows then
		return
	end
	if bows.shoot_arrow then
		bows.shoot_arrow = with_volley(bows.shoot_arrow)
	end
	if bows.shoot_arrow_crossbow then
		bows.shoot_arrow_crossbow = with_volley(bows.shoot_arrow_crossbow)
	end
end)

------------------------------------------------------------------------
-- Bone Meal Sack.
------------------------------------------------------------------------

local SACK_USES = 150
local SACK_RADIUS = 3

-- Solid blocks that spread plants (grass, moss, nylium) only get it
-- where you aim; plants and crops get it everywhere in the patch.
local function spreads(def)
	return def.walkable and (def.drawtype == nil or def.drawtype == "normal")
end

local function fertilize(itemstack, user, pointed)
	if not user or not user:is_player() or not pointed or pointed.type ~= "node" then
		return itemstack
	end
	local name = user:get_player_name()
	local center = pointed.under
	local meal = ItemStack("mcl_bone_meal:bone_meal 64")
	local grown = 0
	for dx = -SACK_RADIUS, SACK_RADIUS do
		for dz = -SACK_RADIUS, SACK_RADIUS do
			for dy = -1, 1 do
				local p = vector.offset(center, dx, dy, dz)
				local node = core.get_node(p)
				local def = core.registered_nodes[node.name]
				local aimed = dx == 0 and dy == 0 and dz == 0
				if def and def._on_bone_meal and (aimed or not spreads(def))
					and not core.is_protected(p, name) then
					local pt = {type = "node", under = p, above = vector.offset(p, 0, 1, 0)}
					local ok, res = pcall(def._on_bone_meal, meal, user, pt, p, node)
					if ok and res ~= false then
						grown = grown + 1
						if rawget(_G, "mcl_bone_meal") then
							mcl_bone_meal.add_bone_meal_particle(p)
						end
					end
				end
			end
		end
	end
	if grown == 0 then
		hb.actionbar(user, S("Nothing here will grow."), "gray")
		return itemstack
	end
	hb.sound("default_grass_footstep", center, 1, 1, 16)
	if not core.is_creative_enabled(name) then
		itemstack:add_wear_by_uses(SACK_USES)
	end
	return itemstack
end

core.register_tool(SACK, {
	description = S("Bone Meal Sack") .. "\n"
		.. tt(S("Use on the ground: bone meal everything in a 7x7 patch")) .. "\n"
		.. tt(S("@1 uses", SACK_USES)),
	_doc_items_longdesc = S("Rattleshanks kept a whole sack of bone meal. Enough for a great many gardens, if you scatter it by the handful."),
	inventory_image = tex("bone_meal_sack"),
	stack_max = 1,
	groups = {tool = 1, hb_reward = 1},
	on_place = function(itemstack, user, pointed)
		local rc = mcl_util.call_on_rightclick(itemstack, user, pointed)
		return rc or fertilize(itemstack, user, pointed)
	end,
})
