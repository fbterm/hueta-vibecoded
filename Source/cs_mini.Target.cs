using UnrealBuildTool;
using System.Collections.Generic;

public class cs_miniTarget : TargetRules
{
	public cs_miniTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Game;
		DefaultBuildSettings = BuildSettingsVersion.V8;
		IncludeOrderVersion = EngineIncludeOrderVersion.Unreal5_9;
		ExtraModuleNames.Add("cs_mini");
	}
}
