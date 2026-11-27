# Mac-pleSEA

An unofficial Mac launcher for MapleStory SEA. It sets MapleSEA up inside Nexon's own MapleStory Mac wrapper, lets you pick how the game's DirectX 11 reaches Metal, and starts the game.

<p align="center">
  <img src="docs/setup-light.png" width="360" alt="Mac-pleSEA setup steps">
  <img src="docs/screenshot-dark.png" width="360" alt="Mac-pleSEA graphics layer picker">
</p>

Not affiliated with, endorsed by or supported by Nexon or the MapleStory SEA publisher. MapleStory is a trademark of Nexon.

## What it does

**Setup**, following the steps of a community guide on running MapleSEA through the Mac client Nexon released for MapleStory (GMS):

1. Install Nexon's MapleStory Mac launcher and open it once
2. Install MapleSEA into the launcher's Wine environment with the installer you download
3. Write a locked `.ms-launch-args` file so the wrapper starts MapleSEA instead of opening Nexon's website
4. Copy `MapleStory.app` from the launcher to Applications

**Graphics layer**, switchable before each launch:

| Layer | Route | Notes |
| --- | --- | --- |
| Nexon original | DirectX 11 → wined3d → OpenGL → Metal | What Nexon ships |
| Wine on Vulkan | DirectX 11 → wined3d → Vulkan → Metal | Same files, Vulkan renderer through MoltenVK |
| DXMT | DirectX 11 → DXMT → Metal | Open source, downloaded from [3Shain/dxmt](https://github.com/3Shain/dxmt) and checked by SHA-256 |
| D3DMetal | DirectX 11 → D3DMetal → Metal | From Apple's Game Porting Toolkit, which you download yourself |

**Performance overlay**: turns the Metal HUD (FPS and frame times) on or off. It needs a Metal-based layer, so it is unavailable on OpenGL.

## Install

1. Download `Mac-pleSEA.zip` from [Releases](../../releases) and move `Mac-pleSEA.app` to Applications
2. The app is not notarized, so the first time, right-click it and choose Open. Or run `xattr -dr com.apple.quarantine /Applications/Mac-pleSEA.app`
3. Follow the setup steps in the app

Requirements: an Apple Silicon Mac on macOS 14 or later, Nexon's MapleStory Mac launcher, and the MapleSEA installer.

### Optional layers

- **DXMT**: press Download on its row
- **D3DMetal**: download the Game Porting Toolkit from [Apple Developer](https://developer.apple.com/games/game-porting-toolkit/) (free developer account), then press Import GPTK and choose the `.dmg`. Apple's licence does not allow redistributing it, so it is not included here

## How switching works

Mac-pleSEA keeps a one-time backup of Nexon's DirectX files in `~/Library/Application Support/Mac-pleSEA/backup`, taken while they are untouched, and restores them before installing a different layer. Picking Nexon original puts everything back. A launcher update from Nexon also restores its own files, so pick your layer and launch again afterwards.

D3DMetal's Mac-side libraries are installed as symlinks to one shared library, as Apple ships them. Copying them as separate files gives each DLL its own state, and MapleStory then crashes on start.

## Build from source

```sh
scripts/build.sh            # needs Xcode or the Command Line Tools
open build/Mac-pleSEA.app
```

## Status

Version 1.0 was built and used on one Apple Silicon Mac that was already set up by hand. The graphics switching is tested there. The setup steps (running the installer, writing the launch file, copying the app) follow the guide but have not yet been run from scratch, so please open an issue if one of them fails for you.

## Risks

This changes files inside Nexon's MapleStory launcher and runs the game next to its anti-cheat. Use it at your own risk with your account. Performance stays bound by Rosetta translating the game's own code, so the layers mostly differ in how steady the frame times are.

## Credits

- The MapleSEA setup steps come from a community guide posted on Reddit
- [DXMT](https://github.com/3Shain/dxmt) by 3Shain, MIT licence
- D3DMetal and the Game Porting Toolkit by Apple
- Nexon's Mac wrapper is built on CodeWeavers CrossOver

## Licence

MIT, see [LICENSE](LICENSE). This covers Mac-pleSEA's own code only.
