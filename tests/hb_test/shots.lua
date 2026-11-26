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
	local fs = {"formspec_version[4]size[16,9.5]bgcolor[#202028ee]"}
	for i, name in ipairs(items) do
		local x = ((i - 1) % 4) * 4 + 0.3
		local y = math.floor((i - 1) / 4) * 2.2 + 0.3
		fs[#fs + 1] = ("item_image[%f,%f;1.6,1.6;%s]"):format(x, y, name)
		local desc = core.registered_items[name].description:match("^[^\n]+")
		fs[#fs + 1] = ("label[%f,%f;%s]"):format(x + 1.7, y + 0.8, core.formspec_escape(desc))
	end
	return table.concat(fs)
end

local function run()
	wait(1)
	hb_test_build_arena()
	wait(1.5)
	player:set_pos(CENTER)
	mcl_gamemode.set_gamemode(player, "creative")
	player:hud_set_flags({crosshair = false, wielditem = false})
	wait(1)
	local specs = {}
	for _, spec in pairs(hb.registered_bosses) do
		if ONLY == "" or spec.key:find(ONLY, 1, true) then
			specs[#specs + 1] = spec
		end
	end
	table.sort(specs, function(a, b) return a.key < b.key end)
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
		end
		shot(spec.key .. "_2full")
	end
	clear()
	core.show_formspec("tester", "hb_test:rewards", rewards_formspec())
	shot("rewards")
end

function hb_test_start_shots(p)
	player = p
	co = coroutine.create(run)
	core.after(1, resume)
end
