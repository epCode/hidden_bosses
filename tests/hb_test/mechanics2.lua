-- Tests for the second wave of bosses (wolf, polar bear, cat, zombie,
-- skeleton, creeper, spider, enderman, witch, slime) and their rewards.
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

	local function damage(boss, amount, typ)
		local p = T.player()
		local reason = {type = typ or "player", direct = p, source = p}
		mcl_damage.finish_reason(reason)
		local h = boss.health
		mcl_util.deal_damage(boss.object, amount, reason)
		return h - boss.health
	end

	local function near(a, b, tol)
		return math.abs(a - b) < (tol or 0.5)
	end

	local function poll(seconds, cond)
		local t = 0
		while t < seconds do
			if cond() then
				return true
			end
			T.wait(0.1)
			t = t + 0.1
		end
		return cond()
	end

	-- Put the tester `dist` nodes from the boss in direction `dir`, on the
	-- arena floor.
	local function stand(boss, dir, dist)
		local pos = boss.object:get_pos()
		local p = vector.add(pos, vector.multiply(dir, boss._hb_half + (dist or 1.5)))
		p.y = CENTER.y
		T.player():set_pos(p)
		T.player():set_velocity(vector.zero())
	end

	local function unstun(boss)
		boss._hb_stun = 0
		hb.release(boss)
	end

	local function count_entities(name, pos, r)
		local n = 0
		for obj in core.objects_inside_radius(pos, r) do
			local ent = obj:get_luaentity()
			if ent and ent.name == name then
				n = n + 1
			end
		end
		return n
	end

	------------------------------------------------------------------------

	function tests.wolf()
		local b = spawn_boss("wolf")
		if not T.check(b, "wolf boss ready") then
			return
		end
		T.check(hb.alive_minions(b) >= 2, "Greyfang calls its pack on waking (%d)", hb.alive_minions(b))
		local lost = damage(b, 10)
		T.check(near(lost, 2.5, 0.3), "with its pack alive, 10 damage deals ~2.5 (%.2f)", lost)
		for _, obj in ipairs(hb.rt(b).minions or {}) do
			if obj:is_valid() then
				local p = T.player()
				local r = {type = "player", direct = p, source = p}
				mcl_damage.finish_reason(r)
				mcl_util.deal_damage(obj, 100, r)
			end
		end
		T.check(poll(3, function() return hb.stunned(b) end), "killing the pack leaves Greyfang dazed")
		lost = damage(b, 10)
		T.check(near(lost, 25, 1), "dazed Greyfang: 10 damage deals ~25 (%.2f)", lost)
	end

	function tests.polar_bear()
		local b = spawn_boss("polar_bear")
		if not T.check(b, "polar bear boss ready") then
			return
		end
		local pos = b.object:get_pos()
		b:set_yaw(hb.dir_to_yaw(vector.new(-1, 0, 0)))
		stand(b, vector.new(-1, 0, 0))
		local lost = damage(b, 10)
		T.check(near(lost, 3, 0.4), "from the front, 10 damage deals ~3 (%.2f)", lost)
		stand(b, vector.new(1, 0, 0))
		b:set_yaw(hb.dir_to_yaw(vector.new(-1, 0, 0)))
		lost = damage(b, 10)
		T.check(near(lost, 22, 0.6), "from behind, 10 damage deals ~22 (%.2f)", lost)
		for _ = 1, 3 do
			b:set_yaw(hb.dir_to_yaw(vector.new(-1, 0, 0)))
			damage(b, 1)
		end
		T.check(poll(1, function() return hb.stunned(b) end), "four blows to the back stagger the Frostmaw")
		T.home()
		unstun(b)
		hb.force_ability(b, "frost_breath", T.player(), pos)
		T.check(poll(4, function() return mcl_potions.has_effect(T.player(), "slowness") end),
			"its frost breath slows")
	end

	function tests.cat()
		local b = spawn_boss("cat")
		if not T.check(b, "cat boss ready") then
			return
		end
		local lost = damage(b, 10)
		T.check(near(lost, 3.5, 0.3), "nimble Prowler: 10 damage deals ~3.5 (%.2f)", lost)
		-- A cast fishing line flying past it.
		local center = vector.offset(b.object:get_pos(), 0, b.collisionbox[5] * 0.5, 0)
		local bobber = core.add_entity(vector.offset(center, -(b._hb_half + 1), 0, 0), "mcl_fishing:flying_bobber_entity")
		local bent = bobber and bobber:get_luaentity()
		if bent then
			bent._thrower = "tester"
		end
		T.check(poll(1, function() return hb.stunned(b) and b._hb_playing end), "a fishing bobber distracts the Prowler")
		lost = damage(b, 10)
		T.check(near(lost, 25, 1), "distracted Prowler: 10 damage deals ~25 (%.2f)", lost)
		if bobber and bobber:is_valid() then
			bobber:remove()
		end
		unstun(b)
		hb.rt(b).bobber_cd = 30
		hb.force_ability(b, "stalk", T.player(), b.object:get_pos())
		T.wait(0.3)
		T.check(not b.object:get_properties().is_visible, "stalking, it turns invisible")
		damage(b, 2)
		T.check(b.object:get_properties().is_visible and hb.stunned(b), "a blow unmasks it")
	end

	function tests.zombie()
		local b = spawn_boss("zombie")
		if not T.check(b, "zombie boss ready") then
			return
		end
		hb.stun(b, 0.05)
		T.wait(0.2)
		stand(b, vector.new(-1, 0, 0), 1)
		local pos = b.object:get_pos()
		T.aim(pos, b.collisionbox[5] * 0.35)
		local lost = damage(b, 10)
		T.check(near(lost, 3.5, 0.3), "a body blow: 10 damage deals ~3.5 (%.2f)", lost)
		T.aim(pos, b.collisionbox[5] * 0.9)
		lost = damage(b, 10)
		T.check(near(lost, 30, 1), "a headshot: 10 damage deals ~30 (%.2f)", lost)
		damage(b, 1)
		damage(b, 1)
		T.check(poll(1, function() return hb.stunned(b) end), "three headshots make the Colossus reel")
		-- An arrow in the head.
		unstun(b)
		hb.rt(b).headshots = {}
		local arrow = core.add_entity(vector.offset(pos, 0, b.collisionbox[5] * 0.92, 0), "mcl_bows:arrow_entity")
		if arrow then
			local p = T.player()
			local r = {type = "arrow", direct = arrow, source = p}
			mcl_damage.finish_reason(r)
			local h = b.health
			mcl_util.deal_damage(b.object, 4, r)
			T.check(near(h - b.health, 12, 0.6), "an arrow to the head deals 300%% (%.2f)", h - b.health)
			arrow:remove()
		end
	end

	function tests.skeleton()
		local b = spawn_boss("skeleton", vector.new(12, 0.5, 0))
		if not T.check(b, "skeleton boss ready") then
			return
		end
		local lost = damage(b, 10)
		T.check(near(lost, 3, 0.3), "bones turn blows: 10 damage deals ~3 (%.2f)", lost)
		hb.force_ability(b, "great_draw", T.player(), b.object:get_pos())
		T.wait(0.2)
		T.check(b._hb_drawing, "the Bone Sovereign draws its great bow")
		lost = damage(b, 10)
		T.check(near(lost, 16, 0.5), "while it draws, 10 damage deals ~16 (%.2f)", lost)
		damage(b, 10)
		T.check(poll(1, function() return hb.stunned(b) end), "breaking the draw staggers it")
		T.check(not b._hb_drawing, "and the shot is lost")
	end

	function tests.creeper()
		local b = spawn_boss("creeper")
		if not T.check(b, "creeper boss ready") then
			return
		end
		local lost = damage(b, 10)
		T.check(near(lost, 5, 0.3), "ordinary blows: 10 damage deals ~5 (%.2f)", lost)
		lost = damage(b, 10, "explosion")
		T.check(near(lost, 30, 1), "explosions: 10 damage deals ~30 (%.2f)", lost)
		local pos = b.object:get_pos()
		local obj = core.add_entity(vector.offset(pos, -(b._hb_half + 0.6), 0, 0), M .. "creeperling")
		T.wait(0.3)
		local ent = obj and obj:get_luaentity()
		if T.check(ent ~= nil, "a creeperling spawns") then
			local h = b.health
			ent._hb_fuse = 0.05
			T.check(poll(1.5, function() return hb.stunned(b) end), "a creeperling blowing up beside it stuns the Cataclysm")
			T.check(h - b.health > 10, "and hurts it badly (%.1f)", h - b.health)
		end
	end

	function tests.spider()
		local b = spawn_boss("spider")
		if not T.check(b, "spider boss ready") then
			return
		end
		wield("mcl_tools:sword_iron")
		local lost = damage(b, 10)
		T.check(near(lost, 3.5, 0.3), "chitin: a sword's 10 damage deals ~3.5 (%.2f)", lost)
		wield("mcl_torches:torch")
		lost = damage(b, 1)
		T.check(near(lost, 10, 0.5), "a torch blow: 1 damage deals ~10 (%.2f)", lost)
		T.check(mcl_burning.is_burning(b.object), "and sets it alight")
		damage(b, 1)
		damage(b, 1)
		T.check(poll(1, function() return hb.stunned(b) end), "three torch blows make the Broodmother recoil")
		wield("")
		mcl_burning.extinguish(b.object)
		unstun(b)
		-- Webs.
		local spot = vector.offset(CENTER, -6, 3, 0)
		core.set_node(vector.offset(spot, 0, -1, 0), {name = "mcl_core:stone"})
		hb.launch("web_glob", vector.offset(spot, 0, 3, 0), vector.new(0, -12, 0), b.object)
		T.check(poll(2, function() return core.get_node(spot).name == "mcl_core:cobweb" end), "a web glob leaves a cobweb")
		core.remove_node(spot)
		core.remove_node(vector.offset(spot, 0, -1, 0))
		-- Egg sacs.
		hb.force_ability(b, "egg_sacs", T.player(), b.object:get_pos())
		T.wait(1.0)
		local sac
		for obj in core.objects_inside_radius(b.object:get_pos(), 12) do
			local e = obj:get_luaentity()
			if e and e.name == M .. "egg_sac" then
				sac = obj
				break
			end
		end
		if T.check(sac ~= nil, "the Broodmother lays egg sacs") then
			for _ = 1, 3 do
				sac:punch(T.player(), 1.0, {full_punch_interval = 1.0, damage_groups = {fleshy = 1}}, nil)
			end
			T.check(not sac:is_valid(), "three blows smash an egg sac")
		end
	end

	function tests.enderman()
		local b = spawn_boss("enderman", vector.new(10, 0.5, 0))
		if not T.check(b, "enderman boss ready") then
			return
		end
		local lost = damage(b, 10)
		T.check(near(lost, 5, 0.3), "ordinary blows: 10 damage deals ~5 (%.2f)", lost)
		local before = b.object:get_pos()
		lost = damage(b, 10, "arrow")
		T.check(lost == 0, "arrows never touch it (%.2f)", lost)
		T.wait(0.3)
		T.check(vector.distance(before, b.object:get_pos()) > 2, "it blinks away from the arrow")
		local h = b.health
		b.object:punch(b.object, 1.0, {full_punch_interval = 1.0, damage_groups = {water_vulnerable = 1}}, nil)
		T.check(poll(1, function() return hb.stunned(b) end), "a splash of water staggers the Voidwalker")
		T.check(h - b.health >= 6, "and burns it (%.1f)", h - b.health)
	end

	function tests.witch()
		local b = spawn_boss("witch")
		if not T.check(b, "witch boss ready") then
			return
		end
		local cauldron = hb.rt(b).cauldron
		T.check(cauldron and cauldron:is_valid(), "Old Mother Hex conjures a cauldron on waking")
		local lost = damage(b, 10)
		T.check(near(lost, 2, 0.3), "warded: 10 damage deals ~2 (%.2f)", lost)
		if cauldron and cauldron:is_valid() then
			for _ = 1, 4 do
				cauldron:punch(T.player(), 1.0, {full_punch_interval = 1.0, damage_groups = {fleshy = 1}}, nil)
			end
		end
		T.check(cauldron and not cauldron:is_valid(), "four blows smash the cauldron")
		T.check(hb.stunned(b), "and she shrieks, stunned")
		lost = damage(b, 10)
		T.check(near(lost, 25, 1), "unwarded and stunned: 10 damage deals ~25 (%.2f)", lost)
	end

	function tests.slime()
		local b = spawn_boss("slime")
		if not T.check(b, "slime boss ready") then
			return
		end
		local lost = damage(b, 10)
		T.check(near(lost, 4, 0.3), "jelly: 10 damage deals ~4 (%.2f)", lost)
		local speed = b._hb_speed
		for _ = 1, 3 do
			b.object:punch(T.player(), 1.0, {full_punch_interval = 1.0, damage_groups = {snowball_vulnerable = 3}}, nil)
		end
		T.wait(0.2)
		T.check(b._hb_speed < speed, "snowballs chill and slow it (%.2f -> %.2f)", speed, b._hb_speed)
		for _ = 1, 3 do
			b.object:punch(T.player(), 1.0, {full_punch_interval = 1.0, damage_groups = {snowball_vulnerable = 3}}, nil)
		end
		T.check(poll(1, function() return hb.stunned(b) and b._hb_frozen end), "six snowballs freeze the Monarch solid")
		lost = damage(b, 10)
		T.check(near(lost, 30, 1), "frozen: 10 damage deals ~30 (%.2f)", lost)
	end

	------------------------------------------------------------------------
	-- Rewards.
	------------------------------------------------------------------------

	local function def(name)
		return core.registered_items[M .. name]
	end

	function tests.rewards()
		T.clear()
		T.home()
		T.wait(0.5)
		local p = T.player()
		local inv = p:get_inventory()
		local pointed = {type = "nothing"}
		local function carry(item, on)
			if on then
				inv:add_item("main", M .. item)
			else
				inv:remove_item("main", M .. item)
			end
		end
		local function hp()
			return mcl_util.get_hp(p)
		end
		local function player_reason()
			local r = {type = "player", direct = p, source = p}
			mcl_damage.finish_reason(r)
			return r
		end

		-- Alpha's Fang heals you.
		local dummy = core.add_entity(vector.offset(CENTER, 3, 0.5, 0), "mobs_mc:iron_golem")
		T.wait(0.3)
		p:set_hp(10)
		T.wait(0.2)
		wield(M .. "alpha_fang")
		mcl_util.deal_damage(dummy, 9, player_reason())
		T.check(hp() > 10, "the Alpha's Fang heals its wielder (hp %.1f)", hp())

		-- Frostbite Cleaver slows.
		wield(M .. "frostbite_cleaver")
		mcl_util.deal_damage(dummy, 4, player_reason())
		T.check(mcl_potions.has_effect(dummy, "slowness"), "Frostbite Cleaver blows slow the target")

		-- Jellyhammer bounces things (not iron golems).
		local mite = core.add_entity(vector.offset(CENTER, -3, 0.5, 0), "mobs_mc:silverfish")
		T.wait(0.3)
		if mite then
			wield(M .. "jellyhammer")
			mcl_util.deal_damage(mite, 2, player_reason())
			T.check(mite:is_valid() and mite:get_velocity().y > 5, "the Jellyhammer bounces creatures into the air")
			if mite:is_valid() then
				mite:remove()
			end
		end
		wield("")
		dummy:remove()
		p:set_hp(20)

		-- Pack Whistle.
		T.home()
		def("pack_whistle").on_use(ItemStack(M .. "pack_whistle"), p, pointed)
		T.wait(0.5)
		local wolves = 0
		for obj in core.objects_inside_radius(CENTER, 6) do
			local e = obj:get_luaentity()
			if e and e.name == "mobs_mc:wolf" and e.tamed and e.owner == "tester" then
				wolves = wolves + 1
				e._hb_summoned_until = core.get_gametime() - 1
			end
		end
		T.check(wolves == 3, "the Pack Whistle calls three tamed wolves (%d)", wolves)
		T.wait(0.6)
		T.check(count_entities("mobs_mc:wolf", CENTER, 8) == 0, "they leave when their time is up")

		-- Frostwalker Pelt: no freezing damage.
		local function hit(amount, typ)
			mcl_burning.extinguish(p)
			mcl_potions._reset_effects(p)
			p:set_hp(20)
			T.wait(0.1)
			hb.hurt(p, amount, nil, typ)
			return 20 - hp()
		end
		T.check(hit(4, "freeze") >= 3, "(control) freezing hurts without the pelt")
		carry("frostwalker_pelt", true)
		T.check(hit(4, "freeze") == 0, "the Frostwalker Pelt blocks freezing damage")
		carry("frostwalker_pelt", false)

		-- Blastproof Hide.
		T.check(hit(10, "explosion") >= 6, "(control) blasts hurt without the hide")
		carry("blastproof_hide", true)
		local taken = hit(10, "explosion")
		T.check(taken > 0 and taken <= 2, "the Blastproof Hide shrugs off blasts (took %.1f)", taken)
		carry("blastproof_hide", false)
		p:set_hp(20)

		-- Nine Lives Collar.
		carry("nine_lives_collar", true)
		p:set_hp(4)
		T.wait(0.2)
		hb.hurt(p, 30, nil, "generic")
		T.check(p:get_hp() > 0, "the Nine Lives Collar cheats death (hp %d)", p:get_hp())
		local collar = inv:remove_item("main", M .. "nine_lives_collar")
		T.check(collar:get_meta():get_int("hb_ready") > core.get_gametime(), "and starts recharging")
		p:set_hp(20)
		T.wait(0.3)

		-- Phase Shard: about half the arrows miss. (The collar left you
		-- Absorption, which would soak up the control arrow.)
		mcl_potions._reset_effects(p)
		local function arrow_hits()
			p:set_hp(20)
			T.wait(0.1)
			local r = {type = "arrow"}
			mcl_damage.finish_reason(r)
			mcl_util.deal_damage(p, 2, r)
			return hp() < 20
		end
		T.check(arrow_hits(), "(control) arrows hit without the shard")
		carry("phase_shard", true)
		local missed = 0
		for _ = 1, 12 do
			if not arrow_hits() then
				missed = missed + 1
			end
		end
		T.check(missed >= 2 and missed <= 11, "the Phase Shard dodges some arrows (%d of 12)", missed)
		carry("phase_shard", false)
		T.home()
		p:set_hp(20)

		-- Hexbane Talisman.
		carry("hexbane_talisman", true)
		T.wait(0.6)
		hb.effect(p, "poison", 1, 20)
		T.wait(0.5)
		T.check(not mcl_potions.has_effect(p, "poison"), "the Hexbane Talisman clears poison")
		carry("hexbane_talisman", false)
		T.wait(0.6)

		-- Iron Stomach.
		carry("iron_stomach", true)
		mcl_hunger.set_hunger(p, 4)
		core.do_item_eat(4, nil, ItemStack("mcl_mobitems:rotten_flesh"), p, pointed)
		T.wait(0.3)
		T.check(not mcl_potions.has_effect(p, "hunger"), "with an Iron Stomach rotten flesh doesn't poison you")
		core.do_item_eat(2, nil, ItemStack("mcl_mobitems:spider_eye 2"), p, pointed)
		T.wait(0.3)
		T.check(not mcl_potions.has_effect(p, "poison"), "nor does a spider eye")
		T.check(mcl_hunger.get_hunger(p) >= 12, "and fills you like steak (%d)", mcl_hunger.get_hunger(p))
		carry("iron_stomach", false)

		-- Royal Jelly.
		core.do_item_eat(6, nil, ItemStack(M .. "royal_jelly"), p, pointed)
		T.check(mcl_potions.has_effect(p, "leaping"), "Royal Jelly gives Leaping")

		-- Bottomless Brew.
		mcl_potions._reset_effects(p)
		local brew = def("bottomless_brew").on_use(ItemStack(M .. "bottomless_brew"), p, pointed)
		local any = false
		for _, e in ipairs({"swiftness", "strength", "regeneration", "fire_resistance", "night_vision",
			"water_breathing", "leaping", "haste", "resistance", "absorption"}) do
			any = any or mcl_potions.has_effect(p, e)
		end
		T.check(any and brew:get_wear() > 0, "the Bottomless Brew gives a helpful effect and refills")
		mcl_potions._reset_effects(p)

		-- Shadowpaw Charm.
		local charm = def("shadowpaw_charm").on_use(ItemStack(M .. "shadowpaw_charm"), p, pointed)
		T.check(mcl_potions.has_effect(p, "invisibility") and charm:get_wear() > 0, "the Shadowpaw Charm turns you invisible")
		local zombie = core.add_entity(vector.offset(CENTER, 8, 0.5, 0), "mobs_mc:zombie")
		T.wait(0.3)
		local ze = zombie and zombie:get_luaentity()
		if ze then
			T.check(not ze:attack_player_allowed(p), "hidden, monsters can't target you from afar")
		end
		mcl_potions._reset_effects(p)
		T.wait(12.2)
		if ze and zombie:is_valid() then
			T.check(ze:attack_player_allowed(p), "after the charm, the zombie can target you again")
			-- Gravewalker's Shroud.
			carry("gravewalker_shroud", true)
			T.wait(0.6)
			T.check(not ze:attack_player_allowed(p), "with the Gravewalker's Shroud, the undead ignore you")
			ze.last_player_hit_name = "tester"
			T.check(ze:attack_player_allowed(p), "until you hurt them")
			carry("gravewalker_shroud", false)
			zombie:remove()
		end

		-- Sovereign's Quiver.
		carry("sovereign_quiver", true)
		T.wait(0.6)
		local eye = vector.offset(p:get_pos(), 0, 1.5, 0)
		mcl_bows.shoot_arrow("mcl_bows:arrow", eye, vector.new(0, 0.3, 1), 0, p, 1, nil, false, nil, true)
		T.check(count_entities("mcl_bows:arrow_entity", eye, 4) == 3, "the Sovereign's Quiver adds two arrows to each shot")
		carry("sovereign_quiver", false)
		T.wait(2)

		-- Ossuary Staff.
		T.home()
		p:set_look_horizontal(0)
		def("ossuary_staff").on_use(ItemStack(M .. "ossuary_staff"), p, pointed)
		local walls = core.find_nodes_in_area(vector.offset(CENTER, -4, 0, -4), vector.offset(CENTER, 4, 3, 4), {M .. "bone_wall"})
		T.check(#walls == 15, "the Ossuary Staff raises a 5x3 wall of bone (%d)", #walls)
		for _, w in ipairs(walls) do
			core.remove_node(w)
		end

		-- Mining Charge.
		local rock = vector.offset(CENTER, 0, -10, 14)
		for x = -3, 3 do
			for y = -3, 3 do
				for z = -3, 3 do
					core.set_node(vector.offset(rock, x, y, z), {name = "mcl_core:stone"})
				end
			end
		end
		local mined = hb.mining_charge_detonate(rock, p)
		T.check(mined >= 40, "a Mining Charge blasts out the rock (%d nodes)", mined)
		local loot = T.items_near(rock, 6)
		T.check((loot["mcl_core:cobble"] or 0) >= 30, "and drops it as if mined (%d cobblestone)", loot["mcl_core:cobble"] or 0)
		for x = -3, 3 do
			for y = -3, 3 do
				for z = -3, 3 do
					core.remove_node(vector.offset(rock, x, y, z))
				end
			end
		end
		T.clear()

		-- Void Pearl: blink to the floor ahead.
		T.home()
		T.wait(0.3)
		T.aim(vector.offset(CENTER, 0, -1, 12), 0)
		local start = p:get_pos()
		local pearl = def("void_pearl").on_use(ItemStack(M .. "void_pearl"), p, pointed)
		T.check(vector.distance(start, p:get_pos()) > 8 and pearl:get_wear() > 0, "the Void Pearl blinks you where you look (%.1f)",
			vector.distance(start, p:get_pos()))

		-- Silkline pulls you to where it sticks.
		T.home()
		local wall = vector.offset(CENTER, 0, 0, -12)
		for x = -2, 2 do
			for y = 0, 4 do
				core.set_node(vector.offset(wall, x, y, 0), {name = "mcl_core:stone"})
			end
		end
		T.wait(0.3)
		T.aim(vector.offset(wall, 0, 2, 0.5), 0)
		start = p:get_pos()
		def("silkline").on_use(ItemStack(M .. "silkline"), p, pointed)
		T.wait(1.2)
		T.check(vector.distance(start, p:get_pos()) > 5, "the Silkline pulls you to the wall (%.1f)", vector.distance(start, p:get_pos()))
		for x = -2, 2 do
			for y = 0, 4 do
				core.remove_node(vector.offset(wall, x, y, 0))
			end
		end
		T.home()
		T.wait(2)
	end

	return tests
end
