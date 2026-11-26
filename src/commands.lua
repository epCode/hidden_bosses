-- /hidden_boss <type>: wake a boss in front of you (for testing and
-- admins). /hidden_boss with no argument lists the types.

local hb = mcla_hidden_bosses
local S = hb.S

local function boss_keys()
	local keys = {}
	for _, spec in pairs(hb.registered_bosses) do
		keys[#keys + 1] = spec.key
	end
	table.sort(keys)
	return keys
end

core.register_chatcommand("hidden_boss", {
	params = S("<type>"),
	description = S("Awaken a hidden boss in front of you"),
	privs = {give = true},
	func = function(name, param)
		local player = core.get_player_by_name(name)
		if not player then
			return false, S("You must be online.")
		end
		param = param:trim()
		if param == "" then
			return true, S("Boss types: @1", table.concat(boss_keys(), ", "))
		end
		local spec = hb.registered_bosses[hb.modname .. ":" .. param]
		if not spec then
			return false, S("Unknown boss type. Boss types: @1", table.concat(boss_keys(), ", "))
		end
		local dir = player:get_look_dir()
		local pos = vector.offset(player:get_pos(), dir.x * 6, 0.5, dir.z * 6)
		local obj = core.add_entity(pos, spec.name, core.serialize({
			_hb_state = "awaken",
			_hb_provoker = name,
			_hb_from = spec.animal,
		}))
		if not obj then
			return false, S("Could not spawn the boss here.")
		end
		return true, S("@1 awakens.", spec.title)
	end,
})
