# Vector Storm: a twin stick shooter in neon lines, written in Lua.
#
#   cmake -B build -G Ninja -DPICO_SDK_PATH=$HOME/pico-sdk
#   ninja -C build                     -> build/VECTOR.CVP
#
# and copy the .CVP into the card's /PLUGINS folder (docs/getting-started.md).
# The game is src/main.lua, built into the plugin (docs/lua.md, "A script as
# a plugin"). It has no OPENS, so the menu lists it on Home under Apps.
cmake_minimum_required(VERSION 3.13)
include(cmake/parrotcart.cmake)
project(vector_storm C CXX ASM)
parrotcart_init()

# The same source makes the same file, whenever and wherever it's built (your
# Mac today, GitHub's release build tomorrow): __DATE__ and __TIME__ come from
# SOURCE_DATE_EPOCH, fixed here (2026-12-13).
set(BUILD_EPOCH 1797120000)
set(CMAKE_C_COMPILER_LAUNCHER ${CMAKE_COMMAND} -E env SOURCE_DATE_EPOCH=${BUILD_EPOCH})
set(CMAKE_CXX_COMPILER_LAUNCHER ${CMAKE_COMMAND} -E env SOURCE_DATE_EPOCH=${BUILD_EPOCH})

add_executable(vector_storm)

# The features (docs/features.md). Lua always needs PSRAM and CARD. The game
# reads USB pads and a USB keyboard. Each feature left out gives Lua more
# fast memory, so there's no MOUSE or MIDI_IN.
cvcart_features(vector_storm PSRAM CARD PADS KEYBOARD)

# The game, and the folder its best scores go in (VECTOR.SAV)
parrotcart_lua(vector_storm MAIN src/main.lua HOME "/Vector Storm")

# The plugin (docs/plugin-rules.md): the ID is ours for good; the version
# is the release's tag without its v.
cvcart_plugin(vector_storm ID parrotcart.vectorstorm NAME "Vector Storm" VERSION 0.1.1 BY "Parrot Cart"
              HOME "/Vector Storm" ICON src/icon.txt README CART-README.md FILE VECTOR.CVP)
set_property(TARGET vector_storm APPEND PROPERTY LINK_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/src/icon.txt)
