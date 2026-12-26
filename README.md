# hueta-vibecoded — CS Mini (UE 5.9 port)

Unreal Engine 5.9 port of the Godot 4 game "Counter-Strike: Mini"
(4v4 rounds, economy, hitscan weapons, AWP scope, bots with grid A*,
bomb plant/defuse, grenades/flash/smoke, HUD, 3 maps).

## Quick start (Linux)

```bash
# C++ build
/home/egor/Linux_Unreal_Engine_5.9.0/Engine/Build/BatchFiles/RunUBT.sh \
  cs_miniEditor Linux Development \
  -Project="$PWD/cs_mini.uproject"

# Launch (no Zen needed, assets read from Content/)
/home/egor/Linux_Unreal_Engine_5.9.0/Engine/Binaries/Linux/UnrealEditor \
  "$PWD/cs_mini.uproject" -game -nosplash -windowed -ResX=1280 -ResY=720
```

Full rebuild-from-scratch instructions, asset contracts and regeneration
scripts: see [`README_SOURCE.txt`](README_SOURCE.txt), `tools/`, and `raw/`.

## Layout
- `Source/cs_mini/` — C++ gameplay (GameMode, Player, Bot AI, FX, HUD, visuals)
- `Config/` — engine/game/input settings (GameDefaultMap, GameMode)
- `Content/CS/` — map, materials, audio, icons, imported Modern PBR assets
- `raw/` — source PNG/WAV/OBJ assets for the Python importers in `tools/`
- `godot_reference/scripts/` — original GDScript reference
