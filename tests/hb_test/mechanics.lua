-- Tests for each boss's special way to win, and for the rewards.
-- Loaded by init.lua, which passes in its helpers as T.

return function(T)
	local hb = mcla_hidden_bosses
	local M = T.M
	local CENTER = T.CENTER
	local tests = {}

	local function spawn_boss(key, offset)
		T.clear()
		T.home()
		T.wait(0.3)
		local spec = hb.registered_bosses[M .. key]
		local pos = vector.add(CENTER, offset or vector.new(8, 0.5, 0))
		core.add_entity(pos, spec.name, core.serialize({
			_hb_state = "awaken", _hb_provoker = "tester", _hb_from = spec.animal,
		}))
		T.wait(hb.GROW_TIME + 0.6)
		return T.find(spec.name, CENTER, 40)
	end

	local function wield(item)
		local p = T.player()
		p:get_inventory():set_stack("main", p:get_wield_index(), ItemStack(item))
	end

	-- Damage from the tester of mcl type `typ`; returns health lost.
	local function damage(boss, amount, typ)
		local p = T.player()
		local reason = {type = typ or "player", direct = p, source = p}
		mcl_damage.finish_reason(reason)
		local h = boss.health
		mcl_util.deal_damage(boss.object, amount, reason)
		return h - boss.health
	end

	local function beside(boss)
		local pos = boss.object:get_pos()
		T.player():set_pos(vector.offset(pos, -(boss._hb_half + 1.2), 0, 0))
	end

	local function poll(seconds, cond)
		local t = 0
		while t < seconds do
			if cond() then
				return true
			end
			T.wait(0.2)
			t = t + 0.2
		end
		return cond()
	end

	function tests.sheep()
		local b = spawn_boss("sheep")
		if not T.check(b, "sheep boss ready") then
			return
		end
		local lost = damage(b, 10)
		T.check(math.abs(lost - 1.5) < 0.3, "woolly sheep: 10 damage deals ~1.5 (%.2f)", lost)
		wield("mcl_tools:shears")
		local inv = T.player():get_inventory()
		inv:remove_item("main", "mcl_wool:white 999")
		for _ = 1, 4 do
			beside(b)
			b:on_rightclick(T.player())
			T.wait(0.7)
		end
		T.check(b._hb_wool == 0, "four shears strip all wool (left %s)", tostring(b._hb_wool))
		T.check(b.object:get_properties().textures[1] == "blank.png", "shorn sheep shows no fur")
		-- Hit from solid ground: a falling player lands critical hits.
		T.home()
		T.wait(0.8)
		lost = damage(b, 10)
		T.check(math.abs(lost - 15) < 0.5, "shorn sheep: 10 damage deals ~15 (%.2f)", lost)
		-- The tester stood beside it and may have picked some up.
		local found = T.items_near(CENTER, 40)
		local wool = (found["mcl_wool:white"] or 0)
		for _, stack in ipairs(inv:get_list("main")) do
			if stack:get_name() == "mcl_wool:white" then
				wool = wool + stack:get_count()
			end
		end
		T.check(wool >= 6, "shearing drops wool (%d)", wool)
		wield("")
	end

	function tests.pig()
		local b = spawn_boss("pig")
		if not T.check(b, "pig boss ready") then
			return
		end
		local maxhp = b.object:get_properties().hp_max
		b.health = maxhp - 120
		local h0 = b.health
		local pos = b.object:get_pos()
		local food = core.add_item(vector.offset(pos, 0, 0.5, -4), "mcl_mobitems:cooked_beef 3")
		T.check(poll(8, function() return not food:is_valid() end), "Grubgulp goes for dropped food")
		T.check(b.health > h0, "eating food heals it (%.1f -> %.1f)", h0, b.health)
		pos = b.object:get_pos()
		local foul = core.add_item(vector.offset(pos, 0, 0.5, 4), "mcl_mobitems:rotten_flesh")
		T.check(poll(8, function() return not foul:is_valid() end), "it eats rotten flesh too")
		T.check(hb.stunned(b) and b._hb_sick, "foul food makes it gag (stun %.1f)", b._hb_stun or 0)
		local lost = damage(b, 10)
		T.check(math.abs(lost - 30) < 1, "gagging Grubgulp: 10 damage deals ~30 (%.2f)", lost)
	end

	function tests.mooshroom()
		local b = spawn_boss("mooshroom")
		if not T.check(b, "mooshroom boss ready") then
			return
		end
		local lost = damage(b, 10)
		T.check(math.abs(lost - 4) < 0.3, "fungal flesh: 10 damage deals ~4 (%.2f)", lost)
		mcl_burning.set_on_fire(b.object, 10)
		lost = damage(b, 10)
		T.check(math.abs(lost - 22) < 0.5, "burning Mumblecap: 10 damage deals ~22 (%.2f)", lost)
		mcl_burning.extinguish(b.object)
		-- Regeneration on mycelium.
		local p = vector.round(vector.offset(b.object:get_pos(), 0, -0.5, 0))
		core.set_node(p, {name = "mcl_core:mycelium"})
		local maxhp = b.object:get_properties().hp_max
		b.health = maxhp - 50
		local h0 = b.health
		hb.stun(b, 3)
		T.wait(2.5)
		T.check(b.health > h0, "it regenerates on mycelium (%.1f -> %.1f)", h0, b.health)
	end

	function tests.chicken()
		local b = spawn_boss("chicken")
		if not T.check(b, "chicken boss ready") then
			return
		end
		hb.force_ability(b, "skyborne", T.player(), b.object:get_pos())
		T.wait(1.5)
		T.check(b._hb_air, "Henrietta takes off")
		T.check(b.object:get_pos().y > CENTER.y + 2, "it is in the air (y %.1f)", b.object:get_pos().y)
		local lost = damage(b, 10)
		T.check(math.abs(lost - 2) < 0.3, "airborne: melee 10 deals ~2 (%.2f)", lost)
		lost = damage(b, 4, "arrow")
		T.check(math.abs(lost - 6) < 0.3, "airborne: arrow 4 deals ~6 (%.2f)", lost)
		for _ = 1, 3 do
			damage(b, 4, "arrow")
		end
		T.wait(0.3)
		T.check(not b._hb_air and hb.stunned(b), "four arrow hits clip its wings and stun it")
		T.wait(2)
		T.check(b.object:get_pos().y < CENTER.y + 1.5, "it crashes to the ground (y %.1f)", b.object:get_pos().y)
	end

	function tests.rabbit()
		local b = spawn_boss("rabbit", vector.new(16, 0.5, 0))
		if not T.check(b, "rabbit boss ready") then
			return
		end
		hb.force_ability(b, "burrow", T.player(), b.object:get_pos())
		T.wait(1.1)
		local mound = hb.rt(b).mound
		T.check(b._hb_burrowed and mound and mound:is_valid(), "King Dunderthump burrows under a mound")
		T.check(not b.object:get_properties().pointable, "it can't be hit while burrowed")
		if not mound or not mound:is_valid() then
			return
		end
		mound:punch(T.player(), 1.0, {full_punch_interval = 1.0, damage_groups = {fleshy = 1}}, nil)
		T.wait(0.3)
		T.check(b._hb_burrowed, "punching the mound bare-handed does nothing")
		wield("mcl_tools:shovel_iron")
		mound:punch(T.player(), 1.0, {full_punch_interval = 1.0, damage_groups = {fleshy = 1}}, nil)
		T.wait(0.4)
		T.check(not b._hb_burrowed and hb.stunned(b), "a shovel digs it out, dazed")
		T.check(b.object:get_properties().is_visible, "it is visible again")
		local lost = damage(b, 10)
		T.check(math.abs(lost - 30) < 1, "dazed King: 10 damage deals ~30 (%.2f)", lost)
		wield("")
	end

	function tests.horse()
		local b = spawn_boss("horse", vector.new(14, 0.5, 0))
		if not T.check(b, "horse boss ready") then
			return
		end
		hb.force_ability(b, "gallop", T.player(), b.object:get_pos())
		T.check(poll(6, function() return b._hb_winded end), "Thunderflank is winded after a gallop")
		beside(b)
		b:on_rightclick(T.player())
		T.check(b._hb_state == "rodeo", "using a winded Thunderflank starts the rodeo")
		T.check(T.player():get_attach() == b.object, "the tester rides it")
		local orig = hb.get_controls
		hb.get_controls = function()
			local r = b._hb_rodeo
			local ctrl = {}
			if r and r.cue and r.cue_t > 0.25 then
				ctrl[r.cue] = true
			end
			return ctrl
		end
		local where
		T.check(poll(20, function()
			where = b.object:get_pos() or where
			return not b.object:is_valid()
		end), "answering every cue tames it")
		hb.get_controls = orig
		T.check(T.player():get_attach() == nil, "the rider is set down")
		local horse = T.find("mobs_mc:horse", CENTER, 100)
		T.check(horse and horse.tamed and horse.owner == "tester", "a tamed horse owned by the tester appears")
		if horse then
			T.check(horse.movement_speed >= 8 and horse.jump_height >= 21,
				"the tamed horse is fast (%.1f) and jumps high (%.1f)", horse.movement_speed, horse.jump_height)
		end
		local found = T.items_near(where or CENTER, 14)
		T.check(found[M .. "stormcaller_horseshoe"] and found[M .. "windswept_mane"], "taming drops the rewards")
	end

	function tests.llama()
		local b = spawn_boss("llama", vector.new(12, 0.5, 0))
		if not T.check(b, "llama boss ready") then
			return
		end
		local lost = damage(b, 10)
		T.check(math.abs(lost - 2.5) < 0.3, "woolly Gobsnoot: 10 damage deals ~2.5 (%.2f)", lost)
		hb.stun(b, 0.1)
		T.wait(0.3)
		local p = T.player()
		local mouth = hb.mouth_pos(b, b.object:get_pos(), 0.9)
		local aim = vector.offset(p:get_pos(), 0, 1, 0)
		local obj = hb.launch("great_gob", mouth, vector.multiply(vector.direction(mouth, aim), 11), b.object, {target = p})
		T.wait(0.3)
		local h0 = b.health
		obj:punch(p, 1.0, {full_punch_interval = 1.0, damage_groups = {fleshy = 1}}, nil)
		T.check(obj:get_luaentity() and obj:get_luaentity().deflected, "punching the Great Gob deflects it")
		T.check(poll(3, function() return hb.stunned(b) end), "the returned gob stuns Gobsnoot")
		T.check(h0 - b.health >= 39, "and hits it hard (%.1f)", h0 - b.health)
	end

	function tests.cow()
		T.clear()
		T.home()
		-- A stone wall between the cow and the tester.
		for z = -7, 7 do
			for y = 0, 7 do
				core.set_node(vector.new(4, CENTER.y + y, z), {name = "mcl_core:stone"})
			end
		end
		local b = spawn_boss("cow", vector.new(-10, 0.5, 0))
		if not T.check(b, "cow boss ready") then
			return
		end
		T.player():set_pos(vector.offset(CENTER, 9, 0, 0))
		hb.force_ability(b, "stampede", T.player(), b.object:get_pos())
		T.check(poll(6, function() return hb.stunned(b) end), "a stampede into stone stuns Bellowmoo")
		T.check(core.get_node(vector.new(4, CENTER.y + 2, 0)).name == "mcl_core:stone", "the stone wall holds")
		for z = -7, 7 do
			for y = 0, 7 do
				core.set_node(vector.new(4, CENTER.y + y, z), {name = "air"})
			end
		end
		-- Wood breaks instead.
		for z = -7, 7 do
			for y = 0, 7 do
				core.set_node(vector.new(4, CENTER.y + y, z), {name = "mcl_trees:wood_oak"})
			end
		end
		b._hb_stun = 0
		b._hb_cd = {}
		b.object:set_pos(vector.offset(CENTER, -10, 0.5, 0))
		T.wait(0.3)
		hb.force_ability(b, "stampede", T.player(), b.object:get_pos())
		T.wait(3.5)
		local broken = core.get_node(vector.new(4, CENTER.y + 2, 0)).name ~= "mcl_trees:wood_oak"
		T.check(broken, "a stampede smashes through a wooden wall")
		T.check(not hb.stunned(b) or b._hb_stun < 4, "and wood does not stun it")
		for z = -7, 7 do
			for y = 0, 7 do
				core.set_node(vector.new(4, CENTER.y + y, z), {name = "air"})
			end
		end
	end

	-- Can a walking boss get through trees, a wall and a hill to reach
	-- a player? Builds the course, waits, reports the closest approach.
	local function build_course(set)
		for z = -12, 12 do
			for x = -7, 7 do
				for y = 0, 8 do
					core.set_node(vector.new(x, CENTER.y + y, z), {name = "air"})
				end
			end
		end
		if not set then
			return
		end
		for z = -12, 12 do
			for x = -7, -3 do
				local trunk = (x % 2 == 0 and z % 3 == 0)
				for y = 0, 5 do
					local name = trunk and "mcl_trees:tree_oak" or (y >= 2 and "mcl_trees:leaves_oak" or "air")
					core.set_node(vector.new(x, CENTER.y + y, z), {name = name})
				end
			end
			for y = 0, 2 do
				core.set_node(vector.new(1, CENTER.y + y, z), {name = "mcl_core:cobble"})
				core.set_node(vector.new(2, CENTER.y + y, z), {name = "mcl_core:cobble"})
			end
			for x = 5, 7 do
				for y = 0, 7 - x do
					core.set_node(vector.new(x, CENTER.y + y, z), {name = "mcl_core:dirt"})
				end
			end
		end
	end

	function tests.obstacles()
		for _, key in ipairs(core.settings:get("hb_test_obstacles") and core.settings:get("hb_test_obstacles"):split(",") or {"cow", "pig", "sheep", "mooshroom", "rabbit", "horse"}) do
			T.clear()
			local t0 = core.get_us_time()
			build_course(true)
			T.log("INFO building the course took %d ms", (core.get_us_time() - t0) / 1000)
			local spec = hb.registered_bosses[M .. key]
			local start = vector.offset(CENTER, -15, 0.5, 0)
			core.add_entity(start, spec.name, core.serialize({
				_hb_state = "awaken", _hb_provoker = "tester", _hb_from = spec.animal,
			}))
			local goal = vector.offset(CENTER, 13, 0, 0)
			T.player():set_pos(goal)
			T.wait(hb.GROW_TIME + 0.3)
			local b = T.find(spec.name, CENTER, 40)
			local best = 999
			for _ = 1, 125 do
				T.wait(0.2)
				if not b or not b.object:is_valid() then
					break
				end
				T.player():set_pos(goal)
				local d = hb.hdist(b.object:get_pos(), goal) - b._hb_half
				best = math.min(best, d)
				if best < 3 then
					break
				end
			end
			T.check(best < 3, "%s gets through trees, a cobblestone wall and a hill (closest %.1f)", key, best)
		end
		T.clear()
		build_course(false)
	end

	function tests.items()
		T.clear()
		T.home()
		T.wait(0.3)
		local p = T.player()
		local inv = p:get_inventory()
		local pointed = {type = "nothing"}
		local function def(name)
			return core.registered_items[M .. name]
		end
		for _, name in ipairs({"strength", "resistance", "poison", "regeneration", "absorption"}) do
			mcl_potions.clear_effect(p, name)
		end

		local horn = def("behemoth_horn").on_use(ItemStack(M .. "behemoth_horn"), p, pointed)
		T.check(mcl_potions.has_effect(p, "strength") and mcl_potions.has_effect(p, "resistance"),
			"Bellowmoo's Horn grants Strength and Resistance")
		T.check(horn:get_wear() > 0, "the horn starts recharging")

		hb.effect(p, "poison", 1, 20)
		local milk = core.do_item_eat(0, M .. "everflowing_milk", ItemStack(M .. "everflowing_milk"), p, pointed)
		T.check(not mcl_potions.has_effect(p, "poison"), "Everflowing Milk clears effects")
		T.check(milk:get_name() == M .. "everflowing_milk", "and the bucket stays full")

		inv:add_item("main", M .. "golden_fleece")
		T.check(mcl_damage.run_modifiers(p, 10, {type = "fall", flags = {}}) == 0, "the Golden Fleece cancels fall damage")
		inv:remove_item("main", M .. "golden_fleece")
		T.check(mcl_damage.run_modifiers(p, 10, {type = "fall", flags = {}}) > 0, "fall damage returns without it")

		core.do_item_eat(10, nil, ItemStack(M .. "golden_truffle"), p, pointed)
		T.check(mcl_potions.get_effect_level(p, "strength") == 2 and mcl_potions.has_effect(p, "absorption"),
			"the Golden Truffle gives Strength II and Absorption")

		hb.effect(p, "poison", 1, 20)
		core.do_item_eat(10, "mcl_core:bowl", ItemStack(M .. "sporemother_stew"), p, pointed)
		T.check(not mcl_potions.has_effect(p, "poison") and mcl_potions.has_effect(p, "regeneration"),
			"Mumblecap Stew cures poison and regenerates")

		inv:add_item("main", M .. "hind_foot")
		inv:add_item("main", M .. "windswept_mane")
		T.wait(1.2)
		T.check(playerphysics.get_physics_factor(p, "jump", M .. "hind_foot:jump") == 1.4, "Dunderthump's Hind Foot boosts jumping")
		T.check(playerphysics.get_physics_factor(p, "speed", M .. "windswept_mane:speed") == 1.25, "the Windswept Mane boosts speed")
		inv:remove_item("main", M .. "hind_foot")
		inv:remove_item("main", M .. "windswept_mane")
		T.wait(1.2)
		T.check(playerphysics.get_physics_factor(p, "jump", M .. "hind_foot:jump") == nil, "carried items stop working when dropped")

		local function projectiles(kind)
			local n = 0
			for _, ent in pairs(core.luaentities) do
				if ent._hb_projectile and ent.kind == kind then
					n = n + 1
				end
			end
			return n
		end
		def("spore_bomb").on_use(ItemStack(M .. "spore_bomb 2"), p, pointed)
		def("thunder_egg").on_use(ItemStack(M .. "thunder_egg 2"), p, pointed)
		def("spitfire_gourd").on_use(ItemStack(M .. "spitfire_gourd"), p, pointed)
		T.check(projectiles("spore_bomb") == 1 and projectiles("thunder_egg") == 1 and projectiles("player_gob") == 1,
			"Spore Bomb, Thunder Egg and Spitfire Gourd launch projectiles")

		local snout = def("truffle_snout").on_use(ItemStack(M .. "truffle_snout"), p, pointed)
		T.check(snout:get_wear() > 0, "the Truffle Snout sniffs and recharges")
		-- Lightning in a sealed room: mcl_weather cancels
		-- mcl_lightning.strike wherever rain can't fall (dry biomes, indoors,
		-- underground, the Nether), which broke the horseshoe.
		local spot = vector.offset(CENTER, 0, 0, 12)
		local function room(node)
			for x = -4, 4 do
				for y = 0, 6 do
					for z = -4, 4 do
						if math.abs(x) == 4 or math.abs(z) == 4 or y == 6 then
							core.set_node(vector.offset(spot, x, y, z), {name = node})
						end
					end
				end
			end
		end
		room("mcl_core:stone")
		p:set_pos(vector.offset(spot, 0, 0, -3))
		p:set_velocity(vector.zero())
		T.wait(0.8)
		local golem = core.add_entity(vector.offset(spot, 0, 0.5, 2), "mobs_mc:iron_golem")
		T.wait(0.5)
		local gent = golem and golem:get_luaentity()
		if T.check(gent ~= nil, "a lightning target spawns") then
			local h0 = gent.health
			if rawget(_G, "mcl_lightning") then
				mcl_lightning.strike(golem:get_pos())
				T.log("INFO mcl_lightning.strike in a sealed room dealt %.1f", h0 - gent.health)
			end
			h0 = gent.health
			T.aim(golem:get_pos(), 1.3)
			local shoe = def("stormcaller_horseshoe").on_use(ItemStack(M .. "stormcaller_horseshoe"), p, pointed)
			T.check(h0 - gent.health >= 11, "the Stormcaller Horseshoe strikes in a sealed room (%.1f damage)", h0 - gent.health)
			T.check(shoe:get_wear() > 0, "and recharges")
			golem:remove()
		end
		room("air")
		for _, fire in ipairs(core.find_nodes_in_area(vector.offset(spot, -4, 0, -4), vector.offset(spot, 4, 6, 4), {"group:fire"})) do
			core.remove_node(fire)
		end
		T.home()
		T.wait(0.5)
		local maul = def("ramhorn_maul").on_secondary_use(ItemStack(M .. "ramhorn_maul"), p, pointed)
		T.check(maul:get_wear() > 0, "the Ramhorn Maul dashes and recharges")

		def("saddlebag").on_secondary_use(ItemStack(M .. "saddlebag"), p, pointed)
		local bag = core.get_inventory({type = "detached", name = hb.modname .. "_saddlebag_tester"})
		T.check(bag and bag:get_size("main") == 27, "the Saddlebag opens 27 slots")
		core.close_formspec("tester", hb.modname .. ":saddlebag")
		T.wait(3)
	end

	return tests
end
