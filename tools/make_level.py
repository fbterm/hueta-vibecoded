import unreal, traceback

log = open("/tmp/opencode/make_level.log", "w")
def P(*a):
    log.write(" ".join(str(x) for x in a) + "\n"); log.flush()

try:
    les = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    eas = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    path = "/Game/CS/Maps/Main"
    if unreal.EditorAssetLibrary.does_asset_exist(path):
        les.load_level(path)
        for a in list(eas.get_all_level_actors()):
            eas.destroy_actor(a)
        P("loaded & cleared", path)
    else:
        P("new_level", les.new_level(path))

    world = unreal.EditorLevelLibrary.get_editor_world()
    ws = world.get_world_settings()
    gm_cls = unreal.load_class(None, "/Script/cs_mini.CsGameMode")
    P("gm_cls", gm_cls)
    ws.set_editor_property("default_game_mode", gm_cls)

    def spawn(cls, loc=(0,0,0), rot=(0,0,0)):
        a = eas.spawn_actor_from_class(cls, unreal.Vector(*loc), unreal.Rotator(*rot))
        P("spawn", cls.__name__ if hasattr(cls,'__name__') else str(cls), bool(a))
        return a

    prev_cls = unreal.load_class(None, "/Script/cs_mini.CsMapPreview")
    P("prev_cls", prev_cls)
    prev = spawn(prev_cls)
    if prev:
        prev.set_editor_property("preview_variant", 0)
        P("preview actor label", prev.get_actor_label())

    # Sky atmosphere
    atmo = spawn(unreal.SkyAtmosphere)

    # Sun (atmosphere sun light)
    sun = spawn(unreal.DirectionalLight, (0,0,2000), (-41,-52,0))
    if sun:
        c = sun.get_component_by_class(unreal.DirectionalLightComponent)
        try:
        	c.set_editor_property("mobility", unreal.ComponentMobility.MOVABLE)
        except Exception as e:
        	P("PROP SKIP", 'c.set_editor_property("mobility", unreal.ComponentMobility.MOVABLE)', str(e))
        try:
        	c.set_editor_property("intensity", 6.5)
        except Exception as e:
        	P("PROP SKIP", 'c.set_editor_property("intensity", 6.5)', str(e))
        try:
        	c.set_editor_property("light_color", unreal.Color(255, 224, 180, 255))
        except Exception as e:
        	P("PROP SKIP", 'c.set_editor_property("light_color", unreal.Color(255, 224, 180, 255))', str(e))
        try:
        	c.set_editor_property("cast_shadows", True)
        except Exception as e:
        	P("PROP SKIP", 'c.set_editor_property("cast_shadows", True)', str(e))
        try:
        	c.set_editor_property("atmosphere_sun_light", True)
        	c.set_editor_property("forward_shading_priority", 1)
        except Exception as e:
        	P("PROP SKIP", 'c.set_editor_property("atmosphere_sun_light", True)', str(e))
        try:
        	c.set_editor_property("dynamic_shadow_distance_movable_light", 12000.0)
        except Exception as e:
        	P("PROP SKIP", 'c.set_editor_property("dynamic_shadow_distance_movable_light", 12000.0)', str(e))
        sun.set_actor_label("CS_Sun")

    # Sky light with real-time capture
    sky = spawn(unreal.SkyLight, (0,0,1000))
    if sky:
        c = sky.get_component_by_class(unreal.SkyLightComponent)
        try:
        	c.set_editor_property("mobility", unreal.ComponentMobility.MOVABLE)
        except Exception as e:
        	P("PROP SKIP", 'c.set_editor_property("mobility", unreal.ComponentMobility.MOVABLE)', str(e))
        try:
        	c.set_editor_property("real_time_capture", True)
        except Exception as e:
        	P("PROP SKIP", 'c.set_editor_property("real_time_capture", True)', str(e))
        try:
        	c.set_editor_property("intensity", 1.1)
        except Exception as e:
        	P("PROP SKIP", 'c.set_editor_property("intensity", 1.1)', str(e))
        try:
        	c.set_editor_property("cast_shadows", False)
        except Exception as e:
        	P("PROP SKIP", 'c.set_editor_property("cast_shadows", False)', str(e))
        sky.set_actor_label("CS_SkyLight")

    # Atmospheric fog
    fog = spawn(unreal.ExponentialHeightFog, (0,0,100))
    if fog:
        c = fog.get_component_by_class(unreal.ExponentialHeightFogComponent)
        try:
        	c.set_editor_property("fog_density", 0.005)
        except Exception as e:
        	P("PROP SKIP", 'c.set_editor_property("fog_density", 0.005)', str(e))
        try:
        	c.set_editor_property("fog_height_falloff", 0.05)
        except Exception as e:
        	P("PROP SKIP", 'c.set_editor_property("fog_height_falloff", 0.05)', str(e))
        try:
        	c.set_editor_property("start_distance", 1500.0)
        except Exception as e:
        	P("PROP SKIP", 'c.set_editor_property("start_distance", 1500.0)', str(e))
        try:
        	c.set_editor_property("fog_max_opacity", 0.55)
        except Exception as e:
        	P("PROP SKIP", 'c.set_editor_property("fog_max_opacity", 0.55)', str(e))
        c.set_fog_inscattering_color(unreal.LinearColor(0.85, 0.72, 0.58, 1.0))
        fog.set_actor_label("CS_Fog")

    # Post process: crisp exposure, subtle bloom/vignette, no motion blur
    pp = spawn(unreal.PostProcessVolume)
    if pp:
        try:
        	pp.set_editor_property("unbound", True)
        except Exception as e:
        	P("PROP SKIP", 'pp.set_editor_property("unbound", True)', str(e))
        s = pp.get_editor_property("settings")
        try:
        	s.set_editor_property("override_auto_exposure_method", True)
        except Exception as e:
        	P("PROP SKIP", 's.set_editor_property("override_auto_exposure_method", True)', str(e))
        try:
        	s.set_editor_property("auto_exposure_method", unreal.AutoExposureMethod.AEM_MANUAL)
        except Exception as e:
        	P("PROP SKIP", 's.set_editor_property("auto_exposure_method", unreal.AutoExposureMethod.AEM_MANUAL)', str(e))
        try:
        	s.set_editor_property("override_auto_exposure_apply_physical_camera_exposure", True)
        	s.set_editor_property("auto_exposure_apply_physical_camera_exposure", False)
        	s.set_editor_property("override_auto_exposure_bias", True)
        except Exception as e:
        	P("PROP SKIP", 's.set_editor_property("override_auto_exposure_bias", True)', str(e))
        try:
        	s.set_editor_property("auto_exposure_bias", -0.25)
        except Exception as e:
        	P("PROP SKIP", 's.set_editor_property("auto_exposure_bias", -0.25)', str(e))
        try:
        	s.set_editor_property("override_bloom_intensity", True)
        except Exception as e:
        	P("PROP SKIP", 's.set_editor_property("override_bloom_intensity", True)', str(e))
        try:
        	s.set_editor_property("bloom_intensity", 0.35)
        except Exception as e:
        	P("PROP SKIP", 's.set_editor_property("bloom_intensity", 0.35)', str(e))
        try:
        	s.set_editor_property("override_vignette_intensity", True)
        except Exception as e:
        	P("PROP SKIP", 's.set_editor_property("override_vignette_intensity", True)', str(e))
        try:
        	s.set_editor_property("vignette_intensity", 0.32)
        except Exception as e:
        	P("PROP SKIP", 's.set_editor_property("vignette_intensity", 0.32)', str(e))
        try:
        	s.set_editor_property("override_motion_blur_amount", True)
        except Exception as e:
        	P("PROP SKIP", 's.set_editor_property("override_motion_blur_amount", True)', str(e))
        try:
        	s.set_editor_property("motion_blur_amount", 0.0)
        except Exception as e:
        	P("PROP SKIP", 's.set_editor_property("motion_blur_amount", 0.0)', str(e))
        try:
        	s.set_editor_property("override_ambient_occlusion_intensity", True)
        except Exception as e:
        	P("PROP SKIP", 's.set_editor_property("override_ambient_occlusion_intensity", True)', str(e))
        try:
        	s.set_editor_property("ambient_occlusion_intensity", 0.55)
        except Exception as e:
        	P("PROP SKIP", 's.set_editor_property("ambient_occlusion_intensity", 0.55)', str(e))
        try:
        	pp.set_editor_property("settings", s)
        except Exception as e:
        	P("PROP SKIP", 'pp.set_editor_property("settings", s)', str(e))
        pp.set_actor_label("CS_PostProcess")

    P("actors", len(eas.get_all_level_actors()))
    P("save", les.save_current_level())
except Exception:
    P("ERROR", traceback.format_exc())
log.close()
unreal.SystemLibrary.quit_editor()
