@echo off
echo === luacheck (globals, unused vars, Lua 5.3) ===
luacheck lua/wc3/poi.lua lua/wc3/shop.lua lua/wc3/dialog_utils.lua lua/wc3/upgrades.lua lua/wc3/config.lua lua/campaign_main.lua
echo.
echo === lua-language-server (types, API signatures) ===
lua-language-server --check . --checklevel=Warning
