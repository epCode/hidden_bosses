-- Hidden Bosses: some passive animals are secretly bosses.

local modname = core.get_current_modname()
local modpath = core.get_modpath(modname)

mcla_hidden_bosses = {
	modname = modname,
	S = core.get_translator(modname),
	registered_bosses = {}, -- boss entity name -> boss spec
	animal_to_boss = {},    -- animal entity name -> boss entity name
}

local hb = mcla_hidden_bosses
local settings = core.settings

local function num(key, default)
	return tonumber(settings:get("mcla_hidden_bosses_" .. key)) or default
end

local function flag(key, default)
	return settings:get_bool("mcla_hidden_bosses_" .. key, default)
end

hb.settings = {
	chance = num("chance", 0.05),
	allow_babies = flag("allow_babies", false),
	allow_pets = flag("allow_pets", false),
	max_active = num("max_active", 4),
	spacing = num("spacing", 48),
	calm_time = num("calm_time", 45),
	griefing = flag("griefing", true) and settings:get_bool("mobs_griefing", true),
	break_hardness = num("break_hardness", 3.5),
	block_drops = flag("block_drops", true),
	health_mult = num("health_multiplier", 1.0),
	damage_mult = num("damage_multiplier", 1.0),
	hints = flag("hints", true),
	announce = flag("announce", true),
}

function hb.boss_enabled(key)
	return flag("enable_" .. key, true)
end

local function load(file)
	dofile(modpath .. "/src/" .. file .. ".lua")
end

load("util")
load("projectiles")
load("api")
load("minions")
load("trigger")
load("items")

for _, boss in ipairs({"cow", "mooshroom", "sheep", "pig", "chicken", "rabbit", "horse", "llama"}) do
	local f = io.open(modpath .. "/src/bosses/" .. boss .. ".lua")
	if f then
		f:close()
		load("bosses/" .. boss)
	end
end

load("commands")
