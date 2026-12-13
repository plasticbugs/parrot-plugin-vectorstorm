# Vector Storm

A twin stick shooter made of neon lines, for Parrot Cart on the ColecoVision. Shapes pour into the field. Shoot them and they break into shards. Fly through the shards to climb the colors from red to white. Each color multiplies your points and powers up your shots. Losing a ship drops you two colors.

Your ship drifts a little, like a ship in space, so let go early to stop where you want.

Copy `VECTOR.CVP` into the card's `/PLUGINS` folder and start it from Apps on the menu's Home page.

## Controls

On the console's controller:

- Stick: move
- Keypad 1 to 9: fire eight ways, and 5 aims at the nearest shape
- Left fire: shoot ahead
- Right fire, or keypad 0: a nova, which clears every shape
- Keypad #: pause

On a USB game pad:

- Left stick: move
- Right stick: fire
- L or R: a nova
- Start (+): pause

On a USB keyboard:

- W A S D: move
- Arrow keys: fire
- Space: a nova
- P or Enter: pause

On any of them:

- RESET, or both fire buttons and \* held for 2 seconds (Select and Start on a USB pad): back to the cart's menu

## What it needs

- The five best scores are saved in `/Vector Storm/VECTOR.SAV`. Make the folder `/Vector Storm` on the card for them. Without it the game plays the same but forgets the scores when you turn it off.
- Game pads and a keyboard go in a powered USB hub, and the hub into the cart, because the cart can't power them.

## Credits

- Lua 5.4.8, by Roberto Ierusalimschy, Luiz Henrique de Figueiredo and Waldemar Celes at PUC-Rio, MIT: <https://www.lua.org>
- Parrot Cart plugin template and SDK, by the Parrot Cart contributors, MIT: <https://github.com/plasticbugs/parrot-plugin-template>
- TinyUSB, by Ha Thach and contributors, MIT: <https://github.com/hathach/tinyusb>
- OGX-Mini's Xbox pad drivers, by wiredOpposite, OpenStickCommunity, Jason Skuby and Ryan Wendland, MIT: <https://github.com/wiredopposite/OGX-Mini>
- Raspberry Pi Pico SDK, BSD 3-Clause: <https://github.com/raspberrypi/pico-sdk>

## License

MIT. See LICENSE. Lua keeps its own MIT license, in `lua/vendor/lua-5.4.8/LICENSE`. THIRD-PARTY.md lists the parts that came from other projects.

## Building

The game is `src/main.lua`, a Lua script that the build puts inside the plugin (docs/lua.md, "A script as a plugin"). It is the same file as the Lua plugin's example `vector.lua`. To build `build/VECTOR.CVP`:

```sh
cmake -B build -G Ninja \
  -DPICO_SDK_PATH=$HOME/pico-sdk
ninja -C build
```

- `sim/lua.sh src --run` plays it in a window, with sound and controls (its scores go in `src/VECTOR.SAV`, which git leaves out)
- `test/run.sh` plays it on a model of the console, with a card and without one, and `sim/test.sh` does the same in the simulator (docs/testing.md)
- docs/getting-started.md: installing the tools, and using the card
- docs/release-checklist.md: what to check before you tag a release
