---@meta
--- Wesnoth 1.18 Lua API type stubs for LuaLS
--- Grow these as we encounter new runtime bugs — see CONTRIBUTING note at bottom.

-----------------------------------------------------------
-- Core engine table
-----------------------------------------------------------

---@class wesnoth
---@field current wesnoth.current
---@field sides wesnoth.side[]|wesnoth.sides
---@field unit_types table<string, wesnoth.unit_type>
---@field races table<string, wesnoth.race>
---@field scenario wesnoth.scenario_info
---@field map wesnoth.map
---@field game_events wesnoth.game_events
---@field interface wesnoth.interface
---@field units wesnoth.units_module
---@field sync wesnoth.sync
---@field effects table<string, fun(u: wesnoth.unit, cfg: table)> custom [effect] apply_to= handlers
---@field paths table
---@field schedule table
---@field terrain_types table<string, table>
---@field experimental table
---@field audio table
---@field wml_conditionals table<string, fun(cfg: table): boolean>
wesnoth = {}

---@param path string
---@return any
function wesnoth.dofile(path) end

---@param path string
---@return any
function wesnoth.require(path) end

---@param domain string
---@return fun(str: string): string
function wesnoth.textdomain(domain) end

---@param value boolean
function wesnoth.allow_undo(value) end

---@param type_id string
function wesnoth.add_known_unit(type_id) end

---@class wesnoth.current
---@field side integer
---@field turn integer
---@field event_context wesnoth.event_context
---@field map wesnoth.map_proxy

---@class wesnoth.event_context
---@field x1 integer?
---@field y1 integer?
---@field x2 integer?
---@field y2 integer?
---@field damage_inflicted integer? in "attacker hits" and "defender hits"

---@class wesnoth.scenario_info
---@field turns integer
---@field difficulty string
---@field resources table[]
---@field modifications table[]

-----------------------------------------------------------
-- Sides
-----------------------------------------------------------

---@class wesnoth.side
---@field side integer
---@field gold integer
---@field recall_cost integer
---@field recruit string[] Array of unit type IDs (NOT a comma-separated string)
---@field variables table<string, any>
---@field name string
---@field controller string "human"|"ai"|"null"
---@field team_name string
---@field num_villages integer
---@field side_name string
---@field is_local boolean played on this machine
---@field village_support integer
---@field base_income integer
---@field starting_location table

---@class wesnoth.sides
---@field is_enemy fun(a: integer, b: integer): boolean
---@field find fun(filter: table): wesnoth.side[]
local _sides = {}

-----------------------------------------------------------
-- Units
-----------------------------------------------------------

---@class wesnoth.units_module
local _units = {}

---@param x integer
---@param y integer
---@return wesnoth.unit?
---@overload fun(id: string): wesnoth.unit?
function _units.get(x, y) end

---@param filter table
---@return wesnoth.unit[]
function _units.find_on_map(filter) end

---@param cfg table
---@return wesnoth.unit
function _units.create(cfg) end

---@param filter table
---@return wesnoth.unit[]
function _units.find_on_recall(filter) end

---@param u wesnoth.unit
---@param terrain string terrain code
---@return integer
function _units.movement_on(u, terrain) end

---@param u wesnoth.unit
---@param category string
---@param modification table
---@param write_to_mods boolean?
function _units.add_modification(u, category, modification, write_to_mods) end

---@param u wesnoth.unit
---@param terrain string terrain code
---@return integer
function _units.chance_to_be_hit(u, terrain) end

---@class wesnoth.unit
---@field resting boolean
---@field x integer
---@field y integer
---@field side integer
---@field type string
---@field name string
---@field canrecruit boolean
---@field level integer
---@field experience integer
---@field max_experience integer
---@field hitpoints integer
---@field max_hitpoints integer
---@field moves integer
---@field max_moves integer
---@field variables table<string, any>
---@field __cfg table
---@field id string
---@field cost integer
---@field status table<string, boolean>
---@field extra_recruit string[] what this leader can recruit besides its side
---@field advances_to string[]
---@field attacks wesnoth.attack_type[]
local _unit = {}

---@param x? integer|wesnoth.location
---@param y? integer
---@param fire_event? boolean
function _unit:to_map(x, y, fire_event) end

---@param filter table
---@param loc any?
---@return boolean
function _unit:matches(filter, loc) end

---@param filter table
---@param category string?
function _unit:remove_modifications(filter, category) end

---@param damage_type string
---@param attacker boolean?
---@param loc any?
---@return integer resistance in percent (blade 20 = takes 80%)
function _unit:resistance_against(damage_type, attacker, loc) end

---@param terrain string terrain code
---@return integer
function _unit:movement_on(terrain) end

---@param category string
---@param modification table
function _unit:add_modification(category, modification) end

---@param animate boolean?
---@param fire_events boolean?
function _unit:advance(animate, fire_events) end

function _unit:erase() end

---@class wesnoth.unit_type
---@field advances_from string[]
---@field name string
---@field image string
---@field race string Race ID string
---@field level integer
---@field cost integer
---@field max_hitpoints integer
---@field max_experience integer
---@field max_moves integer
---@field alignment string "lawful"|"neutral"|"chaotic"|"liminal"
---@field advances_to string[]
---@field attacks wesnoth.attack_type[]
---@field icon string
---@field id string
---@field variation_name string
---@field variations table<string, wesnoth.unit_type>
---@field __cfg table

---@class wesnoth.attack_type
---@field description string
---@field damage integer
---@field number integer
---@field type string
---@field range string "melee"|"ranged"
---@field name string

---@class wesnoth.race
---@field name string

-----------------------------------------------------------
-- Map
-----------------------------------------------------------

---@class wesnoth.map
local _map = {}

---Returns 6 adjacent hex locations.
---@param x integer
---@param y integer
---@return wesnoth.location, wesnoth.location, wesnoth.location, wesnoth.location, wesnoth.location, wesnoth.location
---@overload fun(loc: wesnoth.location): wesnoth.location, wesnoth.location, wesnoth.location, wesnoth.location, wesnoth.location, wesnoth.location
function _map.get_adjacent_hexes(x, y) end

---@param filter table
---@return wesnoth.location[]
function _map.find(filter) end

---@param loc1 wesnoth.location|wesnoth.unit|integer
---@param loc2 wesnoth.location|wesnoth.unit|integer
---@param x2? integer
---@param y2? integer
---@return integer
function _map.distance_between(loc1, loc2, x2, y2) end

---@return integer? side nil (or 0) when nobody owns it
function _map.get_owner(x, y) end

---@param loc wesnoth.location|integer[]
---@param side integer
---@param fire_event boolean?
function _map.set_owner(loc, side, fire_event) end

---@param cfg table
function _map.add_label(cfg) end

---@class wesnoth.location
---@field x integer
---@field y integer

---@class wesnoth.map_proxy
---@field playable_width integer
---@field playable_height integer
---@field border_size integer
---@field on_board fun(self: wesnoth.map_proxy, x: integer|wesnoth.location, y?: integer): boolean
---@field [wesnoth.location] string Terrain code at location

-----------------------------------------------------------
-- Interface
-----------------------------------------------------------

---@class wesnoth.interface
local _iface = {}

---@param x integer
---@param y integer
---@return table[] Array of item tables
function _iface.get_items(x, y) end

---@param x integer
---@param y integer
---@param name string?
function _iface.remove_item(x, y, name) end

---@param x integer
---@param y integer
---@param text string
---@param color string?
function _iface.float_label(x, y, text, color) end

---@param speaker string
---@param message? string
function _iface.add_chat_message(speaker, message) end

---@return integer
function _iface.get_viewing_side() end

---@return wesnoth.unit?
function _iface.get_displayed_unit() end

---@return boolean
function _iface.is_skipping_messages() end

---@param ... any
function _iface.game_display(...) end

-----------------------------------------------------------
-- Game events
-----------------------------------------------------------

---@class wesnoth.game_events
local _events = {}

---@param name string
---@param func fun(ec: wesnoth.event_context)
---@param priority? number
---@return function
function _events.add_repeating(name, func, priority) end

---@param cfg table
function _events.add(cfg) end

---@param name string
---@param x integer?
---@param y integer?
---@return boolean
function _events.fire(name, x, y, x2, y2) end

-----------------------------------------------------------
-- Sync
-----------------------------------------------------------

---@class wesnoth.sync
local _sync = {}

---@param description string|function
---@param func? fun(): table
---@param ai_func? fun(): table
---@param side? integer
---@return table
---@overload fun(func: function, ai_func?: function, side?: integer): table
function _sync.evaluate_single(description, func, ai_func, side) end

---@param description string
---@param func fun(side: integer): table
---@param random_func? fun(side: integer): table for sides without a player
---@param sides integer[]
---@return table<integer, table>
function _sync.evaluate_multiple(description, func, random_func, sides) end

-----------------------------------------------------------
-- WML actions (partial — add as needed)
-----------------------------------------------------------

---@class wesnoth.wml_actions
---@field message fun(cfg: table)
---@field unit fun(cfg: table)
---@field item fun(cfg: table)
---@field label fun(cfg: table)
---@field lift_fog fun(cfg: table)
---@field open_help fun(cfg: table)
---@field recall fun(cfg: table)
---@field allow_recruit fun(cfg: table)
---@field set_recruit fun(cfg: table)
---@field event fun(cfg: table)
---@field wc2_objectives fun(cfg: table)
---@field wc2_set_recall_cost fun(cfg: table)
---@field wc2_fix_colors fun(cfg: table)
---@field [string] fun(cfg: table) any WML action: wesnoth.wml_actions.<tag>{...}
wesnoth.wml_actions = {}

-----------------------------------------------------------
-- CONTRIBUTING: When you hit a runtime error that LuaLS
-- would have caught, add the relevant type here. Keep
-- stubs minimal — only fields/signatures we actually use.
-----------------------------------------------------------
