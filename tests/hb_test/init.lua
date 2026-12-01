-- Self-test harness for mcla_hidden_bosses. Runs when "tester" joins.
-- Prints "HB_TEST PASS/FAIL ..." lines and "HB_TEST DONE pass=N fail=M".

local hb = mcla_hidden_bosses
local M = hb.modname .. ":"
local ONLY = core.settings:get("hb_test_only") or ""
local CENTER = vector.new(0, 41, 0)

local pass, fail = 0, 0
local co
local player
local stats = {abilities = {}}

local function log(fmt, ...)
	core.log("action", "HB_TEST " .. string.format(fmt, ...))
end

local function check(cond, fmt, ...)
	local msg = string.format(fmt, ...)
	if cond then
		pass = pass + 1
		log("PASS %s", msg)
	else
		fail = fail + 1
		log("FAIL %s", msg)
	end
	return cond
end

local function finish()
	log("DONE pass=%d fail=%d", pass, fail)
end

local function resume()
	local ok, err = coroutine.resume(co)
	if not ok then
		fail = fail + 1
		log("FAIL crash: %s", debug.traceback(co, err))
		finish()
	elseif coroutine.status(co) == "dead" then
		finish()
	end
end

local function wait(s)
	core.after(s, resume)
	coroutine.yield()
end

-- Report slow block smashing.
local orig_smash = hb.smash_box
hb.smash_box = function(...)
	local t0 = core.get_us_time()
	local n, stop = orig_smash(...)
	local ms = (core.get_us_time() - t0) / 1000
	if ms > 30 then
		log("INFO slow smash: %d nodes in %d ms", n, ms)
	end
	return n, stop
end

-- Count every ability start.
local orig_start = hb.start_ability
hb.start_ability = function(self, adef, ...)
	local key = self._hb_spec.key .. "." .. adef.name
	stats.abilities[key] = (stats.abilities[key] or 0) + 1
	return orig_start(self, adef, ...)
end

------------------------------------------------------------------------

function hb_test_build_arena()
	local r = 26
	local minp, maxp = vector.offset(CENTER, -r, -4, -r), vector.offset(CENTER, r, 12, r)
	local vm = core.get_voxel_manip()
	local emin, emax = vm:read_from_map(minp, maxp)
	local area = VoxelArea:new({MinEdge = emin, MaxEdge = emax})
	local data = vm:get_data()
	local c_air = core.get_content_id("air")
	local c_grass = core.get_content_id("mcl_core:dirt_with_grass")
	local c_dirt = core.get_content_id("mcl_core:dirt")
	local c_stone = core.get_content_id("mcl_core:stone")
	for z = minp.z, maxp.z do
		for y = minp.y, maxp.y do
			for x = minp.x, maxp.x do
				local i = area:index(x, y, z)
				local ry = y - CENTER.y
				if ry == -1 then
					data[i] = c_grass
				elseif ry < -1 and ry >= -3 then
					data[i] = c_dirt
				elseif ry == -4 then
					data[i] = c_stone
				else
					data[i] = c_air
				end
			end
		end
	end
	vm:set_data(data)
	vm:write_to_map(true)
end

local function clear_entities()
	for _, ent in pairs(core.luaentities) do
		local n = ent.name or ""
		if n:find("^" .. hb.modname) or n:find("^mobs_mc:") or n == "__builtin:item"
			or n == "mcl_experience:orb" then
			ent.object:remove()
		end
	end
end

local function find_entity(name, near, radius)
	for _, ent in pairs(core.luaentities) do
		if ent.name == name and ent.object:is_valid() and not ent.removed then
			if not near or vector.distance(ent.object:get_pos(), near) <= (radius or 30) then
				return ent
			end
		end
	end
end

local function items_near(pos, radius)
	local found = {}
	for obj in core.objects_inside_radius(pos, radius) do
		local ent = obj:get_luaentity()
		if ent and ent.name == "__builtin:item" then
			local stack = ItemStack(ent.itemstring)
			found[stack:get_name()] = (found[stack:get_name()] or 0) + stack:get_count()
		end
	end
	return found
end

local function punch(obj, dmg)
	local dir = vector.direction(player:get_pos(), obj:get_pos())
	obj:punch(player, 1.0, {full_punch_interval = 1.0, damage_groups = {fleshy = dmg}}, dir)
end

local function home()
	player:set_pos(CENTER)
	player:set_velocity(vector.zero())
end

-- Turns the tester to look at `pos` (raised by `dy`).
local function aim(pos, dy)
	local eye = vector.offset(player:get_pos(), 0, player:get_properties().eye_height or 1.5, 0)
	local d = vector.subtract(vector.offset(pos, 0, dy or 0, 0), eye)
	player:set_look_horizontal(math.atan2(-d.x, d.z))
	player:set_look_vertical(-math.atan2(d.y, math.sqrt(d.x * d.x + d.z * d.z)))
end

-- Keep the tester alive and on the arena.
local guard = false
-- How far below the arena floor the tester may go (tests that dig deeper
-- raise it for a while).
local floor_limit = 6
core.register_globalstep(function()
	if not guard or not player or not player:is_valid() then
		return
	end
	if player:get_hp() <= 0 then
		-- A dead tester would leave every boss without a target for the
		-- rest of the run.
		log("INFO the tester died; respawning")
		player:respawn()
		home()
		return
	end
	if player:get_hp() < 20 then
		player:set_hp(20)
	end
	local p = player:get_pos()
	if p.y < CENTER.y - floor_limit or vector.distance(p, CENTER) > 40 then
		home()
	end
end)

local function want(name)
	return ONLY == "" or name:find(ONLY, 1, true)
end

------------------------------------------------------------------------
-- Tests.
------------------------------------------------------------------------

local function test_lifecycle()
	clear_entities()
	home()
	wait(0.5)
	local cow = core.add_entity(vector.offset(CENTER, 5, 0, 0), "mobs_mc:cow")
	wait(0.5)
	check(cow and cow:is_valid(), "cow spawned")
	punch(cow, 2)
	wait(0.3)
	local boss = find_entity(M .. "cow", CENTER)
	check(boss ~= nil, "punching a hidden-boss cow awakens Bellowmoo")
	check(not cow:is_valid() or cow:get_luaentity().removed, "the cow is replaced by the boss")
	if not boss then
		return
	end
	check(boss._hb_state == "awaken", "boss starts in the awaken state (got %s)", tostring(boss._hb_state))
	local h0 = boss.health
	punch(boss.object, 10)
	check(boss.health == h0, "boss can't be hurt while awakening")
	wait(hb.GROW_TIME + 0.6)
	check(boss._hb_state == "fight", "boss is fighting after growing (got %s)", tostring(boss._hb_state))
	check(math.abs(boss._hb_scale - boss._hb_spec.scale) < 0.01, "boss reached full scale (%.2f)", boss._hb_scale)
	local cb = boss.object:get_properties().collisionbox
	check(cb[5] > 4, "collision box grew (height %.2f)", cb[5])

	h0 = boss.health
	punch(boss.object, 10)
	local lost = h0 - boss.health
	check(math.abs(lost - 3) < 0.6, "thick hide: a 10-damage hit deals ~3 (dealt %.2f)", lost)

	hb.stun(boss, 5)
	h0 = boss.health
	punch(boss.object, 10)
	lost = h0 - boss.health
	check(math.abs(lost - 25) < 1, "stunned: a 10-damage hit deals ~25 (dealt %.2f)", lost)

	boss.health = 3
	boss._hb_stun = 0
	punch(boss.object, 10)
	check(boss._hb_state == "dying", "lethal hit starts the death sequence (got %s)", tostring(boss._hb_state))
	local where = boss.object:get_pos()
	wait(4)
	check(not boss.object:is_valid(), "boss is removed after dying")
	local found = items_near(where, 8)
	check(found[M .. "behemoth_horn"] == 1, "dropped Bellowmoo's Horn")
	check(found[M .. "everflowing_milk"] == 1, "dropped the Everflowing Milk Bucket")
	check((found["mcl_mobitems:cooked_beef"] or 0) >= 10, "dropped steak (%d)", found["mcl_mobitems:cooked_beef"] or 0)
end

-- Monsters can be hidden bosses too.
local function test_hostile()
	clear_entities()
	home()
	wait(0.5)
	local zombie = core.add_entity(vector.offset(CENTER, 5, 0.5, 0), "mobs_mc:zombie")
	wait(0.5)
	check(zombie and zombie:is_valid(), "zombie spawned")
	punch(zombie, 2)
	wait(0.3)
	local boss = find_entity(M .. "zombie", CENTER)
	check(boss ~= nil, "punching a hidden-boss zombie awakens Groanwallop")
	local husk = core.add_entity(vector.offset(CENTER, -12, 0.5, 0), "mobs_mc:husk")
	wait(0.5)
	if boss then
		boss.object:remove()
	end
	wait(0.2)
	punch(husk, 2)
	wait(0.3)
	boss = find_entity(M .. "zombie", CENTER)
	check(boss ~= nil and boss._hb_from == "mobs_mc:husk", "a husk awakens into the same boss, keeping its skin")
	clear_entities()
end

-- Every mob that has a boss awakens when punched (chance is 1 here).
local function test_awaken_all()
	local animals = {}
	for animal in pairs(hb.animal_to_boss) do
		animals[#animals + 1] = animal
	end
	table.sort(animals)
	for _, animal in ipairs(animals) do
		clear_entities()
		home()
		wait(0.3)
		local obj = core.add_entity(vector.offset(CENTER, 5, 0.5, 0), animal)
		wait(0.4)
		if obj and obj:is_valid() then
			-- Endermen teleport about on their own: look where it was hit.
			local where = obj:get_pos()
			punch(obj, 1)
			wait(0.3)
			local boss_name = hb.animal_to_boss[animal]
			local boss = find_entity(boss_name, where, 30)
			check(boss ~= nil and boss._hb_from == animal, "punching a %s awakens %s", animal, boss_name)
		else
			check(false, "%s spawns", animal)
		end
	end
	clear_entities()
end

local function test_revert()
	clear_entities()
	home()
	wait(0.3)
	local sheep = core.add_entity(vector.offset(CENTER, 5, 0, 0), "mobs_mc:sheep")
	wait(0.3)
	sheep:get_luaentity():set_color("unicolor_red")
	punch(sheep, 1)
	wait(0.3)
	local boss = find_entity(M .. "sheep", CENTER)
	if not check(boss ~= nil, "red sheep awakens") then
		return
	end
	check(boss.color == "unicolor_red", "boss keeps the sheep's wool colour")
	wait(hb.GROW_TIME + 0.5)
	local tex = boss.object:get_properties().textures
	log("INFO sheep boss textures: %s", dump(tex):gsub("\n", " "))
	check(tex[1] and tex[1]:find("sheep_fur"), "the sheep boss wears its wool")
	local old_calm = hb.settings.calm_time
	hb.settings.calm_time = 2
	mcl_gamemode.set_gamemode(player, "creative")
	wait(6)
	hb.settings.calm_time = old_calm
	mcl_gamemode.set_gamemode(player, "survival")
	check(not boss.object:is_valid(), "boss with nobody to fight calms down")
	local back = find_entity("mobs_mc:sheep", CENTER)
	check(back ~= nil, "it turns back into a sheep")
	if back then
		check(back._hb_hidden == true, "the sheep stays a hidden boss")
		check(back.color == "unicolor_red", "the sheep is still red")
	end
end

local function test_boss(spec)
	clear_entities()
	home()
	wait(0.3)
	local pos = vector.offset(CENTER, 8, 0.5, 0)
	core.add_entity(pos, spec.name, core.serialize({
		_hb_state = "awaken", _hb_provoker = "tester", _hb_from = spec.animal,
	}))
	wait(0.2)
	local boss = find_entity(spec.name, CENTER)
	if not check(boss ~= nil, "%s spawns", spec.key) then
		return
	end
	wait(hb.GROW_TIME + 0.5)
	check(boss._hb_state == "fight", "%s fights after awakening (%s)", spec.key, tostring(boss._hb_state))
	-- Let it fight for a while, then halfway enrage it.
	for i = 1, 30 do
		wait(0.5)
		if not boss.object:is_valid() then
			break
		end
		if i == 15 then
			boss.health = math.floor(boss.object:get_properties().hp_max * 0.45)
		end
	end
	if not check(boss.object:is_valid(), "%s survives 15 s of fighting", spec.key) then
		return
	end
	check(boss._hb_phase == 2, "%s enrages below half health", spec.key)
	local used = {}
	for k, n in pairs(stats.abilities) do
		if k:find("^" .. spec.key .. "%.") then
			used[#used + 1] = k:sub(#spec.key + 2) .. "x" .. n
		end
	end
	table.sort(used)
	log("INFO %s used: %s", spec.key, table.concat(used, ", "))
	-- Finish it off.
	if boss._hb_state ~= "fight" then
		boss._hb_state = "fight"
	end
	boss.health = 1
	hb.stun(boss, 3)
	local where = boss.object:get_pos()
	punch(boss.object, 50)
	check(boss._hb_state == "dying", "%s dies to a lethal hit (state %s)", spec.key, tostring(boss._hb_state))
	wait(4)
	check(not boss.object:is_valid(), "%s is gone after dying", spec.key)
	local found = items_near(where, 12)
	for _, item in ipairs(spec.rewards(boss, player)) do
		local name = ItemStack(item):get_name()
		-- Bonus loot can be random; the special rewards never are.
		if name:find("^" .. hb.modname .. ":") then
			check(found[name] ~= nil, "%s dropped %s", spec.key, name)
		end
	end
end

local helpers = {
	M = M,
	CENTER = CENTER,
	log = log,
	check = check,
	wait = wait,
	clear = clear_entities,
	home = home,
	aim = aim,
	find = find_entity,
	items_near = items_near,
	player = function() return player end,
	set_floor_limit = function(n) floor_limit = n or 6 end,
}
local mechanics = dofile(core.get_modpath("hb_test") .. "/mechanics.lua")(helpers)
for k, fn in pairs(dofile(core.get_modpath("hb_test") .. "/mechanics2.lua")(helpers)) do
	mechanics[k] = fn
end

local MECHANICS = {"cow", "sheep", "pig", "mooshroom", "chicken", "rabbit", "horse", "llama", "items", "obstacles",
	"wolf", "polar_bear", "cat", "zombie", "skeleton", "creeper", "spider", "enderman", "slime", "rewards",
	"peaceful", "burrow"}

local function run()
	wait(1)
	hb_test_build_arena()
	wait(1)
	home()
	mcl_gamemode.set_gamemode(player, "survival")
	guard = true
	wait(1)
	if want("lifecycle") then
		test_lifecycle()
	end
	if want("revert") then
		test_revert()
	end
	if want("hostile") then
		test_hostile()
	end
	if want("awaken_all") then
		test_awaken_all()
	end
	local keys = {}
	for _, spec in pairs(hb.registered_bosses) do
		keys[#keys + 1] = spec
	end
	table.sort(keys, function(a, b) return a.key < b.key end)
	-- Bosses blast holes in the arena (Sizzlebottom digs through the
	-- floor), so every test gets a fresh one.
	local function fresh_arena()
		clear_entities()
		hb_test_build_arena()
		wait(0.3)
	end
	for _, spec in ipairs(keys) do
		if want("boss_" .. spec.key) or want("bosses") then
			fresh_arena()
			test_boss(spec)
		end
	end
	for _, name in ipairs(MECHANICS) do
		if want("mech_" .. name) or want("mechanics") then
			log("INFO mechanics: %s", name)
			fresh_arena()
			mechanics[name]()
		end
	end
	clear_entities()
end

local MODE = core.settings:get("hb_test_mode") or "selftest"
if MODE == "shots" then
	dofile(core.get_modpath("hb_test") .. "/shots.lua")
end

core.register_on_joinplayer(function(p)
	if p:get_player_name() ~= "tester" then
		return
	end
	if MODE == "shots" then
		hb_test_start_shots(p)
		return
	end
	player = p
	co = coroutine.create(run)
	core.after(1, resume)
end)
