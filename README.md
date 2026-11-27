# Mac-pleSEA

An unofficial Mac launcher for MapleStory SEA. It sets MapleSEA up inside Nexon's own MapleStory Mac wrapper, lets you pick how the game's DirectX 11 reaches Metal, and starts the game.

<p align="center">
  <img src="docs/setup-light.png" width="360" alt="Mac-pleSEA downloading the MapleSEA client, file 15 of 40">
  <img src="docs/screenshot-dark.png" width="360" alt="Mac-pleSEA graphics layer picker">
</p>

Not affiliated with, endorsed by or supported by Nexon or the MapleStory SEA publisher. MapleStory is a trademark of Nexon.

## What it does

**One-click setup.** Press Install everything and the app runs each step in order, with progress and resumable downloads:

1. **Nexon's Mac launcher**, downloaded from Nexon's own update feed and checked against Nexon's Ed25519 signing key before it is unpacked to Applications. No administrator password. Nexon's Wine then creates its bottle on first use
2. **The MapleSEA full client**, read from the [official download page](https://www.maplesea.com/download/gameclient) so it is always the current version. Every part is checked against the MD5 the page lists, and interrupted downloads resume
3. **Silent install** of the client into Nexon's Wine (the client ships an Inno Setup installer), then the page's latest minor patch. The downloaded parts, about 80 GB, are removed afterwards
4. **A locked `.ms-launch-args`** so the wrapper starts MapleSEA instead of opening Nexon's website
5. **`MapleStory.app`** copied to Applications, and DXMT fetched so a Metal layer is ready for the first launch

It checks for about 165 GB of free space before downloading, since the parts and the installed game are on disk together for a while.

**Graphics layer**, switchable before each launch:

| Layer | Route | Notes |
| --- | --- | --- |
| Nexon original | DirectX 11 → wined3d → OpenGL → Metal | What Nexon ships |
| Wine on Vulkan | DirectX 11 → wined3d → Vulkan → Metal | Same files, Vulkan renderer through MoltenVK |
| DXMT | DirectX 11 → DXMT → Metal | Open source, downloaded from [3Shain/dxmt](https://github.com/3Shain/dxmt) and checked by SHA-256 |
| D3DMetal | DirectX 11 → D3DMetal → Metal | From Apple's Game Porting Toolkit, which you download yourself |

**Performance overlay**: turns the Metal HUD (FPS and frame times) on or off. It needs a Metal-based layer, so it is unavailable on OpenGL.

## Install

1. Download **`Mac-pleSEA.dmg`** from [Releases](../../releases/latest)
2. Open it and drag **Mac-pleSEA** into **Applications**
3. Open Mac-pleSEA from Applications. The first time, macOS blocks it, because the app is not notarized by Apple (that needs a paid developer account). Allow it once:
   1. On the "cannot verify" message, press **Done**
   2. Open **System Settings → Privacy & Security**
   3. Under Security, next to "Mac-pleSEA was blocked", press **Open Anyway**
   4. Confirm with your password or Touch ID and press **Open Anyway** again

   From then on it opens normally. The same steps are in the disk image as `If macOS blocks it.txt`
4. Press **Install everything**

Requirements: an Apple Silicon Mac on macOS 14 or later, and about 165 GB free during setup.

<details>
<summary>Check the download, or allow it from Terminal</summary>

Each release also has a `.sha256` file, built by GitHub Actions from this repository:

```sh
shasum -a 256 -c Mac-pleSEA.dmg.sha256
```

Instead of System Settings you can clear the quarantine flag. Only do this for a copy from this repository's releases:

```sh
xattr -dr com.apple.quarantine /Applications/Mac-pleSEA.app
```

A `.zip` of the app is attached to each release as well.
</details>

### Optional layers

- **DXMT**: press Download on its row
- **D3DMetal**: download the Game Porting Toolkit from [Apple Developer](https://developer.apple.com/games/game-porting-toolkit/) (free developer account), then press Import GPTK and choose the `.dmg`. Apple's licence does not allow redistributing it, so it is not included here

## How switching works

Mac-pleSEA keeps a one-time backup of Nexon's DirectX files in `~/Library/Application Support/Mac-pleSEA/backup`, taken while they are untouched, and restores them before installing a different layer. Picking Nexon original puts everything back. A launcher update from Nexon also restores its own files, so pick your layer and launch again afterwards.

D3DMetal's Mac-side libraries are installed as symlinks to one shared library, as Apple ships them. Copying them as separate files gives each DLL its own state, and MapleStory then crashes about 15 seconds after the security screen. The full investigation, cause and manual fix are in [docs/D3DMETAL.md](docs/D3DMETAL.md).

## Build from source

```sh
scripts/build.sh            # needs Xcode or the Command Line Tools
open build/Mac-pleSEA.app
```

## Status

Built and used on one Apple Silicon Mac. Tested there: graphics switching, the overlay switch, reading the download page (40 files and the v255.3 patch, MD5s confirmed), Nexon's signature check (a valid zip passes, a modified one fails) and unpacking the launcher. Not yet run end to end on a fresh Mac: the full 80 GB download and the silent install under Wine. Please open an issue if a step fails for you.

## Risks

This changes files inside Nexon's MapleStory launcher and runs the game next to its anti-cheat. Use it at your own risk with your account. Performance stays bound by Rosetta translating the game's own code, so the layers mostly differ in how steady the frame times are.

## Credits

- The MapleSEA setup steps come from the [r/MapleSEA guide](https://www.reddit.com/r/MapleSEA/comments/1v3gn9r/guide_running_maplesea_on_apple_silicon_mac_nonvm/)
- See also [hoshinoht/MaplestorySEA-Macos](https://github.com/hoshinoht/MaplestorySEA-Macos), an installer built on the same guide
- [DXMT](https://github.com/3Shain/dxmt) by 3Shain, MIT licence
- D3DMetal and the Game Porting Toolkit by Apple
- Nexon's Mac wrapper is built on CodeWeavers CrossOver

## Licence

MIT, see [LICENSE](LICENSE). This covers Mac-pleSEA's own code only.
