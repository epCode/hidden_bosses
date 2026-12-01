-- Peaceful players: people who don't want to fight bosses. No boss
-- awakens near them, bosses and their minions never go after them, and
-- nothing a boss does can hurt or shove them. In turn they can't hurt a
-- boss, so the list is no way to farm boss rewards.
--
-- The list is the mcla_hidden_bosses_peaceful_players setting plus the
-- names added in game with /hb_peaceful (kept in mod storage).

local hb = mcla_hidden_bosses
local S = hb.S
local mob_class = mcl_mobs.mob_class
local storage = core.get_mod_storage()

local KEY = "peaceful_players"

local from_settings = {}
for name in (core.settings:get("mcla_hidden_bosses_peaceful_players") or ""):gmatch("[^,%s]+") do
	from_settings[name] = true
end

local listed = core.deserialize(storage:get_string(KEY)) or {}

local function save()
	storage:set_string(KEY, core.serialize(listed))
end

-- `who` is a player ObjectRef or a player name.
function hb.is_peaceful(who)
	if type(who) ~= "string" then
		if not who or not who:is_valid() or not who:is_player() then
			return false
		end
		who = who:get_player_name()
	end
	return from_settings[who] or listed[who] or false
end

-- Adds (on = true) or removes a name. Returns false when the setting
-- keeps the name on the list anyway.
function hb.set_peaceful(name, on)
	listed[name] = on or nil
	save()
	return on or not from_settings[name]
end

-- Is `obj` a boss or one of the creatures a boss called in?
function hb.boss_side(obj)
	local ent = obj and obj:is_valid() and obj:get_luaentity()
	return ent and (ent._hb_boss or ent._hb_minion) and true or false
end

-- A peaceful player within `radius` of `pos`, if any.
function hb.peaceful_near(pos, radius)
	for _, player in ipairs(core.get_connected_players()) do
		if hb.is_peaceful(player) and vector.distance(player:get_pos(), pos) <= radius then
			return player
		end
	end
	return nil
end

-- Living players near `pos` that bosses may fight.
function hb.fighters_near(pos, radius)
	local out = {}
	for _, player in ipairs(hb.players_near(pos, radius)) do
		if not hb.is_peaceful(player) then
			out[#out + 1] = player
		end
	end
	return out
end

-- Bosses and minions don't target them (Mineclonia's targeting asks this).
local orig_allowed = mob_class.attack_player_allowed
function mob_class:attack_player_allowed(player)
	if (self._hb_boss or self._hb_minion) and hb.is_peaceful(player) then
		return false
	end
	return orig_allowed(self, player)
end

-- Whatever a boss or minion does to them (blows, blasts, arrows) does
-- nothing. Runs early so nothing later counts it as a hit.
mcl_damage.register_modifier(function(obj, damage, reason)
	if obj:is_player() and hb.is_peaceful(obj)
		and (hb.boss_side(reason.source) or hb.boss_side(reason.direct)) then
		return 0
	end
end, 50)

------------------------------------------------------------------------
-- /hb_peaceful
------------------------------------------------------------------------

-- Is a boss fighting `player` right now (it targets them, or they hit it)?
local function in_a_fight(player)
	for ent in pairs(hb.active) do
		if ent.object:is_valid() then
			local rt = hb.rt(ent)
			if rt.target == player or rt.last_hitter == player
				or ent._hb_provoker == player:get_player_name() then
				return true
			end
		end
	end
	return false
end

local function list_text()
	local names = {}
	for name in pairs(from_settings) do
		names[#names + 1] = name
	end
	for name in pairs(listed) do
		if not from_settings[name] then
			names[#names + 1] = name
		end
	end
	if #names == 0 then
		return S("Nobody is on the peaceful list.")
	end
	table.sort(names)
	return S("Peaceful players: @1", table.concat(names, ", "))
end

local function status(name)
	if hb.is_peaceful(name) then
		return S("You are on the peaceful list: bosses leave you alone, and you can't hurt them.")
	end
	return S("You are not on the peaceful list.")
end

core.register_chatcommand("hb_peaceful", {
	params = S("[on | off | list | add <name> | remove <name>]"),
	description = S("Peaceful list: bosses never fight these players or awaken near them"),
	func = function(name, param)
		local args = param:trim():split(" ")
		local cmd, who = (args[1] or ""):lower(), args[2]
		local admin = core.check_player_privs(name, {server = true})
		if cmd == "" then
			return true, status(name)
		elseif cmd == "list" then
			return true, list_text()
		elseif cmd == "on" or cmd == "off" then
			if not admin and not hb.settings.peaceful_self then
				return false, S("Only admins can change the peaceful list on this server.")
			end
			local on = cmd == "on"
			if not admin and on then
				local player = core.get_player_by_name(name)
				if player and in_a_fight(player) then
					return false, S("Not in the middle of a fight! Get away from the boss first.")
				end
			end
			if not hb.set_peaceful(name, on) then
				return false, S("The server settings keep you on the peaceful list.")
			end
			return true, status(name)
		elseif cmd == "add" or cmd == "remove" then
			if not admin then
				return false, S("You need the server privilege to change other players.")
			end
			if not who or who == "" then
				return false, S("Give a player name.")
			end
			local on = cmd == "add"
			if not hb.set_peaceful(who, on) then
				return false, S("@1 is in the mcla_hidden_bosses_peaceful_players setting; take them out there.", who)
			end
			return true, on and S("@1 is now peaceful.", who) or S("@1 is no longer peaceful.", who)
		end
		return false, S("Use: /hb_peaceful [on | off | list | add <name> | remove <name>]")
	end,
})
