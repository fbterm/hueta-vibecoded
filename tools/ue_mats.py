import unreal, traceback

at = unreal.AssetToolsHelpers.get_asset_tools()
mel = unreal.MaterialEditingLibrary
log = open("/tmp/opencode/ue_mats.log", "w")
def P(*a):
    log.write(" ".join(str(x) for x in a) + "\n"); log.flush()

try:
    if unreal.EditorAssetLibrary.does_asset_exist("/Game/CS/M_CsTex"):
        unreal.EditorAssetLibrary.delete_asset("/Game/CS/M_CsTex")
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

    if unreal.EditorAssetLibrary.does_asset_exist("/Game/CS/M_CsUnlit"):
        unreal.EditorAssetLibrary.delete_asset("/Game/CS/M_CsUnlit")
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
