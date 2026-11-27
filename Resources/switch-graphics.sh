#!/bin/bash
# Mac-pleSEA: switch the DirectX 10/11/12 backend of Nexon's MapleStory Mac wrapper.
# Usage: switch-graphics.sh original | dxmt | d3dmetal | status
# Data (downloads and the backup of Nexon's files) lives in $MACPLESEA_DATA.
set -e
MODE="$1"
K="${MACPLESEA_DATA:-$HOME/Library/Application Support/Mac-pleSEA}"; BK="$K/backup"
W="/Applications/MapleStory Launcher.app/Contents/SharedSupport/maplestoryna/lib/wine"
WIN="$W/x86_64-windows"; UNIX="$W/x86_64-unix"
BB="$HOME/Library/Application Support/MapleStoryNA/BuiltinBottles/default/drive_c/windows/system32"
DLLS="d3d10.dll d3d10core.dll d3d11.dll d3d12.dll d3d12core.dll dxgi.dll"
ADDED_WIN="winemetal.dll nvapi64.dll"
ADDED_UNIX="winemetal.so d3d10.so d3d11.so d3d12.so d3d12core.so dxgi.so nvapi64.so libd3dshared.dylib D3DMetal.framework"

current() {
  if [ -e "$UNIX/winemetal.so" ]; then echo dxmt
  elif [ -e "$UNIX/d3d11.so" ] || [ -L "$UNIX/d3d11.so" ]; then echo d3dmetal
  else echo original; fi
}
case "$MODE" in
  status) case "$(current)" in dxmt) echo "Current: DXMT";; d3dmetal) echo "Current: D3DMetal";; *) echo "Current: original (wined3d)";; esac; exit 0;;
  original|dxmt|d3dmetal) ;;
  *) echo "Usage: $0 original|dxmt|d3dmetal|status"; exit 1;;
esac
[ -d "$WIN" ] || { echo "Nexon's MapleStory Launcher is not installed"; exit 1; }
if pgrep -f "maplestoryna/bin/wineserver" >/dev/null; then echo "Close MapleStory first"; exit 1; fi

# One-time backup of Nexon's originals, only while they are untouched
if [ ! -d "$BK/win" ]; then
  [ "$(current)" = original ] || { echo "No backup of Nexon's files and they are already modified. Reinstall the Nexon launcher first"; exit 1; }
  mkdir -p "$BK/win" "$BK/sys32" "$BK/bottle"
  for f in $DLLS; do cp -p "$WIN/$f" "$BK/win/"; [ -e "$BB/$f" ] && cp -pL "$BB/$f" "$BK/sys32/"; done
  [ -e "$BB/winemetal.dll" ] && cp -pL "$BB/winemetal.dll" "$BK/bottle/"
  echo "Backed up Nexon's files to $BK"
fi

# Reset to Nexon's originals
for f in $DLLS; do cp -p "$BK/win/$f" "$WIN/$f"; done
for f in $ADDED_WIN; do rm -f "$WIN/$f"; done
for f in $ADDED_UNIX; do rm -rf "$UNIX/$f"; done
for f in $DLLS; do [ -e "$BK/sys32/$f" ] && { rm -f "$BB/$f"; cp -p "$BK/sys32/$f" "$BB/$f"; }; done
rm -f "$BB/nvapi64.dll"
if [ -e "$BK/bottle/winemetal.dll" ]; then rm -f "$BB/winemetal.dll"; cp -p "$BK/bottle/winemetal.dll" "$BB/winemetal.dll"; fi

if [ "$MODE" = dxmt ]; then
  X="$K/dxmt"; [ -e "$X/x86_64-unix/winemetal.so" ] || { echo "DXMT is not downloaded yet"; exit 1; }
  for f in d3d10core.dll d3d11.dll dxgi.dll winemetal.dll; do cp "$X/x86_64-windows/$f" "$WIN/$f"; rm -f "$BB/$f"; cp "$X/x86_64-windows/$f" "$BB/$f"; done
  cp "$X/x86_64-unix/winemetal.so" "$UNIX/winemetal.so"
elif [ "$MODE" = d3dmetal ]; then
  G="$K/gptk/lib"; [ -e "$G/external/libd3dshared.dylib" ] || { echo "D3DMetal is not imported yet"; exit 1; }
  for f in d3d10.dll d3d11.dll d3d12.dll d3d12core.dll dxgi.dll nvapi64.dll; do
    cp "$G/wine/x86_64-windows/$f" "$WIN/$f"; rm -f "$BB/$f"; cp "$G/wine/x86_64-windows/$f" "$BB/$f"
  done
  cp "$G/external/libd3dshared.dylib" "$UNIX/"
  ditto "$G/external/D3DMetal.framework" "$UNIX/D3DMetal.framework"
  # In Apple's package every .so is a symlink to one shared library. Copies would each get
  # their own state, and D3D11 then crashes on an empty Win32 function table
  for f in d3d10.so d3d11.so d3d12.so d3d12core.so dxgi.so nvapi64.so; do ln -s libd3dshared.dylib "$UNIX/$f"; done
fi
case "$(current)" in dxmt) echo "Current: DXMT";; d3dmetal) echo "Current: D3DMetal";; *) echo "Current: original (wined3d)";; esac
