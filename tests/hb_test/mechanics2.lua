-- Tests for the second wave of bosses (wolf, polar bear, cat, zombie,
-- skeleton, creeper, spider, enderman, slime) and their rewards.
-- Loaded by init.lua, which passes in its helpers as T.

return function(T)
	local hb = mcla_hidden_bosses
	local M = T.M
	local CENTER = T.CENTER
	local tests = {}

	-- The harness heals the tester every step, so hits on the tester are
	-- counted here instead of read off their health.
	local hits = {}
	mcl_damage.register_modifier(function(obj, amount, reason)
		if obj:is_player() and amount > 0 then
			hits[#hits + 1] = {amount = amount, source = reason.source, type = reason.type}
		end
		return amount
	end, 2000)
	local function hits_from(source, since)
		local n = 0
		for i = since + 1, #hits do
			if hits[i].source == source then
				n = n + 1
			end
		end
		return n
	end

	local function spawn_boss(key, offset)
		T.clear()
		T.home()
		-- Effects left over from earlier tests (Strength from the Golden
		-- Truffle...) would skew the damage checks.
		mcl_potions._reset_effects(T.player())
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

	-- Live entities named `name` within `r` of `pos`.
	local function entities(name, pos, r)
		local list = {}
		for obj in core.objects_inside_radius(pos, r) do
			local ent = obj:get_luaentity()
			if ent and ent.name == name and not ent.dead then
				list[#list + 1] = obj
			end
		end
		return list
	end

	local function projectiles(kind, pos, r)
		local n = 0
		for obj in core.objects_inside_radius(pos, r) do
			local ent = obj:get_luaentity()
			if ent and ent._hb_projectile and ent.kind == kind then
				n = n + 1
			end
		end
		return n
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
		T.check(hb.alive_minions(b) >= 2, "Old Snarlbuckle calls its pack on waking (%d)", hb.alive_minions(b))
		local lost = damage(b, 10)
		T.check(near(lost, 2.5, 0.3), "with its pack alive, 10 damage deals ~2.5 (%.2f)", lost)
		local function kill_pack()
			for _, obj in ipairs(hb.rt(b).minions or {}) do
				if obj:is_valid() then
					local p = T.player()
					local r = {type = "player", direct = p, source = p}
					mcl_damage.finish_reason(r)
					mcl_util.deal_damage(obj, 100, r)
				end
			end
		end
		kill_pack()
		T.check(poll(3, function() return hb.stunned(b) end), "killing the pack leaves Snarlbuckle dazed")
		lost = damage(b, 10)
		T.check(near(lost, 25, 1), "dazed Snarlbuckle: 10 damage deals ~25 (%.2f)", lost)
		-- A new pack comes running from a distance, not out of thin air.
		unstun(b)
		T.wait(0.5)
		local pos = b.object:get_pos()
		-- Wolves killed above can still be lying there mid death animation:
		-- only the ones the howl brings count.
		local old = {}
		for _, obj in ipairs(hb.rt(b).minions or {}) do
			old[obj] = true
		end
		hb.force_ability(b, "howl", T.player(), pos)
		local nearest
		poll(1.5, function()
			for _, obj in ipairs(hb.rt(b).minions or {}) do
				if obj:is_valid() and not old[obj] then
					local d = vector.distance(obj:get_pos(), b.object:get_pos())
					nearest = math.min(nearest or d, d)
				end
			end
			return nearest ~= nil
		end)
		T.check(nearest and nearest > 6, "the pack comes running from the woods (nearest %.1f)", nearest or -1)
		kill_pack()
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
		T.check(poll(1, function() return hb.stunned(b) end), "four blows to the back stagger Wintergrump")
		T.home()
		unstun(b)
		hb.force_ability(b, "snow_spray", T.player(), pos)
		T.check(poll(4, function() return mcl_potions.has_effect(T.player(), "slowness") end),
			"its spray of snow slows")
		T.wait(0.5)
		unstun(b)
		mcl_potions._reset_effects(T.player())
		b._hb_phase = 2
		hb.force_ability(b, "ice_toss", T.player(), b.object:get_pos())
		T.check(poll(1.5, function() return projectiles("ice_chunk", CENTER, 30) > 0 end),
			"enraged, it lobs chunks of ice")
	end

	function tests.cat()
		local b = spawn_boss("cat")
		if not T.check(b, "cat boss ready") then
			return
		end
		local lost = damage(b, 10)
		T.check(near(lost, 3.5, 0.3), "nimble Tabbitha: 10 damage deals ~3.5 (%.2f)", lost)
		-- A cast fishing line flying past it.
		local center = vector.offset(b.object:get_pos(), 0, b.collisionbox[5] * 0.5, 0)
		local bobber = core.add_entity(vector.offset(center, -(b._hb_half + 1), 0, 0), "mcl_fishing:flying_bobber_entity")
		local bent = bobber and bobber:get_luaentity()
		if bent then
			bent._thrower = "tester"
		end
		T.check(poll(1, function() return hb.stunned(b) and b._hb_playing end), "a fishing bobber distracts Tabbitha")
		lost = damage(b, 10)
		T.check(near(lost, 25, 1), "distracted Tabbitha: 10 damage deals ~25 (%.2f)", lost)
		if bobber and bobber:is_valid() then
			bobber:remove()
		end
		unstun(b)
		hb.rt(b).bobber_cd = 30
		hb.force_ability(b, "stalk", T.player(), b.object:get_pos())
		T.wait(0.3)
		local props = b.object:get_properties()
		T.check(b._hb_stalking and props.is_visible and not props.makes_footstep_sound,
			"stalking, it creeps about silently but stays in sight")
		damage(b, 2)
		T.check(hb.stunned(b) and not b._hb_stalking, "catching it sneaking startles it")
		-- Its hiss knocks you back, frozen stiff.
		unstun(b)
		T.wait(0.3)
		stand(b, vector.new(-1, 0, 0), 2)
		local start = T.player():get_pos()
		hb.force_ability(b, "hiss", T.player(), b.object:get_pos())
		T.check(poll(1.5, function() return mcl_potions.has_effect(T.player(), "slowness") end), "the hiss freezes you stiff")
		T.wait(0.3)
		T.check(vector.distance(start, T.player():get_pos()) > 1.5, "and knocks you back (%.1f)",
			vector.distance(start, T.player():get_pos()))
		mcl_potions._reset_effects(T.player())
		T.home()
	end

	function tests.zombie()
		local b = spawn_boss("zombie")
		if not T.check(b, "zombie boss ready") then
			return
		end
		T.check(not b.harmed_by_heal, "no undead rules: healing doesn't hurt it")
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
		T.check(poll(1, function() return hb.stunned(b) end), "three headshots make Groanwallop reel")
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
		-- The horde shambles in from a distance.
		T.home()
		T.wait(0.3)
		hb.force_ability(b, "horde_call", T.player(), b.object:get_pos())
		local nearest
		poll(1.5, function()
			for _, obj in ipairs(entities(M .. "groanling", CENTER, 40)) do
				local d = vector.distance(obj:get_pos(), T.player():get_pos())
				nearest = math.min(nearest or d, d)
			end
			return nearest ~= nil
		end)
		T.check(nearest and nearest > 6, "its horde comes shambling in from the dark (nearest %.1f)", nearest or -1)
		for _, obj in ipairs(entities(M .. "groanling", CENTER, 40)) do
			obj:remove()
		end
		-- Its long arms drag you in.
		T.wait(0.3)
		unstun(b)
		stand(b, vector.new(-1, 0, 0), 5)
		b:set_yaw(hb.dir_to_yaw(vector.new(-1, 0, 0)))
		local before = hb.hdist(T.player():get_pos(), b.object:get_pos())
		hb.force_ability(b, "long_grab", T.player(), b.object:get_pos())
		T.wait(1.1)
		local after = hb.hdist(T.player():get_pos(), b.object:get_pos())
		T.check(after < before - 1.5, "its long arms drag you in (%.1f -> %.1f)", before, after)
		T.home()
	end

	function tests.skeleton()
		local b = spawn_boss("skeleton", vector.new(12, 0.5, 0))
		if not T.check(b, "skeleton boss ready") then
			return
		end
		local lost = damage(b, 10)
		T.check(near(lost, 3, 0.3), "bones turn blows: 10 damage deals ~3 (%.2f)", lost)
		-- A skeleton's bow, held up in both hands.
		T.check(b:get_wielditem():get_name() == "mcl_bows:bow", "Rattleshanks holds a bow")
		local bow = b._wielditem_object
		T.check(bow and bow:is_valid() and bow:get_attach() == b.object, "the bow is in its hand")
		local arm = b.object:get_bone_override("arm.right")
		T.check(arm and arm.rotation and arm.rotation.vec and arm.rotation.vec.x > 1, "it raises its bow arm")
		-- Its arrows point where they fly, the way Mineclonia's arrows do.
		local function facing(obj)
			local v, r = obj:get_velocity(), obj:get_rotation()
			local yaw = core.dir_to_yaw(v) - math.pi / 2
			local dyaw = math.abs((r.y - yaw + math.pi) % (2 * math.pi) - math.pi)
			local pitch = math.atan2(v.y, math.sqrt(v.x * v.x + v.z * v.z))
			return dyaw < 0.05 and math.abs(r.z - pitch) < 0.05 and math.abs(r.x) < 0.01, r.z
		end
		local from = vector.offset(CENTER, -6, 4, 10)
		-- Lobbed (gravity 3): rising for 1.3 s, then falling.
		local ga = hb.launch("great_arrow", from, vector.new(8, 4, 0), b.object)
		T.check(ga and ga:get_properties().visual == "mesh", "the great arrow is a real arrow, not a flat picture")
		T.wait(0.2)
		local ok1, up = facing(ga)
		T.wait(2.3)
		local ok2, down = false, nil
		if ga:is_valid() then
			ok2, down = facing(ga)
		end
		T.check(ok1 and ok2 and up > 0.3 and down < -0.3,
			"the great arrow points along its flight, nose up then nose down (%.2f -> %.2f)", up or 0, down or 0)
		if ga:is_valid() then
			ga:remove()
		end
		local ra = hb.launch("rain_arrow", from, vector.new(0.3, -32, 0), b.object)
		T.wait(0.1)
		local ok3, pitch = facing(ra)
		T.check(ok3 and pitch < -1.4, "falling arrows point straight down (%.2f)", pitch or 0)
		hb.force_ability(b, "great_draw", T.player(), b.object:get_pos())
		T.wait(0.2)
		T.check(b._hb_drawing, "Rattleshanks draws its great bow")
		lost = damage(b, 10)
		T.check(near(lost, 16, 0.5), "while it draws, 10 damage deals ~16 (%.2f)", lost)
		damage(b, 10)
		T.check(poll(1, function() return hb.stunned(b) end), "breaking the draw staggers it")
		T.check(not b._hb_drawing, "and the shot is lost")
		-- Arrows shot into the sky come down on the marks.
		unstun(b)
		T.home()
		T.player():set_hp(20)
		T.wait(0.3)
		local n0 = #hits
		hb.force_ability(b, "arrow_rain", T.player(), b.object:get_pos())
		T.check(poll(1, function() return projectiles("rain_arrow", CENTER, 40) > 0 end), "it shoots arrows into the sky")
		T.check(poll(2.5, function() return hits_from(b.object, n0) > 0 end), "and they rain down on the mark you stand on")
		-- Enraged, it lights its arrows.
		T.wait(0.5)
		b._hb_phase = 2
		unstun(b)
		hb.force_ability(b, "fire_volley", T.player(), b.object:get_pos())
		T.check(poll(2, function()
			for _, obj in ipairs(entities("mcl_bows:arrow_entity", b.object:get_pos(), 30)) do
				if mcl_burning.is_burning(obj) then
					return true
				end
			end
			return false
		end), "enraged, it looses burning arrows")
		hb.stun(b, 5)
		T.wait(0.5)
		mcl_burning.extinguish(T.player())
		T.player():set_hp(20)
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
			T.check(poll(1.5, function() return hb.stunned(b) end), "a creeperling blowing up beside it stuns Sizzlebottom")
			T.check(h - b.health > 10, "and hurts it badly (%.1f)", h - b.health)
		end
		-- Like any creeper, it blows a crater in the ground.
		local cobj = core.add_entity(vector.offset(CENTER, -10, 0.5, 10), M .. "creeperling")
		T.wait(0.4)
		local ce = cobj and cobj:get_luaentity()
		if T.check(ce ~= nil, "another creeperling") then
			local c = vector.round(cobj:get_pos())
			local function ground_left()
				local n = 0
				for x = -1, 1 do
					for z = -1, 1 do
						for y = -2, -1 do
							if core.get_node(vector.offset(c, x, y, z)).name ~= "air" then
								n = n + 1
							end
						end
					end
				end
				return n
			end
			local before = ground_left()
			ce._hb_fuse = 0.05
			T.wait(0.5)
			local after = ground_left()
			T.check(after <= before - 8, "a creeperling's blast breaks blocks (%d of %d left)", after, before)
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
		T.check(poll(1, function() return hb.stunned(b) end), "three torch blows make Granny Skitterwick recoil")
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
		if T.check(sac ~= nil, "Granny Skitterwick lays egg sacs") then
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
		T.check(vector.distance(before, b.object:get_pos()) > 2, "it teleports away from the arrow")
		local h = b.health
		b.object:punch(b.object, 1.0, {full_punch_interval = 1.0, damage_groups = {water_vulnerable = 1}}, nil)
		T.check(poll(1, function() return hb.stunned(b) end), "a splash of water staggers Gogglestare")
		T.check(h - b.health >= 6, "and hurts it (%.1f)", h - b.health)
		-- Meeting its eyes provokes it, unless you wear a carved pumpkin.
		local p = T.player()
		local inv = p:get_inventory()
		local function stare(pumpkin)
			unstun(b)
			T.home()
			p:set_hp(20)
			T.wait(0.5)
			inv:set_stack("armor", 2, ItemStack(pumpkin and "mcl_farming:pumpkin_face" or ""))
			local bpos = b.object:get_pos()
			T.aim(bpos, b.collisionbox[5] * 0.9)
			hb.force_ability(b, "stare_down", p, bpos)
			local victim
			poll(1.2, function()
				T.aim(b.object:get_pos(), b.collisionbox[5] * 0.9)
				local a = hb.rt(b).ability
				victim = a and a.def.name == "stare_down" and a.data.victim
				return victim ~= nil and victim ~= false
			end)
			return victim
		end
		T.check(not stare(true), "a carved pumpkin lets you meet its eyes safely")
		local n0 = #hits
		T.check(stare(false) == p, "meet its eyes and it comes for you")
		T.check(poll(1.5, function() return hits_from(b.object, n0) > 0 end), "it teleports in and strikes")
		T.check(hb.hdist(b.object:get_pos(), p:get_pos()) < b._hb_half + 4, "right beside you (%.1f)",
			hb.hdist(b.object:get_pos(), p:get_pos()))
		inv:set_stack("armor", 2, ItemStack(""))
		hb.stun(b, 5)
		p:set_hp(20)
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
		T.check(poll(1, function() return hb.stunned(b) and b._hb_frozen end), "six snowballs freeze King Wobblegob solid")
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

		-- Weapons, tried on an iron golem (it has health to spare).
		local GOLEM = vector.offset(CENTER, 3, 0.5, 0)
		local dummy = core.add_entity(GOLEM, "mobs_mc:iron_golem")
		T.wait(0.3)
		local ge = dummy and dummy:get_luaentity()
		local function blow(item, amount, health)
			-- Falling makes it a critical hit (a random bonus): land first.
			for _ = 1, 10 do
				if p:get_velocity().y > -0.1 then
					break
				end
				T.wait(0.1)
			end
			wield(M .. item)
			ge.health = health or (ge.hp_max or 100)
			local h = ge.health
			mcl_util.deal_damage(dummy, amount, player_reason())
			return h - ge.health
		end
		if T.check(ge ~= nil, "a training golem stands ready") then
			-- Snarlbuckle's Fang bites deep into the wounded.
			local fresh = blow("snarlbuckle_fang", 6)
			local hurt = blow("snarlbuckle_fang", 6, (ge.hp_max or 100) * 0.3)
			T.check(fresh > 0 and near(hurt / fresh, 1.75, 0.15), "Snarlbuckle's Fang: +75%% on the wounded (%.1f vs %.1f)", hurt, fresh)
			T.check(hp() <= 20, "and it doesn't heal you")

			-- Bearclaw Cleaver: slows, and doubles from behind.
			p:set_pos(CENTER)
			ge:set_yaw(hb.dir_to_yaw(vector.new(-1, 0, 0)))
			local front = blow("bearclaw_cleaver", 4)
			T.check(mcl_potions.has_effect(dummy, "slowness"), "Bearclaw Cleaver blows slow the target")
			p:set_pos(vector.offset(GOLEM, 2.5, -0.5, 0))
			ge:set_yaw(hb.dir_to_yaw(vector.new(-1, 0, 0)))
			local back = blow("bearclaw_cleaver", 4)
			T.check(front > 0 and near(back / front, 2, 0.15), "Bearclaw Cleaver: double from behind (%.1f vs %.1f)", back, front)
			T.home()
			T.wait(0.2)

			-- Noggin Knocker: double on the head.
			local top = dummy:get_properties().collisionbox[5]
			T.aim(dummy:get_pos(), top * 0.3)
			local body = blow("noggin_knocker", 5)
			T.aim(dummy:get_pos(), top * 0.92)
			local head = blow("noggin_knocker", 5)
			T.check(body > 0 and near(head / body, 2, 0.15), "Noggin Knocker: double on the head (%.1f vs %.1f)", head, body)
		end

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
		if dummy then
			dummy:remove()
		end
		p:set_hp(20)

		-- Pack Whistle: wolves come running from a distance.
		T.home()
		def("pack_whistle").on_use(ItemStack(M .. "pack_whistle"), p, pointed)
		T.wait(0.2)
		local wolves, nearest = 0, nil
		for obj in core.objects_inside_radius(CENTER, 24) do
			local e = obj:get_luaentity()
			if e and e.name == "mobs_mc:wolf" and e.tamed and e.owner == "tester" then
				wolves = wolves + 1
				local d = vector.distance(obj:get_pos(), CENTER)
				nearest = math.min(nearest or d, d)
				e._hb_summoned_until = core.get_gametime() - 1
			end
		end
		T.check(wolves == 3, "the Pack Whistle calls three wolves (%d)", wolves)
		T.check(nearest and nearest > 5, "and they come running from a distance (nearest %.1f)", nearest or -1)
		T.wait(0.6)
		T.check(count_entities("mobs_mc:wolf", CENTER, 24) == 0, "they head home when their time is up")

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

		-- Creeper-Shoo Collar: creepers keep away, as from a cat.
		mcl_potions._reset_effects(p)
		local creeper = core.add_entity(vector.offset(CENTER, 5, 0.5, 0), "mobs_mc:creeper")
		T.wait(0.4)
		local ce = creeper and creeper:get_luaentity()
		if T.check(ce ~= nil, "a creeper spawns") then
			T.check(ce:attack_player_allowed(p), "(control) a creeper comes for you")
			carry("creeper_shoo_collar", true)
			T.wait(0.6)
			T.check(not ce:attack_player_allowed(p), "with the Creeper-Shoo Collar it won't")
			local d0 = vector.distance(creeper:get_pos(), p:get_pos())
			T.check(poll(3, function()
				return creeper:is_valid() and vector.distance(creeper:get_pos(), p:get_pos()) > d0 + 1
			end), "and it runs away from you")
			carry("creeper_shoo_collar", false)
			creeper:remove()
		end

		-- Velvet Paws: sneak past monsters.
		local zombie = core.add_entity(vector.offset(CENTER, 8, 0.5, 0), "mobs_mc:zombie")
		T.wait(0.3)
		local ze = zombie and zombie:get_luaentity()
		if T.check(ze ~= nil, "a zombie spawns") then
			ze.attack = nil
			carry("velvet_paws", true)
			T.wait(0.6)
			T.check(ze:attack_player_allowed(p), "(control) standing up, the zombie notices you")
			local orig = hb.sneaking
			hb.sneaking = function() return true end
			-- (Monsters that have already spotted you keep coming.)
			ze.attack = nil
			T.check(not ze:attack_player_allowed(p), "sneaking in Velvet Paws, it doesn't")
			zombie:set_pos(vector.offset(CENTER, 2, 0.5, 0))
			T.check(ze:attack_player_allowed(p), "until you're right beside it")
			hb.sneaking = orig
			carry("velvet_paws", false)
			zombie:remove()
		end

		-- Rattleshanks' Quiver.
		carry("sovereign_quiver", true)
		T.wait(1.0)
		local eye = vector.offset(p:get_pos(), 0, 1.5, 0)
		local arrows0 = count_entities("mcl_bows:arrow_entity", eye, 4)
		mcl_bows.shoot_arrow("mcl_bows:arrow", eye, vector.new(0, 0.3, 1), 0, p, 1, nil, false, nil, true)
		local arrows = count_entities("mcl_bows:arrow_entity", eye, 4) - arrows0
		T.check(arrows == 3, "Rattleshanks' Quiver adds two arrows to each shot (%d arrows, %d there before, carrying %s)",
			arrows, arrows0, tostring(hb.carrying(p, M .. "sovereign_quiver")))
		carry("sovereign_quiver", false)
		T.wait(2)

		-- Bone Meal Sack: a whole patch of wheat at once.
		local field = vector.offset(CENTER, 6, 0, 6)
		for x = -2, 2 do
			for z = -2, 2 do
				core.set_node(vector.offset(field, x, -1, z), {name = "mcl_farming:soil"})
				core.set_node(vector.offset(field, x, 0, z), {name = "mcl_farming:wheat_1"})
			end
		end
		local sack = def("bone_meal_sack").on_place(ItemStack(M .. "bone_meal_sack"), p,
			{type = "node", under = field, above = vector.offset(field, 0, 1, 0)})
		local grown = 0
		for x = -2, 2 do
			for z = -2, 2 do
				if core.get_node(vector.offset(field, x, 0, z)).name ~= "mcl_farming:wheat_1" then
					grown = grown + 1
				end
				core.remove_node(vector.offset(field, x, 0, z))
				core.set_node(vector.offset(field, x, -1, z), {name = "mcl_core:dirt_with_grass"})
			end
		end
		T.check(grown >= 20, "the Bone Meal Sack grows a whole patch at once (%d of 25)", grown)
		T.check(sack:get_wear() > 0, "and uses up a little of the sack")

		-- Ender Mitt: blocks come away whole.
		local function mitt(node)
			local spot = vector.offset(CENTER, -5, 0, 5)
			core.set_node(spot, {name = node})
			inv:set_list("main", {})
			T.wait(0.35)
			def("ender_mitt").on_use(ItemStack(M .. "ender_mitt"), p, {type = "node", under = spot, above = vector.offset(spot, 0, 1, 0)})
			local taken = core.get_node(spot).name == "air"
			core.remove_node(spot)
			return taken
		end
		T.check(mitt("mcl_core:glass") and inv:contains_item("main", "mcl_core:glass"), "the Ender Mitt picks up glass whole")
		T.check(mitt("mcl_core:stone_with_coal") and inv:contains_item("main", "mcl_core:stone_with_coal"),
			"and coal ore, like silk touch")
		T.check(not mitt("mcl_chests:chest"), "but not a chest")
		inv:set_list("main", {})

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

		-- Gogglestare's Pearl: teleport to the floor ahead.
		T.home()
		T.wait(0.3)
		T.aim(vector.offset(CENTER, 0, -1, 12), 0)
		local start = p:get_pos()
		local pearl = def("lanky_pearl").on_use(ItemStack(M .. "lanky_pearl"), p, pointed)
		T.check(vector.distance(start, p:get_pos()) > 8 and pearl:get_wear() > 0, "Gogglestare's Pearl teleports you where you look (%.1f)",
			vector.distance(start, p:get_pos()))

		-- Silkline. The keys the player holds are stood in for.
		local orig_controls = hb.web_controls
		local keys = {}
		hb.web_controls = function()
			return keys
		end
		local function use_silkline()
			def("silkline").on_use(ItemStack(M .. "silkline"), p, pointed)
		end
		local hits0 = #hits
		-- Holding place reels you in to a wall.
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
		use_silkline()
		T.check(p:get_attach() ~= nil, "use shoots a web at the wall and you hang from it")
		T.wait(1.0)
		T.check(vector.distance(start, p:get_pos()) < 1, "it doesn't pull you in by itself (moved %.1f)",
			vector.distance(start, p:get_pos()))
		keys = {place = true}
		T.wait(1.5)
		T.check(vector.distance(start, p:get_pos()) > 7, "holding place reels you in to the wall (%.1f)", vector.distance(start, p:get_pos()))
		keys = {}
		T.wait(0.1)
		use_silkline()
		T.check(not p:get_attach(), "use again cuts the line")
		for x = -2, 2 do
			for y = 0, 4 do
				core.remove_node(vector.offset(wall, x, y, 0))
			end
		end
		-- Under a web high up you swing, without holding anything.
		T.home()
		T.wait(1.0)
		local beam = vector.offset(CENTER, 10, 12, 0)
		for x = -1, 1 do
			for z = -1, 1 do
				core.set_node(vector.offset(beam, x, 0, z), {name = "mcl_core:stone"})
			end
		end
		T.wait(0.2)
		-- Shot in mid-air, as you would when swinging.
		p:set_pos(vector.offset(CENTER, 0, 8, 0))
		p:set_velocity(vector.zero())
		T.wait(0.05)
		T.aim(beam, -0.45)
		local gap = vector.distance(vector.offset(p:get_pos(), 0, 1.25, 0), vector.offset(beam, 0, -0.5, 0))
		-- Press use (and keep it down a moment: the client repeats it).
		keys = {dig = true}
		use_silkline()
		T.wait(0.2)
		use_silkline()
		T.check(p:get_attach() ~= nil, "holding use down doesn't cut the line straight away")
		keys = {}
		local rig = p:get_attach()
		local rent = rig and rig:get_luaentity()
		if T.check(rent ~= nil and rent.len ~= nil, "you hang from the web") then
			T.check(math.abs(rent.len - gap) < 1, "the line is as long as the gap (%.1f for %.1f)", rent.len, gap)
			local len_shot = rent.len
			local x0 = p:get_pos().x
			local far, stretch, low = 0, 0, 99
			for i = 1, 20 do
				T.wait(0.1)
				local pp = p:get_pos()
				far = math.max(far, pp.x - x0)
				if i > 8 then
					-- Feet above the arena floor (its top is CENTER.y - 0.5).
					low = math.min(low, pp.y - (CENTER.y - 0.5))
				end
				if rent.anchor then
					stretch = math.max(stretch, vector.distance(vector.offset(pp, 0, 1.25, 0), rent.anchor) - rent.len)
				end
			end
			T.check(p:get_attach() == rig, "and keep swinging until you cut loose")
			T.check(far > 6, "you swing through under the web (%.1f nodes)", far)
			T.check(stretch < 1.0, "the line holds you at its length (%.2f over)", stretch)
			T.check(low > -0.2, "and you swing over the ground (lowest %.1f up)", low)
			T.check(math.abs(rent.len - len_shot) < 0.01, "the line stays as long as it was (%.2f)", rent.len)
			-- Place reels the line in.
			local len0 = rent.len
			keys = {place = true}
			T.wait(0.3)
			keys = {}
			T.check(rent.len and rent.len < len0 - 2, "holding place reels the line in (%.1f -> %.1f)", len0, rent.len or -1)
		end
		local let_go = rig and rig:is_valid() and rig:get_pos()
		local rspeed = rig and rig:is_valid() and vector.length(rig:get_velocity()) or 0
		use_silkline()
		T.wait(0.3)
		T.check(not p:get_attach(), "use again cuts you loose")
		local flying = vector.length(p:get_velocity())
		T.check(flying > 3, "and you fly on with your speed (%.1f)", flying)
		-- Not snapped back to where you grabbed the web: within the
		-- distance your speed carries you.
		local moved = let_go and vector.distance(let_go, p:get_pos()) or 99
		T.check(moved < 2 + rspeed * 0.5, "from where you let go (%.1f away at %.1f m/s)", moved, rspeed)
		T.wait(3)
		T.check(#hits == hits0, "the Silkline never hurts you (%d hits)", #hits - hits0)
		for x = -1, 1 do
			for z = -1, 1 do
				core.remove_node(vector.offset(beam, x, 0, z))
			end
		end
		-- A web at a creature yanks it over.
		T.home()
		local pig = core.add_entity(vector.offset(CENTER, 0, 0.5, 12), "mobs_mc:pig")
		T.wait(0.4)
		if pig then
			T.aim(pig:get_pos(), 0.5)
			use_silkline()
			T.wait(0.5)
			local d = pig:is_valid() and vector.distance(pig:get_pos(), p:get_pos()) or 99
			T.check(d < 9, "a web at a pig yanks it over to you (%.1f away)", d)
			if pig:is_valid() then
				pig:remove()
			end
		end
		hb.web_controls = orig_controls
		T.home()
		T.wait(2)
	end

	-- Players on the peaceful list: no bosses for them.
	function tests.peaceful()
		local p = T.player()
		local cmd = core.registered_chatcommands.hb_peaceful.func
		T.clear()
		T.home()
		T.wait(0.3)
		local ok = cmd("tester", "on")
		T.check(ok and hb.is_peaceful(p), "/hb_peaceful on puts you on the peaceful list")
		local cow = core.add_entity(vector.offset(CENTER, 3, 0.5, 0), "mobs_mc:cow")
		T.wait(0.5)
		local ce = cow and cow:get_luaentity()
		if T.check(ce ~= nil, "a cow to hit") then
			T.check(not hb.can_awaken(ce), "no boss awakens near a peaceful player")
			ce._hb_hidden = true
			local reason = {type = "player", direct = p, source = p}
			mcl_damage.finish_reason(reason)
			mcl_util.deal_damage(cow, 1, reason)
			T.wait(0.5)
			T.check(T.find(M .. "cow", CENTER, 30) == nil, "hitting a cow that is secretly a boss doesn't wake it")
		end
		-- A boss someone else woke leaves them alone.
		local b = spawn_boss("zombie")
		if T.check(b, "a boss someone else woke") then
			stand(b, vector.new(-1, 0, 0), 1)
			local n0 = #hits
			T.wait(1.5)
			T.check(hb.rt(b).target == nil, "bosses don't go after peaceful players")
			hb.blast(p:get_pos(), 4, 10, b.object, {except = b.object})
			hb.hurt(p, 10, b.object)
			T.check(#hits == n0, "nothing a boss does hurts them (%d hits)", #hits - n0)
			T.check(damage(b, 10) == 0, "and they can't hurt bosses either")
			-- No making peace once a fight is on (admins aside).
			T.check(cmd("tester", "off") and not hb.is_peaceful(p), "/hb_peaceful off takes you off the list")
			T.check(poll(2, function() return hb.rt(b).target == p end), "and the boss comes for you")
			local privs = core.check_player_privs
			core.check_player_privs = function() return false end
			local ok2 = cmd("tester", "on")
			core.check_player_privs = privs
			T.check(not ok2 and not hb.is_peaceful(p), "you can't make peace in the middle of a fight")
		end
		cmd("tester", "add bob")
		T.check(hb.is_peaceful("bob"), "admins can add other players")
		cmd("tester", "remove bob")
		T.check(not hb.is_peaceful("bob"), "and take them off")
		hb.set_peaceful("tester", false)
		T.clear()
		T.home()
	end

	-- Hiding underground: the boss digs down after you.
	function tests.burrow()
		-- Deepen the floor under the arena with stone and dig a sealed
		-- pocket in it, 8 nodes under the grass.
		local function fill(name)
			for x = -9, 9 do
				for z = -9, 9 do
					for y = -10, -5 do
						core.set_node(vector.offset(CENTER, x, y, z), {name = name})
					end
				end
			end
		end
		fill("mcl_core:stone")
		local b = spawn_boss("cow", vector.new(7, 0.5, 0))
		if not T.check(b, "cow boss ready") then
			fill("air")
			return
		end
		local pocket = vector.offset(CENTER, -2, 0, 0)
		core.set_node(vector.offset(pocket, 0, -8, 0), {name = "air"})
		core.set_node(vector.offset(pocket, 0, -7, 0), {name = "air"})
		local spot = vector.offset(pocket, 0, -8.5, 0)
		local p = T.player()
		T.set_floor_limit(12)
		p:set_pos(spot)
		p:set_velocity(vector.zero())
		local y0 = b.object:get_pos().y
		local n0 = #hits
		local wasted = 0
		local start = hb.start_ability
		hb.start_ability = function(self, adef, target, ...)
			if self == b and hb.buried(self, self.object:get_pos(), target) then
				wasted = wasted + 1
			end
			return start(self, adef, target, ...)
		end
		local reached = poll(20, function()
			return hits_from(b.object, n0) > 0
		end)
		hb.start_ability = start
		local dropped = b.object:is_valid() and y0 - b.object:get_pos().y or 0
		T.check(dropped > 4, "the boss digs down after you (%.1f nodes)", dropped)
		T.check(reached, "and reaches you hiding under the ground")
		T.check(wasted == 0, "it doesn't waste abilities on the dirt meanwhile (%d)", wasted)
		T.clear()
		T.home()
		T.set_floor_limit()
		fill("air")
	end

	return tests
end
