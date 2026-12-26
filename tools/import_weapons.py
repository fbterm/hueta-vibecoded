# Unreal: Tools > Execute Python Script. Needs gen_weapons.py next to this file.
import os, sys, unreal
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import importlib, gen_weapons as g
importlib.reload(g)

SRC = os.path.join(HERE, "weapons_obj"); os.makedirs(SRC, exist_ok=True)
DEST = "/Game/CS/Modern/Weapons"

def imp(path, name):
    t = unreal.AssetImportTask()
    t.filename, t.destination_path, t.destination_name = path, DEST, name
    t.replace_existing = t.automated = t.save = True
    unreal.AssetToolsHelpers.get_asset_tools().import_asset_tasks([t])
    mesh = unreal.load_asset(DEST + "/" + name)
    if not isinstance(mesh, unreal.StaticMesh):
        raise RuntimeError("import failed: %s (got %s)" % (name, mesh))
    return mesh

# 1) Calibrate axes: import a box with known, all-different extents and see where they land.
probe = g.Mesh()
g.box(probe, "dark", 10, 20, 100, 130, 20, 0.01, 50)      # x 10..20, y 40..60, z 100..130
pp = os.path.join(SRC, "SM_Probe.obj"); g.write_obj(pp, probe)
b = imp(pp, "SM_Probe").get_bounding_box()
got_c = [(b.min.x + b.max.x) / 2, (b.min.y + b.max.y) / 2, (b.min.z + b.max.z) / 2]
got_s = [b.max.x - b.min.x, b.max.y - b.min.y, b.max.z - b.min.z]
src_c, src_s = [15, 50, 115], [10, 20, 30]
axes = []   # for each file axis i: (ue axis j, factor) so that ue[j] = factor * file[i]
for i in range(3):
    j = sorted(range(3), key=lambda k: got_s[k])[i]   # sizes 10 < 20 < 30 identify axes
    axes.append((j, got_c[j] / src_c[i]))
unreal.EditorAssetLibrary.delete_asset(DEST + "/SM_Probe")
unreal.log("CsWeapons axis map: %s" % axes)

def to_file(p):
    return tuple(p[j] / f for j, f in axes)

# 2) Export and import every mesh with the inverse mapping applied.
for name, mesh in g.all_meshes():
    path = os.path.join(SRC, name + ".obj")
    g.write_obj(path, mesh, to_file)
    sm = imp(path, name)
    unreal.EditorAssetLibrary.save_loaded_asset(sm)
    bb = sm.get_bounding_box()
    unreal.log("CsWeapons %s min=%s max=%s" % (name, bb.min, bb.max))
unreal.log("CsWeapons DONE")
