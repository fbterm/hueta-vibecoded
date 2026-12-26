#include "CsGameMode.h"
#include "CsPlayerController.h"
#include "CsPawn.h"
#include "CsHud.h"
#include "cs_mini.h"
#include "Engine/StaticMesh.h"
#include "Engine/Texture2D.h"
#include "Engine/DirectionalLight.h"
#include "Engine/ExponentialHeightFog.h"
#include "Engine/SkyLight.h"
#include "Components/SkyAtmosphereComponent.h"
#include "Engine/PostProcessVolume.h"
#include "EngineUtils.h"
#include "Engine/World.h"
#include "Components/StaticMeshComponent.h"
#include "Components/SceneComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/DirectionalLightComponent.h"
#include "Components/ExponentialHeightFogComponent.h"
#include "Components/SkyLightComponent.h"
#include "Camera/CameraComponent.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Materials/MaterialInterface.h"
#include "Sound/SoundBase.h"
#include "Kismet/GameplayStatics.h"
#include "GameFramework/PlayerController.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Misc/Paths.h"
#include "Misc/FileHelper.h"
#include "Misc/ConfigCacheIni.h"
#include "HAL/IConsoleManager.h"

static const TCHAR* LAYOUT_DUST2[CsConst::GRID_H] = {
	TEXT("########################"),
	TEXT("#########.....##......##"),
	TEXT("#......##.............##"),
	TEXT("#......##.............##"),
	TEXT("#........#...#........##"),
	TEXT("#......###...###......##"),
	TEXT("#......###............##"),
	TEXT("#......###.......##..###"),
	TEXT("#............######...##"),
	TEXT("##..######...######...##"),
	TEXT("##..######...######...##"),
	TEXT("##..######...######...##"),
	TEXT("##..######..########..##"),
	TEXT("##..######..########..##"),
	TEXT("##..######..#######...##"),
	TEXT("##..######..#######...##"),
	TEXT("##..........#######...##"),
	TEXT("##....................##"),
	TEXT("###########...........##"),
	TEXT("###########.........####"),
	TEXT("###########.........####"),
	TEXT("########################"),
};

static const TCHAR* LAYOUT_MIRAGE[CsConst::GRID_H] = {
	TEXT("########################"),
	TEXT("##......##....##......##"),
	TEXT("##......##....##......##"),
	TEXT("##....................##"),
	TEXT("##..####..####..####..##"),
	TEXT("##..####..####..####..##"),
	TEXT("##......##....##......##"),
	TEXT("####.####......####.####"),
	TEXT("##......##....##......##"),
	TEXT("##......##....##......##"),
	TEXT("##....................##"),
	TEXT("##......####..##......##"),
	TEXT("##......####..##......##"),
	TEXT("##....................##"),
	TEXT("##..####..##..####....##"),
	TEXT("##..####..##..####....##"),
	TEXT("##......##....##......##"),
	TEXT("##......##....##......##"),
	TEXT("##....................##"),
	TEXT("##......##....##......##"),
	TEXT("##......##....##......##"),
	TEXT("########################"),
};

static const TCHAR* LAYOUT_INFERNO[CsConst::GRID_H] = {
	TEXT("########################"),
	TEXT("##......####....####..##"),
	TEXT("##......####....####..##"),
	TEXT("##....................##"),
	TEXT("####..##..######..##..##"),
	TEXT("##....##....##....##..##"),
	TEXT("##....####....####....##"),
	TEXT("##....................##"),
	TEXT("##..####......####....##"),
	TEXT("##....##......##......##"),
	TEXT("##....##......##......##"),
	TEXT("##....................##"),
	TEXT("##..####......####....##"),
	TEXT("##..####......####....##"),
	TEXT("##....##....##....##..##"),
	TEXT("##....##....##....##..##"),
	TEXT("##....................##"),
	TEXT("##......####....####..##"),
	TEXT("##......####....####..##"),
	TEXT("##....................##"),
	TEXT("##....................##"),
	TEXT("########################"),
};

ACsGameMode::ACsGameMode()
{
	// AInfo hides itself by default; our procedural map/viewmodel components are attached here.
	SetHidden(false);
	PrimaryActorTick.bCanEverTick = true;
	PlayerControllerClass = ACsPlayerController::StaticClass();
	HUDClass = ACsHud::StaticClass();
	DefaultPawnClass = ACsPawn::StaticClass();
}

void FCsSettings::ApplyPreset(const FString& P)
{
	Preset = P;
	if (P == TEXT("low")) { RenderScale = 0.5f; bShadows = false; Msaa = 0; bFog = false; bEffects = false; FpsLimit = 60; bAniso = false; }
	else if (P == TEXT("medium")) { RenderScale = 0.75f; bShadows = true; Msaa = 0; bFog = true; bEffects = true; FpsLimit = 60; bAniso = true; }
	else { Preset = TEXT("high"); RenderScale = 1.0f; bShadows = true; Msaa = 2; bFog = true; bEffects = true; FpsLimit = 0; bAniso = true; }
}

FString FCsSettings::MsaaLabel() const
{
	return Msaa <= 0 ? TEXT("OFF") : (Msaa == 1 ? TEXT("2X MSAA") : TEXT("4X MSAA"));
}

FString FCsSettings::FpsLabel() const
{
	return FpsLimit <= 0 ? TEXT("UNLIMITED") : FString::Printf(TEXT("%d FPS"), FpsLimit);
}

FString FCsSettings::PresetLabel() const
{
	return Preset.ToUpper();
}

namespace
{
	FString CsSettingsFile()
	{
		return FPaths::Combine(FPaths::ProjectSavedDir(), TEXT("Config/CsSettings.ini"));
	}
}

void FCsSettings::SaveTo(const FString& FileName) const
{
	IFileManager::Get().MakeDirectory(*FPaths::GetPath(FileName), true);
	const FString Text = FString::Printf(
		TEXT("Preset=%s\nRenderScale=%.3f\nShadows=%d\nFog=%d\nEffects=%d\nMsaa=%d\nFpsLimit=%d\nAniso=%d\n"),
		*Preset, RenderScale, bShadows ? 1 : 0, bFog ? 1 : 0, bEffects ? 1 : 0, Msaa, FpsLimit, bAniso ? 1 : 0);
	FFileHelper::SaveStringToFile(Text, *FileName);
}

bool FCsSettings::LoadFrom(const FString& FileName)
{
	FString Text;
	if (!FFileHelper::LoadFileToString(Text, *FileName)) return false;
	TArray<FString> Lines;
	Text.ParseIntoArrayLines(Lines);
	bool bFound = false;
	for (const FString& Line : Lines)
	{
		FString Key, Value;
		if (!Line.Split(TEXT("="), &Key, &Value)) continue;
		Key = Key.TrimStartAndEnd(); Value = Value.TrimStartAndEnd();
		if (Key == TEXT("Preset")) { ApplyPreset(Value); bFound = true; }
		else if (Key == TEXT("RenderScale")) RenderScale = FMath::Clamp(FCString::Atof(*Value), 0.5f, 1.0f);
		else if (Key == TEXT("Shadows")) bShadows = Value == TEXT("1");
		else if (Key == TEXT("Fog")) bFog = Value == TEXT("1");
		else if (Key == TEXT("Effects")) bEffects = Value == TEXT("1");
		else if (Key == TEXT("Msaa")) Msaa = FMath::Clamp(FCString::Atoi(*Value), 0, 2);
		else if (Key == TEXT("FpsLimit")) FpsLimit = FMath::Max(0, FCString::Atoi(*Value));
		else if (Key == TEXT("Aniso")) bAniso = Value == TEXT("1");
	}
	return bFound;
}

void ACsGameMode::BeginPlay()
{
	Super::BeginPlay();
	Root = NewObject<USceneComponent>(this, TEXT("CsRoot"));
	Root->RegisterComponent();
	SetRootComponent(Root);

	Settings.ApplyPreset(TEXT("high"));
	InitRenderAssets();
	SetupWorld();
	LoadSettings();
	ApplySettings();

	// Menu camera orbit
	State = ECsState::Menu;
	BuildMap(0); // preview map (map rotation starts at 0 when the match starts)
	MenuAngle = 1.08f;

	ApplyInputMode();

	FParse::Value(FCommandLine::Get(), TEXT("CsAuto="), AutoPlay);
	FParse::Value(FCommandLine::Get(), TEXT("CsTestGun="), TestGun);
	bTestJump = FParse::Param(FCommandLine::Get(), TEXT("CsTestJump"));
	if (FParse::Param(FCommandLine::Get(), TEXT("CsTestPath")))
	{
		TArray<FVector> TestPath;
		const bool bOk = FindPath(CTSpawns[0], SiteA, TestPath);
		UE_LOG(LogTemp, Display, TEXT("CsPathTest: ok=%d nodes=%d nav=%d"), bOk ? 1 : 0, TestPath.Num(), Nav.Num());
	}
	FParse::Value(FCommandLine::Get(), TEXT("CsShot="), ShotPath);
	float Delay = 0.f;
	if (FParse::Value(FCommandLine::Get(), TEXT("CsShotDelay="), Delay)) ShotDelay = FMath::Max(0.5f, Delay);
}

void ACsGameMode::InitRenderAssets()
{
	if (CubeMesh) return;
	CubeMesh = LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Cube.Cube"));
	BevelCubeMesh = LoadObject<UStaticMesh>(nullptr, TEXT("/Game/CS/Modern/SM_BevelCube.SM_BevelCube"));
	CylinderMesh = LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Cylinder.Cylinder"));
	SphereMesh = LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Sphere.Sphere"));
	PlaneMesh = LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Plane.Plane"));
	MatBasic = LoadObject<UMaterialInterface>(nullptr, TEXT("/Game/CS/M_CsColor.M_CsColor"));
	MatTex = LoadObject<UMaterialInterface>(nullptr, TEXT("/Game/CS/M_CsTex.M_CsTex"));
	MatUnlit = LoadObject<UMaterialInterface>(nullptr, TEXT("/Game/CS/M_CsUnlit.M_CsUnlit"));
	MatTrans = LoadObject<UMaterialInterface>(nullptr, TEXT("/Game/CS/M_CsTrans.M_CsTrans"));
}

void ACsGameMode::SetupWorld()
{
	UWorld* W = GetWorld();
	// Reuse authored level lighting when present; otherwise create a full dynamic lighting rig.
	for (TActorIterator<ADirectionalLight> It(W); It; ++It)
	{
		if (!SunLight && It->GetActorRotation().Pitch < -20.f)
		{
			SunLight = *It;
			if (UDirectionalLightComponent* L = Cast<UDirectionalLightComponent>(SunLight->GetLightComponent())) { L->SetAtmosphereSunLight(true); L->SetForwardShadingPriority(1); L->SetIntensity(6.2f); L->SetLightColor(FLinearColor(1.0f, 0.85f, 0.62f)); }
		}
		else if (!FillLight)
		{
			FillLight = *It;
			if (UDirectionalLightComponent* L = Cast<UDirectionalLightComponent>(FillLight->GetLightComponent())) { L->SetAtmosphereSunLight(false); L->SetForwardShadingPriority(0); L->SetIntensity(0.9f); }
		}
	}
	for (TActorIterator<ASkyLight> It(W); It; ++It) { if (!SkyLight) SkyLight = *It; }
	for (TActorIterator<AExponentialHeightFog> It(W); It; ++It) { if (!FogActor) FogActor = *It; }

	if (!SunLight)
	{
		SunLight = W->SpawnActor<ADirectionalLight>(FVector(0, 0, 2000.f), FRotator(-41.f, -52.f, 0.f));
		if (SunLight)
		{
			UDirectionalLightComponent* L = Cast<UDirectionalLightComponent>(SunLight->GetLightComponent());
			if (L)
			{
				L->SetMobility(EComponentMobility::Movable);
				L->SetIntensity(6.2f);
				L->SetLightColor(FLinearColor(1.0f, 0.87f, 0.68f));
				L->SetCastShadows(true);
				L->SetAtmosphereSunLight(true);
				L->SetForwardShadingPriority(1);
				L->SetDynamicShadowDistanceMovableLight(12000.f);
			}
		}
	}
	if (!FillLight)
	{
		FillLight = W->SpawnActor<ADirectionalLight>(FVector(0, 0, 2000.f), FRotator(-28.f, 128.f, 0.f));
		if (FillLight)
		{
			UDirectionalLightComponent* L = Cast<UDirectionalLightComponent>(FillLight->GetLightComponent());
			if (L)
			{
				L->SetMobility(EComponentMobility::Movable);
				L->SetIntensity(0.9f);
				L->SetLightColor(FLinearColor(0.62f, 0.76f, 1.0f));
				L->SetCastShadows(false);
				L->SetAtmosphereSunLight(false);
				L->SetForwardShadingPriority(0);
			}
		}
	}
	if (!SkyLight)
	{
		SkyLight = W->SpawnActor<ASkyLight>(FVector(0, 0, 1000.f), FRotator::ZeroRotator);
		if (SkyLight)
		{
			SkyLight->GetLightComponent()->SetIntensity(0.55f);
			SkyLight->GetLightComponent()->SetLightColor(FLinearColor(0.75f, 0.82f, 1.0f));
			SkyLight->GetLightComponent()->SetCastShadows(false);
		}
	}
	if (!FogActor)
	{
		FogActor = W->SpawnActor<AExponentialHeightFog>(FVector(0, 0, 100.f), FRotator::ZeroRotator);
		if (FogActor && FogActor->GetComponent())
		{
			FogActor->GetComponent()->SetFogDensity(0.0035f);
			FogActor->GetComponent()->SetFogHeightFalloff(0.05f);
			FogActor->GetComponent()->SetFogInscatteringColor(FLinearColor(0.85f, 0.72f, 0.58f));
			FogActor->GetComponent()->SetStartDistance(2500.f);
			FogActor->GetComponent()->SetFogMaxOpacity(0.4f);
		}
	}
	bool bHasAtmos = false, bHasPP = false;
	for (TActorIterator<ASkyAtmosphere> It(W); It; ++It) bHasAtmos = true;
	for (TActorIterator<APostProcessVolume> It(W); It; ++It)
	{
		bHasPP = true;
		FPostProcessSettings& S = It->Settings;
		S.bOverride_AutoExposureBias = true; S.AutoExposureBias = -0.45f;
		S.bOverride_BloomIntensity = true; S.BloomIntensity = 0.22f;
		S.bOverride_VignetteIntensity = true; S.VignetteIntensity = 0.4f;
		S.bOverride_AmbientOcclusionIntensity = true; S.AmbientOcclusionIntensity = 0.8f;
		S.bOverride_ColorSaturation = true; S.ColorSaturation = FVector4(1.1f, 1.1f, 1.1f, 1.f);
		S.bOverride_ColorContrast = true; S.ColorContrast = FVector4(1.06f, 1.06f, 1.06f, 1.f);
	}
	if (!bHasAtmos) W->SpawnActor<ASkyAtmosphere>(FVector::ZeroVector, FRotator::ZeroRotator);
	if (!bHasPP)
	{
		if (APostProcessVolume* PP = W->SpawnActor<APostProcessVolume>(FVector::ZeroVector, FRotator::ZeroRotator))
		{
			PP->bUnbound = true;
			FPostProcessSettings& S = PP->Settings;
			S.bOverride_AutoExposureMethod = true;
			S.AutoExposureMethod = EAutoExposureMethod::AEM_Manual;
			S.bOverride_AutoExposureApplyPhysicalCameraExposure = true;
			S.AutoExposureApplyPhysicalCameraExposure = false;
			S.bOverride_AutoExposureBias = true;
			S.AutoExposureBias = -0.45f;
			S.bOverride_BloomIntensity = true;
			S.BloomIntensity = 0.22f;
			S.bOverride_VignetteIntensity = true;
			S.VignetteIntensity = 0.4f;
			S.bOverride_MotionBlurAmount = true;
			S.MotionBlurAmount = 0.f;
			S.bOverride_AmbientOcclusionIntensity = true;
			S.AmbientOcclusionIntensity = 0.8f;
			S.bOverride_ColorSaturation = true;
			S.ColorSaturation = FVector4(1.1f, 1.1f, 1.1f, 1.f);
			S.bOverride_ColorContrast = true;
			S.ColorContrast = FVector4(1.06f, 1.06f, 1.06f, 1.f);
		}
	}

	// Bomb visual (hidden until planted / dropped)
	BombVisual = NewObject<USceneComponent>(this, TEXT("BombVisual"));
	BombVisual->SetupAttachment(Root);
	BombVisual->RegisterComponent();
	BombVisual->SetVisibility(false, true);
	UMaterialInstanceDynamic* Dark = ColorMat(FLinearColor(0.13f, 0.14f, 0.12f));
	UMaterialInstanceDynamic* Tape = ColorMat(FLinearColor(0.62f, 0.55f, 0.32f));
	AddBoxVis(FVector(0, 0.065, 0), FVector(0.34f, 0.13f, 0.24f), Dark, FVector::ZeroVector, BombVisual);
	AddBoxVis(FVector(0, 0.065, 0), FVector(0.35f, 0.03f, 0.07f), Tape, FVector::ZeroVector, BombVisual);
	AddBoxVis(FVector(-0.06f, 0.145f, 0), FVector(0.16f, 0.035f, 0.12f), ColorMat(FLinearColor(0.10f, 0.32f, 0.20f)), FVector::ZeroVector, BombVisual);
	AddBoxVis(FVector(0.125f, 0.155f, 0.07f), FVector(0.05f, 0.045f, 0.05f), UnlitColor(FLinearColor(1.f, 0.1f, 0.05f), 1.f, false), FVector::ZeroVector, BombVisual);
	BombLight = NewObject<UPointLightComponent>(this, TEXT("BombLight"));
	BombLight->SetMobility(EComponentMobility::Movable);
	BombLight->SetupAttachment(BombVisual);
	BombLight->SetRelativeLocation(ToUE(FVector(0.125f, 0.16f, 0.07f)));
	BombLight->SetIntensityUnits(ELightUnits::Unitless);
	BombLight->SetIntensity(1.2f);
	BombLight->SetLightColor(FLinearColor(1.f, 0.15f, 0.05f));
	BombLight->SetAttenuationRadius(400.f);
	BombLight->RegisterComponent();
}

void ACsGameMode::LoadSettings()
{
	Settings.LoadFrom(CsSettingsFile());
}

void ACsGameMode::SaveSettings()
{
	Settings.SaveTo(CsSettingsFile());
}

void ACsGameMode::ApplySettings()
{
	if (SunLight)
	{
		if (UDirectionalLightComponent* L = Cast<UDirectionalLightComponent>(SunLight->GetLightComponent()))
		{
			L->SetCastShadows(Settings.bShadows);
		}
	}
	if (FogActor && FogActor->GetComponent())
	{
		FogActor->GetComponent()->SetVisibility(Settings.bFog);
	}
	if (GEngine)
	{
		GEngine->SetMaxFPS(Settings.FpsLimit > 0 ? (float)Settings.FpsLimit : 0.f);
	}
	// Actually apply graphics settings.
	if (IConsoleVariable* C = IConsoleManager::Get().FindConsoleVariable(TEXT("r.ScreenPercentage")))
		C->Set(Settings.RenderScale * 100.f, ECVF_SetByGameSetting);
	if (IConsoleVariable* C = IConsoleManager::Get().FindConsoleVariable(TEXT("r.AntiAliasingMethod")))
		C->Set(Settings.Msaa <= 0 ? 0 : (Settings.Msaa == 1 ? 2 : 4), ECVF_SetByGameSetting);
	if (IConsoleVariable* C = IConsoleManager::Get().FindConsoleVariable(TEXT("r.MaxAnisotropy")))
		C->Set(Settings.bAniso ? 8 : 1, ECVF_SetByGameSetting);
	SaveSettings();
}

UMaterialInstanceDynamic* ACsGameMode::ColorMat(const FLinearColor& C, bool bTrans)
{
	// cache opaque colors
	FString Key = FString::Printf(TEXT("%.3f_%.3f_%.3f"), C.R, C.G, C.B);
	if (!bTrans)
	{
		if (TObjectPtr<UMaterialInstanceDynamic>* Found = ColorMIDs.Find(Key)) return *Found;
	}
	UMaterialInterface* Parent = bTrans ? MatTrans.Get() : MatBasic.Get();
	if (!Parent) return nullptr;
	UMaterialInstanceDynamic* MID = UMaterialInstanceDynamic::Create(Parent, this);
	if (bTrans)
	{
		MID->SetVectorParameterValue(TEXT("Color"), C);
		MID->SetVectorParameterValue(TEXT("Tint"), C);
		MID->SetScalarParameterValue(TEXT("Opacity"), C.A);
	}
	else
	{
		MID->SetVectorParameterValue(TEXT("Color"), FLinearColor(C.R, C.G, C.B, 1.f));
	}
	if (!bTrans) ColorMIDs.Add(Key, MID);
	return MID;
}

UMaterialInstanceDynamic* ACsGameMode::UnlitColor(const FLinearColor& C, float Opacity, bool bTrans)
{
	if (bTrans) return ColorMat(FLinearColor(C.R, C.G, C.B, Opacity), true);
	if (!MatUnlit) return ColorMat(C);
	UMaterialInstanceDynamic* MID = UMaterialInstanceDynamic::Create(MatUnlit, this);
	MID->SetVectorParameterValue(TEXT("Color"), FLinearColor(C.R * 2.0f, C.G * 2.0f, C.B * 2.0f, 1.f));
	return MID;
}

UTexture2D* ACsGameMode::GetTex(const FString& Name)
{
	if (TObjectPtr<UTexture2D>* Found = Textures.Find(Name)) return *Found;
	FString Path = FString::Printf(TEXT("/Game/CS/Modern/%s_albedo.%s_albedo"), *Name, *Name);
	UTexture2D* Tex = LoadObject<UTexture2D>(nullptr, *Path);
	Textures.Add(Name, Tex);
	return Tex;
}

UMaterialInstanceDynamic* ACsGameMode::TexMat(UTexture2D* Tex, const FLinearColor& Tint, float Tile)
{
	if (!MatTex || !Tex) return ColorMat(Tint);
	UMaterialInstanceDynamic* MID = UMaterialInstanceDynamic::Create(MatTex, this);
	MID->SetTextureParameterValue(TEXT("Tex"), Tex);
	MID->SetVectorParameterValue(TEXT("Tint"), Tint);
	MID->SetScalarParameterValue(TEXT("Tile"), Tile);
	MID->SetScalarParameterValue(TEXT("Rough"), 1.0f);
	// Match normal/roughness maps to the albedo family.
	const FString Name = Tex->GetName();
	FString Family = Name;
	if (Family.EndsWith(TEXT("_albedo"))) Family.LeftChopInline(7);
	if (UTexture2D* N = LoadObject<UTexture2D>(nullptr, *FString::Printf(TEXT("/Game/CS/Modern/%s_normal.%s_normal"), *Family, *Family)))
		MID->SetTextureParameterValue(TEXT("NormalTex"), N);
	if (UTexture2D* R = LoadObject<UTexture2D>(nullptr, *FString::Printf(TEXT("/Game/CS/Modern/%s_rough.%s_rough"), *Family, *Family)))
		MID->SetTextureParameterValue(TEXT("RoughTex"), R);
	return MID;
}

UStaticMeshComponent* ACsGameMode::AddMesh(UStaticMesh* Mesh, const FVector& PosG, const FVector& SizeG, UMaterialInterface* Mat, const FVector& RotG, USceneComponent* Parent)
{
	if (!Mesh) return nullptr;
	USceneComponent* P = Parent ? Parent : Root.Get();
	UStaticMeshComponent* C = NewObject<UStaticMeshComponent>(this);
	C->SetMobility(EComponentMobility::Movable);
	C->SetStaticMesh(Mesh);
	if (Mat) C->SetMaterial(0, Mat);
	C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	if (Parent == BombVisual) { C->SetupAttachment(Parent); C->RegisterComponent(); }
	else { C->AttachToComponent(P, FAttachmentTransformRules::KeepRelativeTransform); C->RegisterComponent(); }
	// BasicShapes Cube is 100cm (1m), Godot-space size is in metres => scale = size directly.
	C->SetRelativeLocation(ToUE(PosG));
	C->SetRelativeScale3D(FVector(SizeG.X, SizeG.Z, SizeG.Y));
	// Rotations: Godot (pitch around X, yaw around Y, roll around Z)
	if (!RotG.IsNearlyZero())
	{
		// Godot (X right, Y up, Z depth) -> UE (X, Z, Y) flips handedness: negate all angles.
		C->SetRelativeRotation(FRotator(-RotG.Z, -RotG.Y, -RotG.X));
	}
	return C;
}

UStaticMeshComponent* ACsGameMode::AddBoxVis(const FVector& PosG, const FVector& SizeG, UMaterialInterface* Mat, const FVector& RotG, USceneComponent* Parent)
{
	return AddMesh(CubeMesh, PosG, SizeG, Mat, RotG, Parent);
}

UStaticMeshComponent* ACsGameMode::AddCylVis(const FVector& PosG, float Radius, float Height, UMaterialInterface* Mat, USceneComponent* Parent)
{
	// Engine cylinder is 100 tall (Z), radius 50 => scale (diameter, diameter, height)
	return AddMesh(CylinderMesh, PosG, FVector(Radius * 2.f, Height, Radius * 2.f), Mat, FVector::ZeroVector, Parent);
}

UStaticMeshComponent* ACsGameMode::AddSphereVis(const FVector& PosG, float Radius, UMaterialInterface* Mat, USceneComponent* Parent)
{
	return AddMesh(SphereMesh, PosG, FVector(Radius * 2.f, Radius * 2.f, Radius * 2.f), Mat, FVector::ZeroVector, Parent);
}

void ACsGameMode::AddCol(const FVector& CenterG, const FVector& SizeG)
{
	FColBox B;
	B.Min = CenterG - SizeG * 0.5f;
	B.Max = CenterG + SizeG * 0.5f;
	Colliders.Add(B);
}

void ACsGameMode::ClearMap()
{
	for (USceneComponent* C : MapComps)
	{
		if (C && IsValid(C)) C->DestroyComponent();
	}
	MapComps.Reset();
	Colliders.Reset();
	Nav.Reset();
}

void ACsGameMode::BuildMap(int32 Variant)
{
	ClearMap();
	MapVariant = FMath::Clamp(Variant, 0, 2);
	MapName = MapVariant == 0 ? TEXT("Dust2") : (MapVariant == 1 ? TEXT("Mirage") : TEXT("Inferno"));
	Layout.Reset();
	for (int32 j = 0; j < CsConst::GRID_H; ++j)
	{
		const TCHAR* Row = MapVariant == 0 ? LAYOUT_DUST2[j] : (MapVariant == 1 ? LAYOUT_MIRAGE[j] : LAYOUT_INFERNO[j]);
		Layout.Add(FString(Row));
	}

	// --- Nav graph ---
	{
		TSet<FIntPoint> Blocked;
		if (MapVariant == 0)
		{
			const FIntPoint B[] = { {17,1},{20,2},{21,5},{18,5},{16,3},{2,3},{5,2},{1,6},{4,7},{6,6},{10,7},{12,9},{19,10},{21,16},{14,19},{17,18},{15,3} };
			for (auto& P : B) Blocked.Add(P);
		}
		else
		{
			const FIntPoint B[] = { {3,10},{20,10},{7,4},{20,16} };
			for (auto& P : B) Blocked.Add(P);
		}
		for (int32 j = 0; j < CsConst::GRID_H; ++j)
			for (int32 i = 0; i < CsConst::GRID_W; ++i)
				if (Layout[j][i] == TEXT('.') && !Blocked.Contains(FIntPoint(i, j)))
					Nav.Add(FIntPoint(i, j), TArray<FIntPoint>());
		for (auto& KV : Nav)
		{
			const FIntPoint Dirs[] = { {1,0},{-1,0},{0,1},{0,-1} };
			for (auto& D : Dirs)
			{
				FIntPoint N = KV.Key + D;
				if (Nav.Contains(N)) KV.Value.Add(N);
			}
		}
	}

	// --- Materials ---
	UTexture2D* Sandstone = GetTex(TEXT("sandstone"));
	UTexture2D* FloorTex = GetTex(TEXT("floor"));
	UTexture2D* CrateTex = GetTex(TEXT("crate"));
	FLinearColor WallTint = MapVariant == 1 ? FLinearColor(0.92f, 0.96f, 0.93f) : (MapVariant == 2 ? FLinearColor(0.93f, 0.82f, 0.73f) : FLinearColor(1.0f, 0.99f, 0.97f));
	UMaterialInstanceDynamic* WallMats[3] = {
		TexMat(Sandstone, WallTint, 4.f),
		TexMat(Sandstone, WallTint * FLinearColor(0.92f, 0.92f, 0.92f), 4.f),
		TexMat(Sandstone, WallTint * FLinearColor(0.98f, 0.94f, 0.87f), 4.f)
	};
	UMaterialInstanceDynamic* WallDark = TexMat(Sandstone, WallTint * FLinearColor(0.74f, 0.69f, 0.63f), 4.f);
	FLinearColor TrimTint = MapVariant == 1 ? FLinearColor(0.25f, 0.43f, 0.42f) : (MapVariant == 2 ? FLinearColor(0.46f, 0.22f, 0.16f) : FLinearColor(0.36f, 0.305f, 0.245f));
	UMaterialInstanceDynamic* Trim = ColorMat(TrimTint);
	UMaterialInstanceDynamic* TrimLight = ColorMat(TrimTint * 1.55f + FLinearColor(0.10f, 0.10f, 0.10f, 0));
	UMaterialInstanceDynamic* Wood = ColorMat(FLinearColor(0.25f, 0.17f, 0.10f));
	UMaterialInstanceDynamic* WoodLeaf = ColorMat(FLinearColor(0.40f, 0.26f, 0.14f));
	UMaterialInstanceDynamic* Iron = ColorMat(FLinearColor(0.13f, 0.13f, 0.14f));
	UMaterialInstanceDynamic* FloorMat = TexMat(FloorTex, FLinearColor(1, 1, 1), 24.f);
	UMaterialInstanceDynamic* OuterFloor = TexMat(FloorTex, FLinearColor(0.88f, 0.84f, 0.78f), 40.f);
	UMaterialInstanceDynamic* CrateMat = TexMat(CrateTex, FLinearColor(1, 1, 1), 2.f);
	UMaterialInstanceDynamic* CrateFrame = ColorMat(FLinearColor(0.24f, 0.17f, 0.10f));

	// --- Ground ---
	{
		UStaticMeshComponent* G = AddBoxVis(FVector(0, -0.15f, 0), FVector(CsConst::GRID_W * CsConst::CELL + 2.f, 0.3f, CsConst::GRID_H * CsConst::CELL + 2.f), FloorMat);
		MapComps.Add(G);
		UStaticMeshComponent* Apron = AddBoxVis(FVector(0, -0.32f, 0), FVector(280.f, 0.04f, 280.f), OuterFloor);
		MapComps.Add(Apron);
	}

	// --- Walls: merged horizontal runs ---
	{
		for (int32 j = 0; j < CsConst::GRID_H; ++j)
		{
			int32 i = 0;
			while (i < CsConst::GRID_W)
			{
				if (Layout[j][i] != TEXT('#')) { ++i; continue; }
				int32 i0 = i;
				while (i < CsConst::GRID_W && Layout[j][i] == TEXT('#')) ++i;
				int32 i1 = i - 1;
				auto AddRun = [&](int32 a, int32 b)
				{
					int32 n = b - a + 1;
					bool bEdge = (j == 0 || j == CsConst::GRID_H - 1) || (a == 0 && b == 0) || (a == CsConst::GRID_W - 1 && b == CsConst::GRID_W - 1);
					float H = CsConst::WALL_H;
					if (bEdge) H = CsConst::OUTER_H + ((a * 7 + j * 13) % 4) * 0.5f;
					float cx = (a + b) * 0.5f - 11.5f;
					FVector P(cx * CsConst::CELL, H * 0.5f, (j - 10.5f) * CsConst::CELL);
					float W = n * CsConst::CELL;
					UMaterialInterface* M = WallMats[(a * 5 + j * 3 + (b - a) * 2) % 3];
					UStaticMeshComponent* C = AddBoxVis(P, FVector(W, H, CsConst::CELL), M);
					MapComps.Add(C);
					AddCol(P, FVector(W, H, CsConst::CELL));
					// trim caps
					MapComps.Add(AddBoxVis(P + FVector(0, H * 0.5f + 0.11f, 0), FVector(W + 0.16f, 0.24f, CsConst::CELL + 0.16f), TrimLight));
					MapComps.Add(AddBoxVis(P + FVector(0, -H * 0.5f + 0.22f, 0), FVector(W + 0.06f, 0.44f, CsConst::CELL + 0.06f), Trim));
					if (bEdge)
					{
						MapComps.Add(AddBoxVis(P + FVector(0, -H * 0.5f + 4.25f, 0), FVector(W + 0.10f, 0.20f, CsConst::CELL + 0.10f), TrimLight));
					}
				};
				if (j == 0 || j == CsConst::GRID_H - 1)
				{
					int32 s = i0;
					while (s <= i1)
					{
						int32 chunk = 3 + ((s * 5 + j * 3) % 4);
						int32 e = FMath::Min(i1, s + chunk - 1);
						AddRun(s, e);
						s = e + 1;
					}
				}
				else
				{
					AddRun(i0, i1);
				}
			}
		}
	}

	// --- Crates, barrels, sites, spawns, decor ---
	if (MapVariant == 0)
	{
		struct FCrateCell { int32 X, Y; };
		const FCrateCell Crates[] = { {17,1},{20,2},{21,5},{18,5},{16,3},{2,3},{5,2},{1,6},{4,7},{6,6},{10,7},{12,9},{19,10},{21,16},{14,19},{17,18},{15,3} };
		const float Sizes[] = { 1.6f,1.5f,1.5f,1.6f,1.4f,1.5f,1.4f,1.5f,1.6f,1.4f,1.6f,1.4f,1.5f,1.5f,1.6f,1.5f,1.4f };
		for (int32 k = 0; k < UE_ARRAY_COUNT(Crates); ++k)
		{
			float S = Sizes[k];
			FVector Base = CellToWorld(Crates[k].X, Crates[k].Y);
			FVector C(Base.X, S * 0.5f, Base.Z);
			MapComps.Add(AddMesh(BevelCubeMesh ? BevelCubeMesh.Get() : CubeMesh.Get(), C, FVector(S - 0.04f, S - 0.04f, S - 0.04f), CrateMat));
			for (float sy : { -1.f, 1.f })
				MapComps.Add(AddBoxVis(C + FVector(0, sy * (S * 0.5f - 0.11f), 0), FVector(S + 0.04f, 0.11f, S + 0.04f), CrateFrame));
			for (float sx : { -1.f, 1.f })
				for (float sz : { -1.f, 1.f })
					MapComps.Add(AddBoxVis(C + FVector(sx * (S * 0.5f - 0.05f), 0, sz * (S * 0.5f - 0.05f)), FVector(0.11f, S + 0.04f, 0.11f), CrateFrame));
			AddCol(C, FVector(S, S, S));
		}
		UMaterialInstanceDynamic* BarrelMat = ColorMat(FLinearColor(0.20f, 0.30f, 0.33f));
		UMaterialInstanceDynamic* BarrelBand = ColorMat(FLinearColor(0.45f, 0.46f, 0.48f));
		struct FBarrel { int32 X, Y; FVector Off; };
		const FBarrel Barrels[] = {
			{1,3,{1.0f,0,1.0f}},{3,8,{-0.9f,0,0.9f}},{6,7,{0.95f,0,0.95f}},{17,4,{1.05f,0,0.8f}},{21,2,{-1.0f,0,0.9f}},
			{19,6,{1.0f,0,0.8f}},{13,6,{0,0,-1.05f}},{10,4,{-1.05f,0,0}},{21,10,{-1.05f,0,0}},{19,17,{-1.05f,0,0}},
			{8,17,{0,0,1.05f}},{2,13,{1.05f,0,0}},{12,19,{-1.05f,0,0}}
		};
		for (const FBarrel& B : Barrels)
		{
			FVector P = CellToWorld(B.X, B.Y) + B.Off;
			MapComps.Add(AddCylVis(P + FVector(0, 0.525f, 0), 0.40f, 1.05f, BarrelMat));
			MapComps.Add(AddCylVis(P + FVector(0, 0.30f, 0), 0.412f, 0.07f, BarrelBand));
			MapComps.Add(AddCylVis(P + FVector(0, 0.78f, 0), 0.412f, 0.07f, BarrelBand));
			MapComps.Add(AddCylVis(P + FVector(0, 1.055f, 0), 0.36f, 0.025f, BarrelBand));
			AddCol(P + FVector(0, 0.525f, 0), FVector(0.72f, 1.05f, 0.72f));
		}

		FVector C11_2 = CellToWorld(11, 2);
		SiteA = CellToWorld(19, 4);
		SiteB = CellToWorld(4, 5);
		CTSpawns = { C11_2, CellToWorld(12, 2) + FVector(0.2f, 0, 0.5f), CellToWorld(10, 2) + FVector(-0.2f, 0, 0.5f), CellToWorld(13, 2) + FVector(-0.6f, 0, 0.4f), CellToWorld(9, 2) + FVector(0.3f, 0, 0.4f), CellToWorld(11, 1) + FVector(0, 0, 0.3f) };
		TSpawns = { CellToWorld(11, 18) + FVector(0.2f, 0, 0.6f), CellToWorld(11, 19) + FVector(-0.4f, 0, 0), CellToWorld(12, 18) + FVector(0.5f, 0, 0.6f), CellToWorld(13, 18) + FVector(0.2f, 0, 0.8f), CellToWorld(15, 19), CellToWorld(16, 18) + FVector(0, 0, 0.6f) };

		// ---- Dust2 decor ----
		// Covered tunnels + window passage roofs
		MapComps.Add(AddBoxVis(FVector(-27.0f, 3.75f, 4.5f), FVector(6.6f, 0.35f, 21.6f), WallDark));
		MapComps.Add(AddBoxVis(FVector(-27.0f, 3.97f, 4.5f), FVector(6.9f, 0.12f, 21.9f), TrimLight));
		for (int32 k = 0; k < 7; ++k)
			MapComps.Add(AddBoxVis(FVector(-27.0f, 3.42f, -4.5f + k * 3.0f), FVector(6.3f, 0.22f, 0.30f), Wood));
		MapComps.Add(AddBoxVis(FVector(-10.5f, 3.78f, -7.5f), FVector(15.4f, 0.30f, 3.5f), WallDark));
		MapComps.Add(AddBoxVis(FVector(-10.5f, 3.97f, -7.5f), FVector(15.7f, 0.10f, 3.8f), TrimLight));
		for (int32 k = 0; k < 5; ++k)
			MapComps.Add(AddBoxVis(FVector(-16.5f + k * 3.0f, 3.50f, -7.5f), FVector(0.26f, 0.20f, 3.4f), Wood));
		// Lanterns (emissive cubes + point lights)
		auto AddLantern = [this](const FVector& P, float Energy, float Range)
		{
			MapComps.Add(AddBoxVis(P + FVector(0, 0.22f, 0), FVector(0.46f, 0.05f, 0.46f), ColorMat(FLinearColor(0.13f, 0.13f, 0.14f))));
			MapComps.Add(AddBoxVis(P, FVector(0.30f, 0.34f, 0.30f), UnlitColor(FLinearColor(1.0f, 0.72f, 0.38f), 1.f, false)));
			UPointLightComponent* L = NewObject<UPointLightComponent>(this);
			L->SetMobility(EComponentMobility::Movable);
			L->AttachToComponent(Root.Get(), FAttachmentTransformRules::KeepRelativeTransform);
			L->SetRelativeLocation(ToUE(P - FVector(0, 0.05f, 0)));
			L->SetIntensityUnits(ELightUnits::Unitless);
			L->SetIntensity(Energy * 2.2f);
			L->SetLightColor(FLinearColor(1.0f, 0.72f, 0.42f));
			L->SetAttenuationRadius(Range * 100.f);
			L->RegisterComponent();
			MapComps.Add(L);
		};
		AddLantern(FVector(-27.0f, 2.95f, -1.5f), 1.9f, 9.5f);
		AddLantern(FVector(-27.0f, 2.95f, 9.0f), 1.9f, 9.5f);
		AddLantern(FVector(-10.5f, 3.12f, -7.5f), 1.5f, 8.0f);

		// Overhead bridges
		auto AddBridge = [this, &TrimLight, &Trim](const FVector& C, const FVector& S)
		{
			MapComps.Add(AddBoxVis(C, S, TexMat(GetTex(TEXT("sandstone")), FLinearColor(1, 0.99f, 0.97f), 4.f)));
			MapComps.Add(AddBoxVis(C + FVector(0, S.Y * 0.5f + 0.15f, 0), FVector(S.X + 0.18f, 0.30f, S.Z + 0.18f), TrimLight));
			if (S.X > S.Z)
				for (float s : { -1.f, 1.f })
					MapComps.Add(AddBoxVis(C + FVector(0, S.Y * 0.5f + 0.55f, s * (S.Z * 0.5f - 0.16f)), FVector(S.X * 0.82f, 0.55f, 0.22f), Trim));
			else
				for (float s : { -1.f, 1.f })
					MapComps.Add(AddBoxVis(C + FVector(s * (S.X * 0.5f - 0.16f), S.Y * 0.5f + 0.55f, 0), FVector(0.22f, 0.55f, S.Z * 0.82f), Trim));
		};
		AddBridge(FVector(-1.5f, 4.75f, -12.0f), FVector(9.6f, 0.55f, 1.5f));
		AddBridge(FVector(-3.0f, 4.72f, 10.5f), FVector(6.6f, 0.55f, 1.4f));
		AddBridge(FVector(9.0f, 4.75f, -12.0f), FVector(1.4f, 0.55f, 6.6f));
		AddBridge(FVector(-15.0f, 4.75f, 18.0f), FVector(1.4f, 0.55f, 6.6f));
		AddBridge(FVector(25.5f, 4.75f, -3.0f), FVector(9.6f, 0.55f, 1.5f));
		AddBridge(FVector(25.5f, 4.75f, 18.0f), FVector(9.6f, 0.55f, 1.5f));

		// Market stall on T spawn
		MapComps.Add(AddBoxVis(FVector(12.2f, 0.80f, 29.0f), FVector(5.2f, 0.10f, 1.5f), WoodLeaf));
		MapComps.Add(AddBoxVis(FVector(12.2f, 0.40f, 29.0f), FVector(4.8f, 0.72f, 1.25f), Wood));
		MapComps.Add(AddBoxVis(FVector(10.4f, 1.05f, 28.9f), FVector(0.55f, 0.42f, 0.55f), ColorMat(FLinearColor(0.62f, 0.36f, 0.22f))));
		MapComps.Add(AddBoxVis(FVector(13.9f, 1.02f, 29.05f), FVector(0.62f, 0.36f, 0.45f), ColorMat(FLinearColor(0.30f, 0.42f, 0.36f))));
		// Awnings (stripes)
		auto AddAwning = [this, &Wood](float WallZ, float FrontZ, float X0, float X1, float YWall, float YFront, FLinearColor A, FLinearColor B)
		{
			int32 n = FMath::Max(4, FMath::RoundToInt((X1 - X0) / 0.8f));
			float W = (X1 - X0) / n;
			float DZ = FrontZ - WallZ;
			float SlopeDeg = FMath::RadiansToDegrees(FMath::Atan2(YWall - YFront, FMath::Abs(DZ)));
			float Len = FMath::Sqrt(DZ * DZ + (YWall - YFront) * (YWall - YFront));
			for (int32 k = 0; k < n; ++k)
			{
				UMaterialInstanceDynamic* M = ColorMat(k % 2 == 0 ? A : B);
				float X = X0 + (k + 0.5f) * W;
				MapComps.Add(AddBoxVis(FVector(X, (YWall + YFront) * 0.5f, (WallZ + FrontZ) * 0.5f), FVector(W + 0.01f, 0.05f, Len), M, FVector(SlopeDeg, 0, 0)));
				MapComps.Add(AddBoxVis(FVector(X, YFront - 0.16f, FrontZ), FVector(W + 0.01f, 0.30f, 0.045f), M));
			}
			for (float s : { X0 + 0.12f, X1 - 0.12f })
				MapComps.Add(AddBoxVis(FVector(s, YFront * 0.5f, FrontZ), FVector(0.10f, YFront, 0.10f), Wood));
		};
		AddAwning(30.0f, 26.2f, 9.2f, 15.2f, 3.4f, 2.75f, FLinearColor(0.62f, 0.18f, 0.14f), FLinearColor(0.86f, 0.80f, 0.68f));
		AddAwning(-30.0f, -26.6f, -3.6f, 2.8f, 3.45f, 2.85f, FLinearColor(0.20f, 0.36f, 0.62f), FLinearColor(0.86f, 0.84f, 0.78f));
	}
	else
	{
		// Variant spawns/sites/cover
		if (MapVariant == 1)
		{
			SiteA = CellToWorld(18, 3);
			SiteB = CellToWorld(4, 17);
			CTSpawns = { CellToWorld(11, 2), CellToWorld(12, 2), CellToWorld(10, 2), CellToWorld(13, 2), CellToWorld(11, 1), CellToWorld(12, 1) };
			TSpawns = { CellToWorld(5, 19), CellToWorld(6, 19), CellToWorld(7, 19), CellToWorld(16, 19), CellToWorld(17, 19), CellToWorld(18, 19) };
		}
		else
		{
			SiteA = CellToWorld(19, 3);
			SiteB = CellToWorld(4, 15);
			CTSpawns = { CellToWorld(13, 2), CellToWorld(14, 2), CellToWorld(12, 2), CellToWorld(15, 2), CellToWorld(13, 1), CellToWorld(14, 1) };
			TSpawns = { CellToWorld(10, 19), CellToWorld(11, 19), CellToWorld(12, 19), CellToWorld(13, 19), CellToWorld(9, 19), CellToWorld(14, 19) };
		}
		bool bMirage = MapVariant == 1;
		UMaterialInstanceDynamic* Stone = ColorMat(bMirage ? FLinearColor(0.62f, 0.57f, 0.47f) : FLinearColor(0.42f, 0.29f, 0.22f));
		const FIntPoint Cells[] = { {3,10},{20,10},{7,4},{20,16} };
		for (const FIntPoint& Cell : Cells)
		{
			FVector P = CellToWorld(Cell.X, Cell.Y);
			FVector C = P + FVector(0, 0.85f, 0);
			MapComps.Add(AddBoxVis(C, FVector(1.0f, 1.7f, 1.0f), Stone));
			AddCol(C, FVector(1.0f, 1.7f, 1.0f));
		}
		// Site accent bars
		UMaterialInstanceDynamic* Accent = ColorMat(bMirage ? FLinearColor(0.28f, 0.62f, 0.68f) : FLinearColor(0.72f, 0.34f, 0.20f));
		for (const FVector& Site : { SiteA, SiteB })
		{
			for (int32 k = 0; k < 4; ++k)
			{
				float Angle = 2.f * PI * k / 4.f;
				MapComps.Add(AddBoxVis(Site + FVector(FMath::Cos(Angle) * 4.2f, 0.08f, FMath::Sin(Angle) * 4.2f), FVector(0.18f, 0.16f, 1.5f), Accent, FVector(0, -FMath::RadiansToDegrees(Angle), 0)));
			}
		}
	}

	// Sites (colored ground markers)
	BuildSite(TEXT("A"), SiteA, FLinearColor(1.0f, 0.38f, 0.18f));
	BuildSite(TEXT("B"), SiteB, FLinearColor(1.0f, 0.38f, 0.18f));

	BuildSkyline();
}

void ACsGameMode::BuildSite(const FString& Letter, const FVector& Center, const FLinearColor& C)
{
	UMaterialInstanceDynamic* ZoneMat = UnlitColor(FLinearColor(C.R * 0.55f, C.G * 0.55f, C.B * 0.55f), 1.f, false);
	MapComps.Add(AddBoxVis(Center + FVector(0, 0.018f, 0), FVector(6.4f, 0.02f, 6.4f), ZoneMat));
	UMaterialInstanceDynamic* Br = UnlitColor(C, 1.f, false);
	float Half = 3.2f, Arm = 0.95f;
	for (float sx : { -1.f, 1.f })
		for (float sz : { -1.f, 1.f })
		{
			MapComps.Add(AddBoxVis(Center + FVector(sx * Half, 0.035f, sz * (Half - Arm * 0.5f)), FVector(0.09f, 0.02f, Arm), Br));
			MapComps.Add(AddBoxVis(Center + FVector(sx * (Half - Arm * 0.5f), 0.035f, sz * Half), FVector(Arm, 0.02f, 0.09f), Br));
		}
}

void ACsGameMode::BuildSkyline()
{
	const FLinearColor Cols[4] = { {0.72f,0.62f,0.47f},{0.64f,0.55f,0.42f},{0.79f,0.69f,0.53f},{0.56f,0.49f,0.39f} };
	UMaterialInstanceDynamic* Dark = ColorMat(FLinearColor(0.22f, 0.20f, 0.19f));
	UMaterialInstanceDynamic* Roof = ColorMat(FLinearColor(0.50f, 0.42f, 0.33f));
	FRandomStream Rng(4242);
	for (int32 i = 0; i < 46; ++i)
	{
		float Ang = 2.f * PI * i / 46.f + Rng.FRandRange(-0.04f, 0.04f);
		float Dist = Rng.FRandRange(48.f, 80.f);
		float W = Rng.FRandRange(7.f, 15.f);
		float D = Rng.FRandRange(6.f, 12.f);
		float H = Rng.FRandRange(9.f, 24.f);
		if (i % 6 == 0) H = Rng.FRandRange(26.f, 38.f);
		FVector Pos(FMath::Cos(Ang) * Dist, H * 0.5f - 0.3f, FMath::Sin(Ang) * Dist);
		FLinearColor Col = Cols[Rng.RandRange(0, 3)];
		float YawDeg = -FMath::RadiansToDegrees(Ang) + 90.f;
		MapComps.Add(AddBoxVis(Pos, FVector(W, H, D), ColorMat(Col), FVector(0, YawDeg, 0)));
		MapComps.Add(AddBoxVis(Pos + FVector(0, H * 0.5f + 0.25f, 0), FVector(W + 0.5f, 0.5f, D + 0.5f), Roof, FVector(0, YawDeg, 0)));
		if (H > 11.f && i % 3 != 0)
		{
			int32 Floors = (int32)((H - 3.f) / 2.8f);
			for (int32 f = 0; f < Floors; ++f)
			{
				float Wy = -H * 0.5f + 2.4f + f * 2.8f;
				float Off = Dist - D * 0.5f - 0.035f;
				FVector WPos(FMath::Cos(Ang) * Off, H * 0.5f - 0.3f + Wy, FMath::Sin(Ang) * Off);
				MapComps.Add(AddBoxVis(WPos, FVector(W * 0.64f, 0.55f, 0.06f), Dark, FVector(0, YawDeg, 0)));
			}
		}
	}
}

// ---------------------------------------------------------------------------
// Audio
// ---------------------------------------------------------------------------

USoundBase* ACsGameMode::GetSound(const FString& Name)
{
	if (TObjectPtr<USoundBase>* Found = Sounds.Find(Name)) return *Found;
	FString Path = FString::Printf(TEXT("/Game/CS/Audio/%s.%s"), *Name, *Name);
	USoundBase* S = LoadObject<USoundBase>(nullptr, *Path);
	Sounds.Add(Name, S);
	return S;
}

void ACsGameMode::Sfx(const FString& Name, float Vol, float Pitch)
{
	if (USoundBase* S = GetSound(Name))
	{
		UGameplayStatics::PlaySound2D(this, S, FMath::Clamp(Vol, 0.001f, 1.f), FMath::Clamp(Pitch, 0.5f, 2.0f));
	}
}

void ACsGameMode::SfxAt(const FString& Name, const FVector& PosG, const FVector& ListenerG, float Vol)
{
	float D = FVector::Dist(PosG, ListenerG);
	float V = Vol * FMath::Clamp(1.f - D / 42.f, 0.f, 1.f);
	if (V > 0.02f) Sfx(Name, V, FMath::FRandRange(0.95f, 1.05f));
}
