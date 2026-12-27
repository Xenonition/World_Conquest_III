-- Test: knockback moves survivors, never the dead. Run by tests/knockback.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_knockback")

t.run(function()
	for x = 3, 9 do for y = 3, 9 do wesnoth.current.map[{ x, y }] = "Gg" end end
	for _i, u in ipairs(wesnoth.units.find_on_map {}) do u:erase() end
	local function attacker(x, y, damage)
		local u = wesnoth.units.create { type = "Spearman", side = 1, id = "knocker" .. x, random_traits = false }
		u:to_map(x, y)
		u = wesnoth.units.get(x, y)
		u:add_modification("object", { wml.tag.effect { apply_to = "attack", range = "melee",
			set_damage = damage, set_attacks = 1, wml.tag.set_specials { mode = "append",
				wml.tag.chance_to_hit { id = "sure", value = 100, cumulative = false },
				wml.tag.damage { id = "knockback_loti", name = "knockback" } } } })
		return u
	end
	local function defender(x, y, id)
		local u = wesnoth.units.create { type = "Spearman", side = 2, id = id, random_traits = false }
		u:to_map(x, y)
		return wesnoth.units.get(x, y)
	end
	local function attack(ax, ay, dx, dy)
		wesnoth.wml_actions.do_command { wml.tag.attack { weapon = 0, defender_weapon = -1,
			wml.tag.source { x = ax, y = ay }, wml.tag.destination { x = dx, y = dy } } }
	end

	-- a survivor is knocked one hex back (the attacker is north of it, so it goes south)
	attacker(5, 4, 1)
	defender(5, 5, "survivor")
	attack(5, 4, 5, 5)
	local s = wesnoth.units.get("survivor")
	t.check(s and s.x == 5 and s.y == 6 and s.hitpoints > 0, "the survivor is knocked back to 5,6: "
		.. (s and (s.x .. "," .. s.y .. " " .. s.hitpoints .. " HP") or "gone"))

	-- a unit the attack kills dies where it stands
	attacker(8, 4, 500)
	defender(8, 5, "victim")
	attack(8, 4, 8, 5)
	local v = wesnoth.units.get("victim")
	t.check(not v, "the killed unit is gone, not knocked away: "
		.. (v and (v.x .. "," .. v.y .. " " .. v.hitpoints .. " HP") or ""))
	local alive_dead = {}
	for _i, u in ipairs(wesnoth.units.find_on_map {}) do
		if u.hitpoints <= 0 then alive_dead[#alive_dead + 1] = u.id .. " " .. u.hitpoints end
	end
	t.check(#alive_dead == 0, "no unit on the map at 0 HP or less: " .. table.concat(alive_dead, ", "))
end)
