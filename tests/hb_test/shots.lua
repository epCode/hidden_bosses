-- Screenshot mode: poses every boss in front of the camera and logs
-- "HB_SHOT <label>" for tests/shots.sh to capture the window.

local hb = mcla_hidden_bosses
local M = hb.modname .. ":"
local CENTER = vector.new(0, 41, 0)
local ONLY = core.settings:get("hb_test_only") or ""

local co, player

local function log(fmt, ...)
	core.log("action", "HB_" .. string.format(fmt, ...))
end

local function resume()
	local ok, err = coroutine.resume(co)
	if not ok then
		log("STATE crash %s", debug.traceback(co, err))
		log("DONE")
	elseif coroutine.status(co) == "dead" then
		log("DONE")
	end
end

local function wait(s)
	core.after(s, resume)
	coroutine.yield()
end

local function shot(label)
	wait(0.4)
	log("SHOT %s", label)
	wait(1.0)
end

local function clear()
	for _, ent in pairs(core.luaentities) do
		local n = ent.name or ""
		if n:find("^" .. hb.modname) or n:find("^mobs_mc:") or n == "__builtin:item" then
			ent.object:remove()
		end
	end
end

local function look_at(pos, height)
	local eye = vector.offset(player:get_pos(), 0, 1.6, 0)
	local d = vector.subtract(vector.offset(pos, 0, height or 0, 0), eye)
	player:set_look_horizontal(math.atan2(-d.x, d.z))
	player:set_look_vertical(-math.atan2(d.y, math.sqrt(d.x * d.x + d.z * d.z)))
end

local function find(name)
	for _, ent in pairs(core.luaentities) do
		if ent.name == name and not ent.removed then
			return ent
		end
	end
end

local function rewards_formspec()
	local items = {}
	for name, def in pairs(core.registered_items) do
		if name:find("^" .. hb.modname .. ":") and (def.groups or {}).hb_reward then
			items[#items + 1] = name
		end
	end
	table.sort(items)
	local rows = math.ceil(#items / 4)
	local fs = {("formspec_version[4]size[16,%f]bgcolor[#202028ee]"):format(rows * 1.3 + 0.4)}
	for i, name in ipairs(items) do
		local x = ((i - 1) % 4) * 4 + 0.3
		local y = math.floor((i - 1) / 4) * 1.3 + 0.3
		fs[#fs + 1] = ("item_image[%f,%f;1.1,1.1;%s]"):format(x, y, name)
		local desc = core.registered_items[name].description:match("^[^\n]+")
		fs[#fs + 1] = ("label[%f,%f;%s]"):format(x + 1.25, y + 0.55, core.formspec_escape(desc))
	end
	return table.concat(fs)
end

-- Action shots: survival player held in place, boss forced into a move.
local hold_at
core.register_globalstep(function()
	if hold_at and player and player:is_valid() then
		if player:get_hp() < 20 then
			player:set_hp(20)
		end
		if not player:get_attach() then
			player:set_pos(hold_at)
			player:set_velocity(vector.zero())
		end
	end
end)

local ACTIONS = {
	{"chicken", "skyborne", 2.6, "chicken_flying", 2.5},
	{"rabbit", "burrow", 1.4, "rabbit_mound"},
	{"llama", "great_gob", 1.7, "llama_gob"},
	{"mooshroom", "shroom_mines", 2.4, "mooshroom_mines"},
	{"sheep", "wool_barrage", 0.9, "sheep_barrage"},
	{"pig", "belly_flop", 1.35, "pig_flop", 3},
	{"mooshroom", "spore_burst", 1.1, "mooshroom_spores"},
	{"wolf", "howl", 1.4, "wolf_pack"},
	{"polar_bear", "snow_spray", 1.4, "polar_bear_snow"},
	{"polar_bear", "glacier_slam", 1.3, "polar_bear_slam"},
	{"cat", "stalk", 1.2, "cat_stalking"},
	{"zombie", "horde_call", 1.3, "zombie_horde"},
	{"zombie", "long_grab", 0.75, "zombie_grab"},
	{"skeleton", "great_draw", 1.6, "skeleton_draw", 4},
	{"skeleton", "arrow_rain", 1.3, "skeleton_arrow_rain"},
	{"creeper", "detonate", 1.5, "creeper_swelling", 3},
	{"creeper", "creeperlings", 1.2, "creeper_creeperlings"},
	{"spider", "egg_sacs", 1.2, "spider_egg_sacs"},
	{"spider", "web_shot", 0.7, "spider_webs"},
	{"enderman", "stare_down", 1.0, "enderman_stare", 5},
		{"slime", "bounce_slam", 1.0, "slime_bounce", 4},
	{"magma_cube", "gel_glob", 0.8, "magma_globs", 2},
}

local function projectile_lineup()
	clear()
	player:set_pos(CENTER)
	player:set_look_horizontal(0)
	player:set_look_vertical(0.15)
	wait(0.5)
	local kinds = {"great_gob", "shroom_mine", "boss_egg", "mudball", "wool_block", "boss_spit",
		"spore_bomb", "thunder_egg", "player_gob", "ice_chunk", "great_arrow", "bone_shard", "web_glob",
		"powder_keg", "hurled_block", "rain_arrow", "gel_glob", "mining_charge"}
	for i, kind in ipairs(kinds) do
		local row = i <= 10 and 0 or 1
		local col = i <= 10 and i or i - 10
		local p = vector.offset(CENTER, (col - 5.5) * 0.9, 1.9 - row * 1.1, 4)
		local obj, ent = hb.launch(kind, p, vector.zero(), player)
		if ent then
			ent.def = table.copy(ent.def)
			ent.def.lifetime = 30
			ent.def.on_step = function() return false end
			ent.def.on_hit_object = function() return false end
			obj:set_acceleration(vector.zero())
		end
	end
	local m = core.add_entity(vector.offset(CENTER, 0, -0.2, 7), M:sub(1, -2) .. ":mound")
	wait(1)
	log("SHOT projectiles")
	wait(0.8)
	for _, ent in pairs(core.luaentities) do
		if ent._hb_projectile then
			ent.object:remove()
		end
	end
	if m then
		m:remove()
	end
end

local function action_shots()
	projectile_lineup()
	mcl_gamemode.set_gamemode(player, "survival")
	hold_at = vector.copy(CENTER)
	for _, a in ipairs(ACTIONS) do
		local key, ability, delay, label, height = a[1], a[2], a[3], a[4], a[5]
		if ONLY == "" or key:find(ONLY, 1, true) then
			clear()
			wait(0.3)
			local spec = hb.registered_bosses[M .. key]
			local pos = vector.offset(CENTER, 0, 0.5, 12)
			core.add_entity(pos, spec.name, core.serialize({
				_hb_state = "awaken", _hb_provoker = "tester", _hb_from = spec.animal,
			}))
			wait(hb.GROW_TIME + 0.3)
			local boss = find(spec.name)
			if boss then
				boss.object:set_pos(pos)
				boss._hb_gcd = 99
				hb.force_ability(boss, ability, player, pos)
				wait(delay)
				look_at(boss.object:get_pos(), height or 1.5)
				log("SHOT %s", label)
				wait(0.8)
			end
		end
	end
	-- Stunned cow and a half-shorn sheep.
	if ONLY == "" or ONLY == "cow" then
		clear()
		wait(0.3)
		local pos = vector.offset(CENTER, 0, 0.5, 10)
		core.add_entity(pos, M .. "cow", core.serialize({_hb_state = "awaken", _hb_provoker = "tester"}))
		wait(hb.GROW_TIME + 0.3)
		local boss = find(M .. "cow")
		if boss then
			hb.stun(boss, 5, "stunned")
			look_at(boss.object:get_pos(), 3.5)
			shot("cow_stunned")
		end
	end
	if ONLY == "" or ONLY == "sheep" then
		clear()
		wait(0.3)
		local pos = vector.offset(CENTER, 0, 0.5, 9)
		core.add_entity(pos, M .. "sheep", core.serialize({_hb_state = "awaken", _hb_provoker = "tester"}))
		wait(hb.GROW_TIME + 0.3)
		local boss = find(M .. "sheep")
		if boss then
			boss._hb_wool = 2
			hb.stun(boss, 5)
			boss._hb_spec.on_activate(boss)
			look_at(boss.object:get_pos(), 2)
			shot("sheep_half_shorn")
		end
	end
	if ONLY == "" or ONLY == "horse" then
		clear()
		wait(0.3)
		local pos = vector.offset(CENTER, 0, 0.5, 4)
		core.add_entity(pos, M .. "horse", core.serialize({_hb_state = "awaken", _hb_provoker = "tester"}))
		wait(hb.GROW_TIME + 0.3)
		local boss = find(M .. "horse")
		if boss then
			hold_at = nil
			boss._hb_winded = true
			player:set_pos(vector.offset(boss.object:get_pos(), -(boss._hb_half + 1), 0, 0))
			boss:on_rightclick(player)
			wait(1.6)
			player:set_look_vertical(0.3)
			log("SHOT horse_rodeo")
			wait(0.8)
			local rider = hb.rt(boss).rider
			if rider then
				rider:set_detach()
			end
		end
	end
	if ONLY == "" or ONLY == "silkline" then
		-- Swinging on a Silkline web, first and third person.
		clear()
		hold_at = nil
		local beam = vector.offset(CENTER, 0, 12, 10)
		for x = -1, 1 do
			for z = -1, 1 do
				core.set_node(vector.offset(beam, x, 0, z), {name = "mcl_core:stone"})
			end
		end
		player:set_pos(CENTER)
		wait(0.8)
		local orig = hb.web_controls
		hb.web_controls = function()
			return {}
		end
		look_at(beam, -0.45)
		core.registered_items[M .. "silkline"].on_use(ItemStack(M .. "silkline"), player, {type = "nothing"})
		wait(0.8)
		look_at(beam, -0.45)
		wait(0.1)
		log("SHOT silkline_swing")
		wait(0.5)
		player:set_camera({mode = "third"})
		look_at(beam, -0.45)
		wait(0.4)
		log("SHOT silkline_swing_third")
		wait(0.5)
		player:set_camera({mode = "any"})
		core.registered_items[M .. "silkline"].on_use(ItemStack(M .. "silkline"), player, {type = "nothing"})
		wait(0.5)
		hb.web_controls = orig
		for x = -1, 1 do
			for z = -1, 1 do
				core.remove_node(vector.offset(beam, x, 0, z))
			end
		end
	end
	hold_at = nil
	mcl_gamemode.set_gamemode(player, "creative")
end

local function run()
	wait(1)
	hb_test_build_arena()
	wait(1.5)
	player:set_pos(CENTER)
	mcl_gamemode.set_gamemode(player, "creative")
	player:hud_set_flags({crosshair = false, wielditem = false})
	-- Hold the camera on the arena: right after joining, the tester can
	-- still be falling through blocks that haven't loaded yet.
	hold_at = vector.copy(CENTER)
	wait(2)
	local specs = {}
	for _, spec in pairs(hb.registered_bosses) do
		if ONLY == "" or spec.key:find(ONLY, 1, true) then
			specs[#specs + 1] = spec
		end
	end
	table.sort(specs, function(a, b) return a.key < b.key end)
	if core.settings:get_bool("hb_test_actions_only", false) then
		specs = {}
	end
	for _, spec in ipairs(specs) do
		clear()
		player:set_pos(CENTER)
		wait(0.5)
		local pos = vector.offset(CENTER, 0, 0, 11)
		local animal = core.add_entity(pos, spec.animal)
		wait(0.3)
		local ae = animal and animal:get_luaentity()
		if ae then
			if ae.set_color then
				ae:set_color("unicolor_white")
			end
			ae:set_yaw(math.pi)
			hb.awaken(ae, player)
		end
		wait(0.2)
		look_at(pos, 1.5)
		wait(1.6)
		shot(spec.key .. "_1grow")
		wait(1.8)
		local boss = find(spec.name)
		if boss then
			boss:set_yaw(math.pi)
			look_at(boss.object:get_pos(), boss.collisionbox[5] * 0.45)
			local props = boss.object:get_properties()
			log("STATE %s at %s (camera at %s) size %s skin %s", spec.key, core.pos_to_string(boss.object:get_pos(), 1),
				core.pos_to_string(player:get_pos(), 1), core.pos_to_string(props.visual_size, 2),
				core.serialize(props.textures):sub(8, 120))
		end
		shot(spec.key .. "_2full")
	end
	hold_at = nil
	action_shots()
	clear()
	core.show_formspec("tester", "hb_test:rewards", rewards_formspec())
	shot("rewards")
end

function hb_test_start_shots(p)
	player = p
	co = coroutine.create(run)
	core.after(1, resume)
end
