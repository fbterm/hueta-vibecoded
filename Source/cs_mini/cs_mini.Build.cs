using UnrealBuildTool;

public class cs_mini : ModuleRules
{
	public cs_mini(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;

		PublicDependencyModuleNames.AddRange(new string[] {
			"Core", "CoreUObject", "Engine", "InputCore", "Slate", "SlateCore", "ApplicationCore", "RenderCore"
		});
	}
}
