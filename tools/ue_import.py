import unreal, glob, os, traceback

at = unreal.AssetToolsHelpers.get_asset_tools()
mel = unreal.MaterialEditingLibrary

def imp(src, dest, name=None):
    task = unreal.AssetImportTask()
    task.filename = src
    task.destination_path = dest
    if name:
        task.destination_name = name
    task.replace_existing = True
    task.automated = True
    task.save = True
    at.import_asset_tasks([task])
    objs = task.get_objects()
    return objs

log = open("/tmp/opencode/ue_import.log", "w")
def P(*a):
    log.write(" ".join(str(x) for x in a) + "\n"); log.flush()

try:
    for f in sorted(glob.glob("/tmp/opencode/cs_assets/audio/*.wav")):
        objs = imp(f, "/Game/CS/Audio")
        P("AUDIO", os.path.basename(f), [o.get_path_name() for o in objs])
    for f in sorted(glob.glob("/tmp/opencode/cs_assets/textures/*.png")):
        objs = imp(f, "/Game/CS/Tex")
        P("TEX", os.path.basename(f), [o.get_path_name() for o in objs])
    for f in sorted(glob.glob("/tmp/opencode/cs_assets/icons/*.png")):
        objs = imp(f, "/Game/CS/Icons")
        P("ICON", os.path.basename(f), [o.get_path_name() for o in objs])

    # Textured material
    mat = at.create_asset("M_CsTex", "/Game/CS", unreal.Material, unreal.MaterialFactoryNew())
    tex = mel.create_material_expression(mat, unreal.MaterialExpressionTextureSampleParameter2D, -450, 0)
    tex.set_editor_property("parameter_name", "Tex")
    tint = mel.create_material_expression(mat, unreal.MaterialExpressionVectorParameter, -450, 260)
    tint.set_editor_property("parameter_name", "Tint")
    mul = mel.create_material_expression(mat, unreal.MaterialExpressionMultiply, -220, 100)
    mel.connect_material_expressions(tex, "RGB", mul, "A")
    mel.connect_material_expressions(tint, "RGB", mul, "B")
    mel.connect_material_property(mul, "", unreal.MaterialProperty.MP_BASE_COLOR)
    rough = mel.create_material_expression(mat, unreal.MaterialExpressionScalarParameter, -450, 480)
    rough.set_editor_property("parameter_name", "Rough")
    rough.set_editor_property("default_value", 0.9)
    mel.connect_material_property(rough, "", unreal.MaterialProperty.MP_ROUGHNESS)
    mel.recompile_material(mat)
    unreal.EditorAssetLibrary.save_loaded_asset(mat)
    P("MAT M_CsTex OK")

    # Unlit material
    mat2 = at.create_asset("M_CsUnlit", "/Game/CS", unreal.Material, unreal.MaterialFactoryNew())
    col = mel.create_material_expression(mat2, unreal.MaterialExpressionVectorParameter, -450, 0)
    col.set_editor_property("parameter_name", "Color")
    mel.connect_material_property(col, "RGB", unreal.MaterialProperty.MP_EMISSIVE_COLOR)
    mat2.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_UNLIT)
    mel.recompile_material(mat2)
    unreal.EditorAssetLibrary.save_loaded_asset(mat2)
    P("MAT M_CsUnlit OK")
except Exception as e:
    P("ERROR", traceback.format_exc())
log.close()
unreal.SystemLibrary.quit_editor()
