CS Mini — UE 5.9 port: FULL SOURCE PACKAGE
==========================================
Everything needed to rebuild/upgrade the game from scratch (no Binaries/Intermediate/Saved).

Contents:
  cs_mini.uproject                 Unreal project descriptor (EngineAssociation 5.9)
  Source/                          ALL C++ gameplay, HUD, AI, world, visuals + Build.cs/Target.cs
  Config/                          DefaultEngine.ini, DefaultGame.ini, DefaultInput.ini, DefaultEditor.ini
  Content/CS/                      Maps (Main.umap), master materials, Audio, Icons, legacy Tex
                                   (Content/CS/Modern is intentionally excluded — regenerated from raw/*)
  tools/                           Python generators & UE import scripts
  raw/modern/                      High-res procedural PBR maps (albedo/normal/rough),
                                   4x HUD icons, SM_BevelCube.obj
  raw/weapons_obj/                 18 generated weapon + hand OBJ meshes (SM_W_*, SM_H_*)
  raw/godot_assets/                Original WAV audio, icons, textures (raw PNG/WAV only)
  godot_reference/scripts/         Original GDScript gameplay reference (actor/player/bot/game/weapons/hud)
  README_SOURCE.txt                This file

Rebuild order (Linux, UE 5.9 at /home/egor/Linux_Unreal_Engine_5.9.0):
  1. C++:
     .../Engine/Build/BatchFiles/RunUBT.sh cs_miniEditor Linux Development -Project="<path>/cs_mini.uproject"
     .../Engine/Build/BatchFiles/RunUBT.sh cs_mini Linux Development -Project="<path>/cs_mini.uproject"
  2. Assets (UnrealEditor-Cmd -ExecutePythonScript=<script> -unattended -nosplash):
     tools/ue_import.py             -> imports raw/godot_assets audio/icons/tex, builds M_CsTex/M_CsUnlit
     tools/setup_modern_assets.py   -> imports raw/modern PBR + icons + SM_BevelCube, builds M_CsTex (PBR) and M_CsColor
     tools/import_weapons.py        -> generates + imports /Game/CS/Modern/Weapons/SM_W_* and SM_H_*
     tools/ue_trans.py              -> builds M_CsTrans (translucent)
     tools/make_level.py            -> creates /Game/CS/Maps/Main with lighting, SkyAtmosphere, PP, CsMapPreview
  NOTE: scripts reference /tmp/opencode paths — copy raw/* to /tmp/opencode/ (modern/, cs_assets/,
        cs_weapons_upgrade/) or adjust the paths in the scripts before running.
  3. Launch (fully local, no Zen needed):
     .../Engine/Binaries/Linux/UnrealEditor "<path>/cs_mini.uproject" -game -nosplash -windowed -ResX=1280 -ResY=720

Asset contracts:
  - PBR family naming: <family>_albedo.png (sRGB), <family>_normal.png (DirectX normal), <family>_rough.png (linear L)
    Families: sandstone(2048), floor(2048), crate(1024), metal(1024), fabric(512). Seamless tiling required.
  - Material params: M_CsTex (Tex, NormalTex, RoughTex, Tint, Tile, Rough); M_CsColor (Color, DetailNormal, DetailTile, Rough, Metal).
  - HUD icons: /Game/CS/Icons/<weapon_id>.png, ~2:1 transparent RGBA, antialiased.
  - Viewmodels (import with cs_weapons.mtl in same folder): /Game/CS/Modern/Weapons/SM_W_<id> and SM_H_<id>, material slots named dark/steel/silver/wood/olive/glove/sleeve etc.
