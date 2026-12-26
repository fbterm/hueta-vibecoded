import unreal, glob, os, traceback

log = open("/tmp/opencode/setup_modern.log", "w")
def P(*a):
    log.write(" ".join(str(x) for x in a) + "\n"); log.flush()

at = unreal.AssetToolsHelpers.get_asset_tools()
mel = unreal.MaterialEditingLibrary

def imp(src, dest, name=None):
    task = unreal.AssetImportTask()
    task.filename = src
    task.destination_path = dest
    if name: task.destination_name = name
    task.replace_existing = True
    task.automated = True
    task.save = True
    at.import_asset_tasks([task])
    return task.get_objects()

try:
    # ---- Import PBR maps ----
    for src in sorted(glob.glob("/tmp/opencode/modern/pbr/*.png")):
        name = os.path.splitext(os.path.basename(src))[0]
        objs = imp(src, "/Game/CS/Modern")
        for o in objs:
            if isinstance(o, unreal.Texture2D):
                is_n = name.endswith("_normal")
                is_r = name.endswith("_rough")
                o.set_editor_property("srgb", not (is_n or is_r))
                if is_n:
                    o.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_NORMALMAP)
                elif is_r:
                    o.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_GRAYSCALE)
                else:
                    o.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_DEFAULT)
                o.set_editor_property("filter", unreal.TextureFilter.TF_TRILINEAR)
                o.set_editor_property("lod_group", unreal.TextureGroup.TEXTUREGROUP_WORLD)
                unreal.EditorAssetLibrary.save_loaded_asset(o)
                P("PBR", name, o.get_path_name())

    # ---- Import high-res icons over existing ----
    for src in sorted(glob.glob("/tmp/opencode/modern/icons/*.png")):
        name = os.path.splitext(os.path.basename(src))[0]
        objs = imp(src, "/Game/CS/Icons", name)
        for o in objs:
            if isinstance(o, unreal.Texture2D):
                o.set_editor_property("filter", unreal.TextureFilter.TF_TRILINEAR)
                unreal.EditorAssetLibrary.save_loaded_asset(o)
        P("ICON", name)

    # ---- Import beveled cube mesh ----
    objs = imp("/tmp/opencode/modern/SM_BevelCube.obj", "/Game/CS/Modern", "SM_BevelCube")
    P("MESH", [o.get_path_name() for o in objs])

    # ---- Rebuild M_CsTex as modern PBR master ----
    path = "/Game/CS/M_CsTex"
    if unreal.EditorAssetLibrary.does_asset_exist(path):
        unreal.EditorAssetLibrary.delete_asset(path)
    mat = at.create_asset("M_CsTex", "/Game/CS", unreal.Material, unreal.MaterialFactoryNew())
    tc = mel.create_material_expression(mat, unreal.MaterialExpressionTextureCoordinate, -900, 0)
    tile = mel.create_material_expression(mat, unreal.MaterialExpressionScalarParameter, -900, 160)
    tile.set_editor_property("parameter_name", "Tile")
    tile.set_editor_property("default_value", 2.0)
    uv = mel.create_material_expression(mat, unreal.MaterialExpressionMultiply, -700, 40)
    mel.connect_material_expressions(tc, "", uv, "A")
    mel.connect_material_expressions(tile, "", uv, "B")

    def tex_param(pname, y, default_tex, sampler=None):
        e = mel.create_material_expression(mat, unreal.MaterialExpressionTextureSampleParameter2D, -480, y)
        e.set_editor_property("parameter_name", pname)
        t = unreal.load_asset(default_tex)
        if t: e.set_editor_property("texture", t)
        if sampler: e.set_editor_property("sampler_type", sampler)
        mel.connect_material_expressions(uv, "", e, "UVs")
        return e

    tex = tex_param("Tex", -180, "/Game/CS/Modern/sandstone_albedo")
    nrm = tex_param("NormalTex", 80, "/Game/CS/Modern/sandstone_normal", unreal.MaterialSamplerType.SAMPLERTYPE_NORMAL)
    rgh = tex_param("RoughTex", 340, "/Game/CS/Modern/sandstone_rough", unreal.MaterialSamplerType.SAMPLERTYPE_LINEAR_GRAYSCALE)
    tint = mel.create_material_expression(mat, unreal.MaterialExpressionVectorParameter, -480, 560)
    tint.set_editor_property("parameter_name", "Tint")
    tint.set_editor_property("default_value", unreal.LinearColor(1, 1, 1, 1))
    mul = mel.create_material_expression(mat, unreal.MaterialExpressionMultiply, -200, -100)
    mel.connect_material_expressions(tex, "RGB", mul, "A")
    mel.connect_material_expressions(tint, "RGB", mul, "B")
    mel.connect_material_property(mul, "", unreal.MaterialProperty.MP_BASE_COLOR)
    mel.connect_material_property(nrm, "RGB", unreal.MaterialProperty.MP_NORMAL)
    rscale = mel.create_material_expression(mat, unreal.MaterialExpressionScalarParameter, -480, 760)
    rscale.set_editor_property("parameter_name", "Rough")
    rscale.set_editor_property("default_value", 1.0)
    rmul = mel.create_material_expression(mat, unreal.MaterialExpressionMultiply, -200, 420)
    mel.connect_material_expressions(rgh, "R", rmul, "A")
    mel.connect_material_expressions(rscale, "", rmul, "B")
    mel.connect_material_property(rmul, "", unreal.MaterialProperty.MP_ROUGHNESS)
    spec = mel.create_material_expression(mat, unreal.MaterialExpressionConstant, -200, 620)
    spec.set_editor_property("r", 0.42)
    mel.connect_material_property(spec, "", unreal.MaterialProperty.MP_SPECULAR)
    mat.set_editor_property("used_with_nanite", True)
    mel.recompile_material(mat)
    unreal.EditorAssetLibrary.save_loaded_asset(mat)
    P("MAT M_CsTex PBR OK")

    # ---- Rebuild M_CsColor (modern PBR colored material with micro-detail) ----
    path = "/Game/CS/M_CsColor"
    if unreal.EditorAssetLibrary.does_asset_exist(path):
        unreal.EditorAssetLibrary.delete_asset(path)
    mc = at.create_asset("M_CsColor", "/Game/CS", unreal.Material, unreal.MaterialFactoryNew())
    col = mel.create_material_expression(mc, unreal.MaterialExpressionVectorParameter, -480, -120)
    col.set_editor_property("parameter_name", "Color")
    col.set_editor_property("default_value", unreal.LinearColor(0.5, 0.5, 0.5, 1))
    mel.connect_material_property(col, "RGB", unreal.MaterialProperty.MP_BASE_COLOR)
    tc2 = mel.create_material_expression(mc, unreal.MaterialExpressionTextureCoordinate, -720, 120)
    dtile = mel.create_material_expression(mc, unreal.MaterialExpressionScalarParameter, -720, 260)
    dtile.set_editor_property("parameter_name", "DetailTile")
    dtile.set_editor_property("default_value", 6.0)
    duv = mel.create_material_expression(mc, unreal.MaterialExpressionMultiply, -520, 160)
    mel.connect_material_expressions(tc2, "", duv, "A")
    mel.connect_material_expressions(dtile, "", duv, "B")
    dn = mel.create_material_expression(mc, unreal.MaterialExpressionTextureSampleParameter2D, -320, 160)
    dn.set_editor_property("parameter_name", "DetailNormal")
    dn_t = unreal.load_asset("/Game/CS/Modern/fabric_normal")
    if dn_t: dn.set_editor_property("texture", dn_t)
    dn.set_editor_property("sampler_type", unreal.MaterialSamplerType.SAMPLERTYPE_NORMAL)
    mel.connect_material_expressions(duv, "", dn, "UVs")
    mel.connect_material_property(dn, "RGB", unreal.MaterialProperty.MP_NORMAL)
    rough = mel.create_material_expression(mc, unreal.MaterialExpressionScalarParameter, -320, 420)
    rough.set_editor_property("parameter_name", "Rough")
    rough.set_editor_property("default_value", 0.58)
    mel.connect_material_property(rough, "", unreal.MaterialProperty.MP_ROUGHNESS)
    metal = mel.create_material_expression(mc, unreal.MaterialExpressionScalarParameter, -320, 580)
    metal.set_editor_property("parameter_name", "Metal")
    metal.set_editor_property("default_value", 0.06)
    mel.connect_material_property(metal, "", unreal.MaterialProperty.MP_METALLIC)
    mc.set_editor_property("used_with_nanite", True)
    mel.recompile_material(mc)
    unreal.EditorAssetLibrary.save_loaded_asset(mc)
    P("MAT M_CsColor OK")
except Exception:
    P("ERROR", traceback.format_exc())
log.close()
unreal.SystemLibrary.quit_editor()
