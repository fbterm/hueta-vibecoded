using UnrealBuildTool;
using System.Collections.Generic;

public class cs_miniEditorTarget : TargetRules
{
	public cs_miniEditorTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Editor;
		DefaultBuildSettings = BuildSettingsVersion.V8;
		IncludeOrderVersion = EngineIncludeOrderVersion.Unreal5_9;
		ExtraModuleNames.Add("cs_mini");
	}
}
