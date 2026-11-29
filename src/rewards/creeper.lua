-- Sizzlebottom's rewards: Blastproof Hide (explosions barely hurt you),
-- Mining Charges (throw one: it blasts out a ball of rock and drops it
-- all as if mined with a diamond pickaxe, without hurting you).

local hb = mcla_hidden_bosses
local S = hb.S
local M = hb.modname .. ":"
local tex, tt = hb.item_tex, hb.item_tt

local HIDE = M .. "blastproof_hide"
local CHARGE = M .. "mining_charge"
local RADIUS = 2.5
local MAX_HARDNESS = 10 -- stone, ores, deepslate; not obsidian

------------------------------------------------------------------------
-- Blastproof Hide.
------------------------------------------------------------------------

core.register_craftitem(HIDE, {
	description = S("Blastproof Hide") .. "\n" .. tt(S("While carried: explosions deal you 85% less damage")),
	_doc_items_longdesc = S("A scrap of Sizzlebottom's hide. It has been through more explosions than anything else alive."),
	inventory_image = tex("blastproof_hide"),
	stack_max = 1,
	groups = {hb_reward = 1},
})

mcl_damage.register_modifier(function(obj, damage, reason)
	if reason.flags and reason.flags.is_explosion and obj:is_player() and hb.carries(obj, HIDE) then
		return damage * 0.15
	end
	return damage
end, 50)

------------------------------------------------------------------------
-- Mining Charge.
------------------------------------------------------------------------

local function mineable(pos, node, who, digger)
	local def = core.registered_nodes[node.name]
	if not def or node.name == "air" or def.liquidtype ~= "none" or not def.diggable then
		return false
	end
	local g = def.groups or {}
	if g.unbreakable or g.indestructible or g.container or g.door or g.bed then
		return false
	end
	local hardness = def._mcl_hardness or 0
	if hardness < 0 or hardness > MAX_HARDNESS or (def._mcl_blast_resistance or 0) >= 1200 then
		return false
	end
	if core.is_protected(pos, who) then
		return false
	end
	if def.can_dig then
		local ok, allowed = pcall(def.can_dig, pos, digger)
		if not ok or not allowed then
			return false
		end
	end
	return true
end

local function detonate(pos, thrower)
	local digger = thrower and thrower:is_valid() and thrower:is_player() and thrower or nil
	local who = digger and digger:get_player_name() or ""
	local c = vector.round(pos)
	local r = math.ceil(RADIUS)
	local drops = {}
	local n = 0
	for x = -r, r do
		for y = -r, r do
			for z = -r, r do
				local p = vector.offset(c, x, y, z)
				if x * x + y * y + z * z <= RADIUS * RADIUS then
					local node = core.get_node(p)
					if mineable(p, node, who, digger) then
						for _, item in ipairs(core.get_node_drops(node, "mcl_tools:pick_diamond")) do
							local name = ItemStack(item):get_name()
							drops[name] = (drops[name] or 0) + ItemStack(item):get_count()
						end
						core.remove_node(p)
						n = n + 1
					end
				end
			end
		end
	end
	for x = -r, r do
		for z = -r, r do
			core.check_for_falling(vector.offset(c, x, r + 1, z))
		end
	end
	for name, count in pairs(drops) do
		local stack = ItemStack(name)
		local max = stack:get_stack_max()
		while count > 0 do
			local k = math.min(count, max)
			core.add_item(vector.offset(c, (math.random() - 0.5), 0, (math.random() - 0.5)), name .. " " .. k)
			count = count - k
		end
	end
	hb.blast(pos, 3, 8, thrower, {except = thrower, gain = 1, pitch = 1.2})
	return n
end

hb.register_projectile("mining_charge", {
	visual = "sprite",
	textures = {tex("mining_charge")},
	visual_size = {x = 0.4, y = 0.4},
	gravity = 18,
	lifetime = 12,
	on_step = function(self, dtime, pos)
		local d = self.data
		if not d.fuse then
			return false
		end
		d.fuse = d.fuse - dtime
		hb.burst(pos, {texture = "mcl_particles_smoke.png", amount = 1, radius = 0.1, speed = 0.4, size = 1.5, life = 0.4})
		if d.fuse <= 0 then
			detonate(pos, self.owner)
			return true
		end
		return false
	end,
	on_hit_object = function(self, obj, pos)
		detonate(pos, self.owner)
		return true
	end,
	on_hit_node = function(self, npos, node, hit)
		if not self.data.fuse then
			self.data.fuse = 1.5
			self.object:set_velocity(vector.zero())
			self.object:set_acceleration(vector.zero())
			self.object:set_pos(hit)
			hb.sound("tnt_ignite", hit, 0.8, 1.3, 16)
		end
		return false
	end,
})

hb.mining_charge_detonate = detonate

local throw = hb.throw_item("mining_charge", 18)

core.register_craftitem(CHARGE, {
	description = S("Mining Charge") .. "\n"
		.. tt(S("Throw: sticks where it lands and blasts out the rock around it")) .. "\n"
		.. tt(S("Drops everything as if mined; never hurts you")),
	_doc_items_longdesc = S("A wad of Sizzlebottom's gunpowder, packed tight. It hollows out stone and ore and leaves the loot behind."),
	inventory_image = tex("mining_charge"),
	stack_max = 16,
	groups = {hb_reward = 1},
	on_use = throw,
	on_secondary_use = throw,
	on_place = function(itemstack, user, pointed)
		local rc = mcl_util.call_on_rightclick(itemstack, user, pointed)
		return rc or throw(itemstack, user)
	end,
})
