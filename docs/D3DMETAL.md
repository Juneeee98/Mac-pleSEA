# Running MapleStory SEA on D3DMetal

Notes from getting MapleSEA (v255, DirectX 11, 64-bit) to run on Apple's D3DMetal inside Nexon's MapleStory Mac wrapper (CrossOver 25.0.1, OEM build `oem-maplestory-na-ngl`). Mac-pleSEA applies all of this for you. This page is for anyone doing it by hand, or debugging a similar setup.

## The issue

With D3DMetal from the Game Porting Toolkit copied into the wrapper, the game passed the Nexon security screen and then closed about 15 seconds later. The game's own crash reporter (`CrashReportClient.exe`) opened. DXMT worked in the same setup.

Wine's log (`--debugmsg +seh,+loaddll`) showed a call to address 0 right after the game loaded `LSFG.dll`:

```
dispatch_exception code=c0000005 (EXCEPTION_ACCESS_VIOLATION) flags=0 addr=0000000000000000
dispatch_exception rip=0000000000000000 rsp=000000000011c7e8
```

## The cause

The D3DMetal files were installed wrong, not D3DMetal itself.

In Apple's package, `redist/lib/wine/x86_64-unix/` holds `d3d11.so`, `dxgi.so`, `d3d12.so` and others, and **every one of them is a symlink to the same library**, `../../external/libd3dshared.dylib`:

```
d3d11.so -> ../../external/libd3dshared.dylib
dxgi.so  -> ../../external/libd3dshared.dylib
...
```

A plain `cp` follows those links and writes seven separate files. macOS then loads each as its own library with its own global state, where Apple's layout loads one library shared by all of them.

That matters because D3DMetal's Mac side keeps a table of Win32 functions it calls back into, like `GetMonitorInfoW`. Only `dxgi.dll` fills it: it imports those functions from `user32.dll` and hands the table over at startup. `d3d11.dll` never does. With one shared library, `d3d11.so` sees the table `dxgi.so` filled. With separate copies, `d3d11.so` has its own empty table.

The crash chain:

1. The game creates its DirectX 11 device, and D3DMetal asks which monitor the window is on
2. That runs `WineMonitor::QueryDescription` in `d3d11.so`
3. It calls `GetMonitorInfoW` through slot `0x30` of `d3d11.so`'s own Win32 table, which is empty
4. The call goes to address 0 and the game crashes

How it was traced: Wine's `+unwind` channel showed the caller of address 0 was a Mac-side frame. Matching that address against the process memory map (`vmmap`) put it at offset `0xd895` in `d3d11.so`. Disassembling there (`otool -tV`) showed `WineMonitor::QueryDescription` calling through a pointer at `gWin32Dispatch + 0x30`, which `PatchWin32DispatchFunctions` labels as `GetMonitorInfoW`. Comparing the libraries then showed `d3d11.so` and `dxgi.so` had identical layouts, and Apple's originals turned out to be symlinks.

## The fix

Install the Mac-side files the way Apple ships them, keeping the symlinks:

```sh
GPTK="/Volumes/Evaluation environment for Windows games 4.0 beta 3/redist/lib"   # mounted from the GPTK disk image
WINE="/Applications/MapleStory Launcher.app/Contents/SharedSupport/maplestoryna/lib/wine"
UNIX="$WINE/x86_64-unix"

cp "$GPTK/external/libd3dshared.dylib" "$UNIX/"
ditto "$GPTK/external/D3DMetal.framework" "$UNIX/D3DMetal.framework"
for f in d3d10.so d3d11.so d3d12.so d3d12core.so dxgi.so nvapi64.so; do
  ln -s libd3dshared.dylib "$UNIX/$f"
done
```

`libd3dshared.dylib` finds `D3DMetal.framework` through `@loader_path`, so the framework sits next to it.

The Windows-side DLLs (`d3d10.dll`, `d3d11.dll`, `d3d12.dll`, `d3d12core.dll`, `dxgi.dll`, `nvapi64.dll` from `redist/lib/wine/x86_64-windows/`) go in two places, because the wrapper's bottle keeps full copies of Wine's DirectX DLLs in its own `system32`:

- `…/maplestoryna/lib/wine/x86_64-windows/`
- `~/Library/Application Support/MapleStoryNA/BuiltinBottles/default/drive_c/windows/system32/`, which is a link into the wrapper's `support/default` folder

Back up the originals from both places first. `Resources/switch-graphics.sh` in this repository does all of this, including the backup and the restore.

## Things that looked like the cause but were not

- **`LSFG.dll` and the game's Smart AI Correction setting.** The crash came right after `LSFG.dll` loaded, and turning the setting off changed nothing. It loads during graphics setup, just before the device is created
- **A missing DirectX feature in D3DMetal.** No DirectX function lookup failed. The empty slot was D3DMetal's own Win32 callback, not a DirectX method
- **`D3DM_WINE_UNIX_CALL=1`.** This environment variable makes D3DMetal fill part of the table itself, but it did not help with the copied libraries and is not needed once the symlinks are right
- **The anti-cheat.** BlackCipher ran normally. The crash is in graphics setup

## Result

With the symlinks in place the game runs on D3DMetal, and the Metal HUD shows it as GPTK. On an M3 Pro it performs about the same as DXMT: MapleStory sends many small draw calls and the game's own code runs through Rosetta, so the CPU, not the translation layer, sets the frame rate.

Tested with Game Porting Toolkit 4.0 beta 3, Nexon's launcher 0.0.31 (CrossOver 25.0.1) and MapleSEA v255.
