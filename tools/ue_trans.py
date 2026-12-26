import unreal, traceback

at = unreal.AssetToolsHelpers.get_asset_tools()
mel = unreal.MaterialEditingLibrary
log = open("/tmp/opencode/ue_trans.log", "w")
def P(*a):
    log.write(" ".join(str(x) for x in a) + "\n"); log.flush()

try:
    if unreal.EditorAssetLibrary.does_asset_exist("/Game/CS/M_CsTrans"):
        unreal.EditorAssetLibrary.delete_asset("/Game/CS/M_CsTrans")
    mat = at.create_asset("M_CsTrans", "/Game/CS", unreal.Material, unreal.MaterialFactoryNew())
    mat.set_editor_property("blend_mode", unreal.BlendMode.BLEND_TRANSLUCENT)
    mat.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_UNLIT)
    mat.set_editor_property("two_sided", True)
    col = mel.create_material_expression(mat, unreal.MaterialExpressionVectorParameter, -650, 0)
    col.set_editor_property("parameter_name", "Color")
    op = mel.create_material_expression(mat, unreal.MaterialExpressionScalarParameter, -650, 260)
    op.set_editor_property("parameter_name", "Opacity")
    op.set_editor_property("default_value", 1.0)
    # emissive color = Color
    mel.connect_material_property(col, "RGB", unreal.MaterialProperty.MP_EMISSIVE_COLOR)
    mul = mel.create_material_expression(mat, unreal.MaterialExpressionMultiply, -350, 120)
    col2 = mel.create_material_expression(mat, unreal.MaterialExpressionVectorParameter, -650, 400)
    col2.set_editor_property("parameter_name", "Tint")
    col2.set_editor_property("default_value", unreal.LinearColor(1, 1, 1, 1))
    mel.connect_material_expressions(col, "RGB", mul, "A")
    mel.connect_material_expressions(col2, "RGB", mul, "B")
    mel.connect_material_property(mul, "", unreal.MaterialProperty.MP_BASE_COLOR)
    mel.connect_material_property(op, "", unreal.MaterialProperty.MP_OPACITY)
    mel.recompile_material(mat)
    unreal.EditorAssetLibrary.save_loaded_asset(mat)
    P("MAT M_CsTrans OK")
except Exception as e:
    P("ERROR", traceback.format_exc())
log.close()
unreal.SystemLibrary.quit_editor()
