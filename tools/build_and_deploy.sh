#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SML_ROOT="${SML_ROOT:-/mnt/Workspace/Antigravity/SatisfactorySpaceElevatorMOD/tools/SatisfactoryModLoader}"
UE_BUILD_SH="${UE_BUILD_SH:-/mnt/Workspace/UnrealEngineCSS/Engine/Build/BatchFiles/Linux/Build.sh}"
UE_WINE_MSVC="${UE_WINE_MSVC:-$HOME/.local/share/msvc-wine}"
UPROJECT="$SML_ROOT/FactoryGame.uproject"

BRIDGE_DIR="$HOME/.local/share/satisfactory-mcp-bridge"
MOD_STORE="$BRIDGE_DIR/mod/SatisfactoryMCP"
ACTIVE_MODS="${ACTIVE_MODS:-/mnt/Games/SteamLibrary/steamapps/common/Satisfactory/FactoryGame/Mods/SatisfactoryMCP}"
SATISSWAP_CFG="$HOME/.config/SatisSwap/config.json"
VAULT_DIR="$HOME/.local/share/SatisSwap/profiles"

CREATED_LINK=0
cleanup() {
    if [[ "$CREATED_LINK" -eq 1 && -L "$SML_ROOT/Mods/SatisfactoryMCP" ]]; then
        rm -f "$SML_ROOT/Mods/SatisfactoryMCP"
    fi
}
trap cleanup EXIT

if [[ ! -e "$SML_ROOT/Mods/SatisfactoryMCP" ]]; then
    ln -s "$REPO_DIR" "$SML_ROOT/Mods/SatisfactoryMCP"
    CREATED_LINK=1
fi

echo "==> Building FactoryGameSteam & FactoryGameEGS Win64 Shipping (msvc-wine)..."
UE_WINE_MSVC="$UE_WINE_MSVC" \
WINE_MSVC_SHORT_PREFIX="$SML_ROOT" \
WINE_MSVC_SHORT_DRIVE="s" \
"$UE_BUILD_SH" \
  -Target="FactoryGameSteam Win64 Shipping -Project=$UPROJECT -remoteini=$SML_ROOT" \
  -Target="FactoryGameEGS Win64 Shipping -Project=$UPROJECT -remoteini=$SML_ROOT"

echo "==> Updating canonical mod store: $MOD_STORE"
mkdir -p "$MOD_STORE/Binaries/Win64"
cp -f "$REPO_DIR/SatisfactoryMCP.uplugin" "$MOD_STORE/SatisfactoryMCP.uplugin"
cp -f "$REPO_DIR/Binaries/Win64/FactoryGameSteam-SatisfactoryMCP-Win64-Shipping.dll" "$MOD_STORE/Binaries/Win64/"
cp -f "$REPO_DIR/Binaries/Win64/FactoryGameEGS-SatisfactoryMCP-Win64-Shipping.dll" "$MOD_STORE/Binaries/Win64/"

# Alpakit sets BuildId to "SML" so SML's module loader accepts the DLL across game patches
cat > "$MOD_STORE/Binaries/Win64/FactoryGameSteam-Win64-Shipping.modules" <<'EOF'
{
	"BuildId": "SML",
	"Modules": 
	{
		"SatisfactoryMCP": "FactoryGameSteam-SatisfactoryMCP-Win64-Shipping.dll"
	}
}
EOF
cat > "$MOD_STORE/Binaries/Win64/FactoryGameEGS-Win64-Shipping.modules" <<'EOF'
{
	"BuildId": "SML",
	"Modules": 
	{
		"SatisfactoryMCP": "FactoryGameEGS-SatisfactoryMCP-Win64-Shipping.dll"
	}
}
EOF

echo "==> Refreshing MCP bridge tool cache..."
python3 - <<'PY' "$REPO_DIR/Source/SatisfactoryMCP/Private/McpTools.cpp" "$BRIDGE_DIR/tools_v1_1_0.json"
import json, re, sys
src = open(sys.argv[1], "r", encoding="utf-8").read()
idx = src.find("FMcpTools::GetToolsListJson")
end = src.find("\n}", idx)
block = src[idx:end+2]
parts = re.findall(r'LR"json\((.*?)\)json"', block, re.S)
parts[-2] = parts[-2].rstrip()[:-1]
tools = json.loads("".join(parts) + "]")
with open(sys.argv[2], "w", encoding="utf-8") as f:
    json.dump(tools, f, indent=2)
print(f"Cached {len(tools)} game tools -> {sys.argv[2]}")
PY

echo "==> Syncing to active FactoryGame/Mods & enabled SatisSwap profiles..."
if [[ -d "$ACTIVE_MODS" ]]; then
    rsync -a --delete "$MOD_STORE/" "$ACTIVE_MODS/"
    echo "  Synced: $ACTIVE_MODS"
fi
for pdir in "$VAULT_DIR"/*/; do
    [[ -d "$pdir/SatisfactoryMCP" ]] || continue
    rsync -a --delete "$MOD_STORE/" "$pdir/SatisfactoryMCP/"
    echo "  Synced profile: $(basename "$pdir")"
done

echo "DONE."
