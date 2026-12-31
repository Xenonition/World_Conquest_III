-- Short stat lines for abilities and weapon specials (0.25): numbers, not prose, e.g.
-- "Adjacent allies +25% damage" instead of the WML description. Shown wherever a list explains
-- abilities (gacha, invest, item cards, WoCopedia unit and buff pages); the full description
-- stays on the ability's or special's own WoCopedia page.
--
-- short.of(kind, tag, cfg): kind "ability" or "special", tag the WML tag ("heals", "damage"...),
-- cfg its attributes. A line written below by key wins; else one is built from the WML values
-- for the tags whose numbers say it all; else nil (the test lists those: every ability and
-- special a player can meet has a line).

local _ = wesnoth.textdomain 'wesnoth-wc'

local M = {}

local function str(v) return v ~= nil and tostring(v) or "" end
local function num(v) return tonumber(v) end
local function signed(n) return (n >= 0 and "+" or "-") .. tostring(math.abs(n)) end

-- by "ability:<id>" / "special:<id>" (the WoCopedia's keys); LotI's custom abilities, and
-- everything whose effect sits in a filter or in Lua rather than in the tag's numbers
M.TEXT = {
	-- abilities
	["ability:absorb_loti"] = _ "When hit: heals %d HP",
	["ability:ambush"] = _ "Hides in forest",
	["ability:diversion"] = _ "Enemy with your ally behind it: -20% chance to hit",
	["ability:alliance_loti"] = _ "Adjacent allies with alliance +35% damage",
	["ability:anathema_loti"] = _ "Adjacent allies -30% damage",
	["ability:antisocial"] = _ "Adjacent allies -20% damage",
	["ability:aura of power"] = _ "Adjacent allies +20% damage, +10% resistances",
	["ability:autocast_loti"] = _ "Melee hit on offense: casts a random fire spell",
	["ability:backstab_leadership_loti"] = _ "Adjacent allies: melee backstab",
	["ability:bezoar"] = _ "Fearless, undead, healthy, tenacity",
	["ability:blood drinking loti"] = _ "Heals 5% of the damage adjacent units take",
	["ability:burrow"] = _ "Hides in forest or sand after resting a turn",
	["ability:cancer_loti"] = _ "Poisoned at the start of its turn",
	["ability:charge_leadership_loti"] = _ "Adjacent allies: melee deals and takes +50% damage",
	["ability:concealment"] = _ "Hides in villages",
	["ability:cowardice_loti"] = _ "Ends its moves alone: gets its moves back, loses its attack",
	["ability:curing"] = _ "Cures adjacent allies' poison",
	["ability:dark aura loti"] = _ "Poisons adjacent enemies each turn",
	["ability:deathaura_loti"] = _ "Adjacent enemies: %d arcane damage and poison each turn (can't kill)",
	["ability:distract"] = _ "Allies ignore enemy ZoC next to it",
	["ability:drain_leadership_loti"] = _ "Adjacent allies: melee drains 25%",
	["ability:evisceration_loti"] = _ "On a kill: nearby allies heal 10 HP",
	["ability:exile_loti"] = _ "+10% resistances with no adjacent allies (max 70%)",
	["ability:feeding"] = _ "+1 max HP per kill",
	["ability:firststrike_leadership_loti"] = _ "Adjacent allies: first strike",
	["ability:flaming radiance loti"] = _ "Adjacent enemies: 8 fire damage a turn, +8 each turn they stay (can't kill)",
	["ability:forsaken_loti"] = _ "+20% resistances with no adjacent allies (max 70%)",
	["ability:freezing_loti"] = _ "Slows adjacent enemies each turn",
	["ability:from the ashes loti"] = _ "Below 20 HP when attacked: heals 40, 40 fire damage to nearby enemies (once per 10 turns)",
	["ability:frostbite_loti"] = _ "Takes 24 cold damage at the start of its turn",
	["ability:hate speech loti"] = _ "Adjacent allies: +1 damage per offensive hit (halves each turn)",
	["ability:killhunger_loti"] = _ "On a kill: heals 4 HP",
	["ability:leadership"] = _ "Adjacent lower-level allies +25% damage per level of difference",
	["ability:leadership loti 3"] = _ "Leadership as a level 3 unit",
	["ability:leadership loti 4"] = _ "Leadership as a level 4 unit",
	["ability:leadership loti 5"] = _ "Leadership as a level 5 unit",
	["ability:leadership loti 6"] = _ "Leadership as a level 6 unit",
	["ability:leech_loti"] = _ "Adjacent enemies -2 HP a turn, healing it (can't kill)",
	["ability:lesser nightstalk loti"] = _ "Invisible at night while not moving",
	["ability:martyrdom_loti"] = _ "Each hit it takes: adjacent allies +1 damage (halves each turn)",
	["ability:mockery_loti"] = _ "Each enemy miss: heals 2 HP",
	["ability:murderlust_loti"] = _ "A kill on its own turn: heals 8 HP",
	["ability:marksman_leadership_loti"] = _ "Adjacent allies: ranged marksman",
	["ability:necromancy_loti"] = _ "Becomes a lich when it dies",
	["ability:nightstalk"] = _ "Invisible at night",
	["ability:northfrost aura loti"] = _ "Slows enemies within 2 hexes each turn",
	["ability:parasite_loti"] = _ "Adjacent allies -4 HP a turn, healing it (can't kill)",
	["ability:penetrate_loti"] = _ "+1 move after attacking",
	["ability:poison_leadership_loti"] = _ "Adjacent allies: attacks poison",
	["ability:producer_loti"] = _ "Sometimes earns gold",
	["ability:relentless tide loti"] = _ "Adjacent allies +10% resistances a turn (stacks, halves each turn)",
	["ability:retribution_loti"] = _ "When hit: the attacker takes 25% of the damage as fire",
	["ability:royalty"] = _ "Adjacent lower-level allies +30% damage",
	["ability:shield_loti"] = _ "Adjacent allies +%d%% resistances (max 60%%)",
	["ability:steadfast"] = _ "Resistances ×2 on defense (max 50%)",
	["ability:steals_loti"] = _ "Melee hits: a chance to earn gold",
	["ability:submerge"] = _ "Hides in deep water",
	["ability:tax collector loti"] = _ "Hits: a chance to take gold from its own side",
	["ability:teleport"] = _ "Teleports between its side's empty villages (1 move)",
	["ability:tenacity"] = _ "Weaknesses halved on defense",
	["ability:thorns aura loti"] = _ "Attackers of adjacent allies take 4 pierce damage (can kill)",
	["ability:thorns_loti"] = _ "Attackers take 4 pierce damage (can kill)",
	["ability:triggerable_loti"] = _ "+1 damage each time it's hit (halves each turn)",
	["ability:twilightstalk_loti"] = _ "Invisible at dawn and dusk",
	["ability:unforgiving_loti"] = _ "+50% fire damage vs unit types that hit it in the last 5 turns",
	["ability:unholy hunger loti"] = _ "Killing a living unit: heals 10, +3 max HP; -1 max HP each turn without a kill",
	["ability:unholybane_loti_16"] = _ "Adjacent enemies -16 HP a turn",
	["ability:unyielding_loti"] = _ "Resistances ×2 on defense (max 70%)",
	["ability:vindictive_loti"] = _ "+1 damage when an adjacent ally is hit (halves each turn)",
	["ability:wardrums_loti"] = _ "Adjacent allies +2 moves each turn",
	["ability:wc2_corruption"] = _ "Adjacent enemies -6 HP a turn (can't kill)",
	["ability:wc3_anchor"] = _ "+10% resistances per adjacent enemy (max +30%)",
	["ability:wc3_lone_mender"] = _ "One wounded adjacent ally +16 HP a turn (no cure)",
	["ability:wc3_plague_banner"] = _ "Adjacent enemies -15% resistances, adjacent allies -10%",
	["ability:wrath_loti"] = _ "+1 damage per offensive hit (halves each turn)",
	["ability:zeal_loti"] = _ "Resistances ×2 on offense (max 70%)",
	-- weapon specials
	["special:absorb"] = _ "Takes %d%% less damage",
	["special:anarchy_loti"] = _ "+50% damage vs lawful units",
	["special:anger_loti"] = _ "Offense: both sides strike twice as often",
	["special:arcane_damage"] = _ "Deals arcane instead, when that hurts more",
	["special:backstab"] = _ "Offense: ×2 damage with an ally behind the target",
	["special:chaotic loti"] = _ "+25% damage at night, -25% by day",
	["special:cleave_loti"] = _ "Also hits the 2 hexes beside the target for 50%; then -2 damage (halves each turn)",
	["special:cone_loti"] = _ "Offense: hits around and behind the target for 50% and 25%; then -6 damage (halves each turn)",
	["special:dazzle_loti"] = _ "Each hit: enemy -3% chance to hit (halves each turn)",
	["special:devastating_blow"] = _ "%d%% a hit: target loses 20%% HP (can't kill)",
	["special:disintegrate_loti"] = _ "2% a hit: instant kill",
	["special:distant attack loti"] = _ "Offense: no counter-attack",
	["special:doom_loti"] = _ "Offensive hit: enemy -5% resistances (halves each turn)",
	["special:duelist"] = _ "+50% damage when no other unit is next to either fighter",
	["special:explosive slow loti"] = _ "Offense: slows the enemies next to the target",
	["special:explosive_loti"] = _ "Units next to the target take 75%; then -10 damage (halves each turn)",
	["special:extra damage 5 impact loti"] = _ "+5 impact damage per hit",
	["special:greater backstab loti"] = _ "Offense: ×2.5 damage with an ally behind the target",
	["special:greater infect loti"] = _ "Poisons; dies poisoned: rises as a Soulless",
	["special:hit and run loti"] = _ "Regains half its max moves after attacking",
	["special:horrid_loti_dummy"] = _ "Offense: enemy counter-attack -33% damage",
	["special:hose_loti"] = _ "Offense: hits many enemies behind and around the target; then -12 damage (halves each turn)",
	["special:iceform_loti"] = _ "Takes 33% less cold, blade and pierce damage",
	["special:incinerate_loti"] = _ "Burns: -16 HP a turn until cured (can kill)",
	["special:infect_loti"] = _ "Poisons; dies poisoned: rises as a Walking Corpse",
	["special:kamikaze sprint loti"] = _ "Offense: takes all the enemy's strikes first, then hits the line behind for ½, ¼…",
	["special:killjoy_loti"] = _ "A kill: +1 strike on all attacks (halves each turn)",
	["special:knockback_loti"] = _ "Offense: pushes the target back 1 hex",
	["special:lawful loti"] = _ "+25% damage by day, -25% at night",
	["special:leeches_loti"] = _ "Heals 10% of the damage dealt, also from undead",
	["special:lesser lethargy loti"] = _ "Each hit: enemy -1 damage (halves each turn)",
	["special:lethargy_loti"] = _ "Each hit: enemy -2 damage (halves each turn)",
	["special:lord of the flies loti"] = _ "×3 damage vs flies",
	["special:lurk_loti"] = _ "Offense: ×2 damage vs a target with no adjacent allies",
	["special:mayhem_loti"] = _ "Offensive hit: enemy -1 strike (halves each turn)",
	["special:mind_raid_loti"] = _ "Each hit: steals 2 XP",
	["special:misanthropia_loti"] = _ "×2 damage vs humans",
	["special:misdraconia_loti"] = _ "×2 damage vs drakes",
	["special:misdryadia_loti"] = _ "×2 damage vs elves",
	["special:misnania_loti"] = _ "×2 damage vs dwarves",
	["special:misorcia_loti"] = _ "×2 damage vs orcs",
	["special:nosferatu gorge loti"] = _ "Offense: a chance a hit (by level) to kill and take its HP",
	["special:parry_loti"] = _ "Offense: each defender miss makes your next strike hit",
	["special:pierce_loti"] = _ "Offense: the enemy behind the target takes 50%; then -2 damage (halves each turn)",
	["special:purify_loti"] = _ "Killing an undead brings it back alive",
	["special:raijers saloon loti"] = _ "Offense: a chance a hit (by level) to kill; its HP heal it and nearby allies",
	["special:sense of purpose loti"] = _ "Each hit: +1% chance to hit (halves each turn)",
	["special:shockwave_loti"] = _ "Slows; offense: enemies next to the target pushed 1 hex, 8 impact damage",
	["special:slow"] = _ "Slows: halves damage and movement until its turn ends",
	["special:soul annihilation loti"] = _ "1% a hit: kills; its HP hit nearby enemies as arcane",
	["special:soul extraction loti"] = _ "1% a hit: kills and summons a Ghost",
	["special:soul thrash loti"] = _ "Offense, 1% a hit: kills; its level adds to wrath",
	["special:spell_suck"] = _ "+%d HP per magic hit",
	["special:stun"] = _ "Hit: target loses its ZoC until its next turn",
	["special:suck"] = _ "+%d HP per blade, pierce, impact or arcane hit",
	["special:supreme knockback loti"] = _ "Offense: each hit pushes the target up to 5 hexes",
	["special:swarm"] = _ "Strikes scale with HP %",
	["special:trickery_loti"] = _ "Offensive hit: enemy -5% defense (halves each turn)",
	["special:uber backstab loti"] = _ "Offense: ×3 damage with an ally behind the target",
	["special:unholybane_loti"] = _ "×3 damage vs undead",
	["special:wc2_disengage"] = _ "+1 move after combat",
	["special:wc3_bloodprice"] = _ "Heals 100% of the damage dealt; -4 HP a turn (can't kill)",
	["special:wc3_flurry"] = _ "×2 strikes at ½ damage",
	["special:wc3_gamble"] = _ "Chance to hit exactly 50%, +50% damage",
	["special:wc3_pack_hunter"] = _ "+10% damage per other ally next to the target (max +30%)",
	["special:wct_fury"] = _ "Up to 3 rounds of combat",
}

-- Written lines for what comes in several strengths: the attribute their %d is ("less": 100% minus multiply)
M.STRENGTH = {
	["ability:absorb_loti"] = "value",
	["ability:deathaura_loti"] = "damage",
	["ability:shield_loti"] = "add",
	["special:absorb"] = "less",
	["special:devastating_blow"] = "devastating_blow",
	["special:spell_suck"] = "suck",
	["special:suck"] = "suck",
}

local function less_damage(cfg) return math.floor(100 - 100 * (num(cfg.multiply) or 1) + 0.5) end

-- The name to show: these have one name for every strength
function M.name(cfg)
	if cfg.id == "absorb" and cfg.multiply then return string.format("%s (%d%%)", str(cfg.name), less_damage(cfg)) end
	if cfg.id == "suck" and cfg.suck then return string.format(tostring(_ "suck %s"), str(cfg.suck)) end
	if cfg.id == "spell_suck" and cfg.suck then return string.format(tostring(_ "spell suck %s"), str(cfg.suck)) end
	if cfg.id == "devastating_blow" and cfg.devastating_blow then
		return string.format(tostring(_ "%s%% devastating blow"), str(cfg.devastating_blow))
	end
	return cfg.name
end

local function has_child(cfg, tag)
	for _i, c in ipairs(cfg) do if c[1] == tag then return true end end
	return false
end

local function when(cfg)
	if cfg.active_on == "offense" then return tostring(_ " on offense") end
	if cfg.active_on == "defense" then return tostring(_ " on defense") end
	return ""
end

-- who an aura ability reaches: "Adjacent allies", "Adjacent enemies", "Adjacent units", or ""
local function who(cfg)
	if not has_child(cfg, "affect_adjacent") then return "" end
	local allies = cfg.affect_allies ~= false and cfg.affect_allies ~= "no"
	local enemies = cfg.affect_enemies == true or cfg.affect_enemies == "yes"
	if allies and enemies then return tostring(_ "Adjacent units") end
	if enemies then return tostring(_ "Adjacent enemies") end
	return tostring(_ "Adjacent allies")
end

local function types(cfg)
	local t = str(cfg.apply_to)
	if t == "" or t:find("blade") and t:find("pierce") and t:find("impact") and t:find("fire") and t:find("cold") and t:find("arcane") then
		return tostring(_ "resistances")
	end
	return (t:gsub(",", "/"):gsub("%s", "")) .. " " .. tostring(_ "resistance")
end

local function generate(kind, tag, cfg)
	local value, add, sub, mult = num(cfg.value), num(cfg.add), num(cfg.sub), num(cfg.multiply)
	local stacks = (cfg.cumulative == true or cfg.cumulative == "yes") and tostring(_ " (stacks)") or ""
	if kind == "ability" then
		if tag == "heals" and value then
			local cure = cfg.poison == "cured" and tostring(_ ", cures poison")
				or cfg.poison == "slowed" and tostring(_ ", stops poison") or ""
			if value < 0 then return nil end
			return string.format(tostring(_ "Heals adjacent allies %d HP a turn%s"), value, cure)
		elseif tag == "regenerate" and value then
			return string.format(tostring(_ "Heals %d HP a turn, cures poison"), value)
		elseif tag == "illuminates" and value then
			return string.format(tostring(_ "Light %s%% here and adjacent"), signed(value))
		elseif tag == "leadership" and (value or add) then
			local w = who(cfg)
			if w == "" then return nil end
			return string.format("%s %s%% %s%s", w, signed(value or add), tostring(_ "damage"), stacks)
		elseif tag == "chance_to_hit" and add then
			local w = who(cfg)
			if w == "" then return nil end
			return string.format("%s %s%% %s%s", w, signed(add), tostring(_ "chance to hit"), when(cfg))
		elseif tag == "resistance" and (add or sub) and not has_child(cfg, "filter_self") then
			local n = add or -sub
			local w = who(cfg)
			local max = num(cfg.max_value) and string.format(tostring(_ " (max %d%%)"), num(cfg.max_value)) or ""
			return string.format("%s%s%s%% %s%s%s%s", w, w ~= "" and " " or "", signed(n), types(cfg), when(cfg), max, stacks)
		elseif tag == "skirmisher" and not has_child(cfg, "affect_adjacent") then
			return tostring(_ "Ignores enemy ZoC")
		end
		return nil
	end
	if has_child(cfg, "filter_opponent") or has_child(cfg, "filter_self") then return nil end
	if tag == "chance_to_hit" then
		if sub and cfg.apply_to == "opponent" then
			return string.format(tostring(_ "Enemy chance to hit -%d%%%s"), sub, when(cfg))
		elseif value and (cfg.cumulative == true or cfg.cumulative == "yes") then
			return string.format(tostring(_ "Chance to hit at least %d%%%s"), value, when(cfg))
		elseif value then
			return string.format(tostring(_ "Chance to hit %d%%%s"), value, when(cfg))
		end
	elseif tag == "damage" and mult then
		if cfg.apply_to == "both" then
			return string.format(tostring(_ "×%s damage dealt and taken%s"), str(cfg.multiply), when(cfg))
		elseif cfg.apply_to == "opponent" then return nil end
		return string.format(tostring(_ "×%s damage%s"), str(cfg.multiply), when(cfg))
	elseif tag == "attacks" and mult and cfg.apply_to ~= "both" then
		return string.format(tostring(_ "×%s strikes%s"), str(cfg.multiply), when(cfg))
	elseif tag == "berserk" and value then
		return string.format(tostring(_ "Up to %d rounds of combat"), value)
	elseif tag == "drains" then
		return string.format(tostring(_ "Heals %d%% of the damage dealt"), value or 50)
	elseif tag == "plague" and cfg.type then
		local ut = wesnoth.unit_types[cfg.type]
		return string.format(tostring(_ "Kills rise as %s"), ut and tostring(ut.name) or str(cfg.type))
	elseif tag == "poison" then return tostring(_ "Poisons: -8 HP a turn until cured")
	elseif tag == "slow" then return tostring(_ "Slows: halves damage and movement until its turn ends")
	elseif tag == "firststrike" then return tostring(_ "Strikes first, even on defense")
	elseif tag == "petrifies" then return tostring(_ "Turns the target to stone")
	end
	return nil
end

function M.of(kind, tag, cfg)
	local key = kind .. ":" .. str(cfg and cfg.id)
	local line = M.TEXT[key]
	local strength = line and M.STRENGTH[key]
	if strength then
		return string.format(tostring(line), strength == "less" and less_damage(cfg) or num(cfg[strength]) or 0)
	end
	if line then return tostring(line) end
	return cfg and generate(kind, tag, cfg) or nil
end

return M
