-- Hidden Bosses: some animals and monsters are secretly bosses.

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
	hostile_chance = num("hostile_chance", 0.02),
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
	peaceful_radius = num("peaceful_radius", 32),
	peaceful_self = flag("peaceful_self", true),
}

function hb.boss_enabled(key)
	return flag("enable_" .. key, true)
end

local function load(file)
	dofile(modpath .. "/src/" .. file .. ".lua")
end

load("util")
load("peaceful")
load("projectiles")
load("api")
load("minions")
load("trigger")
load("items")

local function load_if_present(file)
	local f = io.open(modpath .. "/src/" .. file .. ".lua")
	if f then
		f:close()
		load(file)
	end
end

local BOSSES = {
	-- Animals.
	"cow", "mooshroom", "sheep", "pig", "chicken", "rabbit", "horse", "llama",
	"wolf", "polar_bear", "cat",
	-- Monsters.
	"zombie", "skeleton", "creeper", "spider", "enderman", "slime",
}

-- Rewards first: they exist even when their boss is turned off.
for _, boss in ipairs(BOSSES) do
	load_if_present("rewards/" .. boss)
end
for _, boss in ipairs(BOSSES) do
	load_if_present("bosses/" .. boss)
end

load("commands")
