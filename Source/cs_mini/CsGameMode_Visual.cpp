#include "CsGameMode.h"
#include "Engine/Texture.h"
#include "CsPawn.h"
#include "CsPlayerController.h"
#include "Engine/World.h"
#include "Engine/StaticMesh.h"
#include "Components/StaticMeshComponent.h"
#include "Components/SceneComponent.h"
#include "Camera/CameraComponent.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "UnrealClient.h"
#include "GameFramework/PlayerController.h"

// ============================================================================
// Helpers
// ============================================================================

static FVector CamToUE(const FVector& G) { return FVector(-G.Z, G.X, G.Y) * 100.f; }
static FRotator CamRotToUE(const FVector& R) { return FRotator(R.Z, -R.X, -R.Y); }

static UMaterialInstanceDynamic* MetalMat(ACsGameMode* GM, const FLinearColor& C, float Metal = 0.72f, float Rough = 0.34f)
{
	const FString Key = FString::Printf(TEXT("%.3f_%.3f_%.3f_%.2f_%.2f"), C.R, C.G, C.B, Metal, Rough);
	if (TObjectPtr<UMaterialInstanceDynamic>* F = GM->MetalMIDs.Find(Key)) return *F;
	UMaterialInterface* Parent = LoadObject<UMaterialInterface>(nullptr, TEXT("/Game/CS/M_CsColor.M_CsColor"));
	if (!Parent) return GM->ColorMat(C);
	UMaterialInstanceDynamic* MID = UMaterialInstanceDynamic::Create(Parent, GM);
	MID->SetVectorParameterValue(TEXT("Color"), FLinearColor(C.R, C.G, C.B, 1.f));
	MID->SetScalarParameterValue(TEXT("Metal"), Metal);
	MID->SetScalarParameterValue(TEXT("Rough"), Rough);
	MID->SetScalarParameterValue(TEXT("DetailTile"), 14.f);
	// Flat normal: the fabric detail normal shimmers on weapon UVs.
	if (UTexture* Flat = LoadObject<UTexture>(nullptr, TEXT("/Engine/EngineMaterials/DefaultNormal.DefaultNormal")))
		MID->SetTextureParameterValue(TEXT("DetailNormal"), Flat);
	GM->MetalMIDs.Add(Key, MID);
	return MID;
}

UStaticMeshComponent* ACsGameMode::AddVMPart(USceneComponent* Parent, UStaticMesh* Mesh, const FVector& PosG, const FVector& SizeG, UMaterialInterface* Mat, const FVector& RotG)
{
	if (!Mesh || !Parent) return nullptr;
	UStaticMeshComponent* C = NewObject<UStaticMeshComponent>(this);
	C->SetMobility(EComponentMobility::Movable);
	C->SetStaticMesh(Mesh);
	if (Mat) C->SetMaterial(0, Mat);
	C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	C->SetCastShadow(false);
	C->AttachToComponent(Parent, FAttachmentTransformRules::KeepRelativeTransform);
	C->SetRelativeLocation(CamToUE(PosG));
	C->SetRelativeScale3D(FVector(SizeG.Z, SizeG.X, SizeG.Y));
	C->SetRelativeRotation(CamRotToUE(RotG));
	C->RegisterComponent();
	ViewModelComps.Add(C);
	return C;
}

UStaticMeshComponent* ACsGameMode::AddGunPart(USceneComponent* Parent, UStaticMesh* Mesh, const FVector& PosG, const FVector& SizeG, UMaterialInterface* Mat, const FVector& RotG, bool bVM, TArray<USceneComponent*>* OutParts)
{
	if (bVM) return AddVMPart(Parent, Mesh, PosG, SizeG, Mat, RotG);
	UStaticMeshComponent* C = AddMesh(Mesh, PosG, SizeG, Mat, RotG, Parent);
	if (C && OutParts) OutParts->Add(C);
	return C;
}

void ACsGameMode::BuildGunModel(USceneComponent* Parent, const FString& Id, bool bVM, TArray<USceneComponent*>* OutParts)
{
	if (!Parent) return;

	// Real meshes (see import_weapons.py). Falls back to the old box guns if not imported.
	auto AddModel = [&](const TCHAR* Prefix) -> bool
	{
		const FString Name = FString::Printf(TEXT("%s_%s"), Prefix, *Id);
		UStaticMesh* Mesh = LoadObject<UStaticMesh>(nullptr, *FString::Printf(TEXT("/Game/CS/Modern/Weapons/%s.%s"), *Name, *Name), nullptr, LOAD_NoWarn | LOAD_Quiet);
		if (!Mesh) return false;
		// Meshes are authored in UE space (X forward). Bot space faces -Y, hence the 90 deg yaw.
		UStaticMeshComponent* C = AddGunPart(Parent, Mesh, FVector::ZeroVector, FVector(1.f), nullptr,
			bVM ? FVector::ZeroVector : FVector(0.f, 90.f, 0.f), bVM, OutParts);
		if (!C) return false;

		struct FSlot { const TCHAR* Name; FLinearColor Color; float Metal; float Rough; };
		// Longer names first: "wood_dark" must win over "wood" and "dark".
		static const FSlot Slots[] = {
			{ TEXT("wood_dark"),  FLinearColor(0.16f, 0.07f, 0.025f), 0.0f, 0.55f },
			{ TEXT("olive_dark"), FLinearColor(0.07f, 0.10f, 0.05f),  0.0f, 0.65f },
			{ TEXT("silver"),     FLinearColor(0.60f, 0.62f, 0.66f),  1.0f, 0.24f },
			{ TEXT("steel"),      FLinearColor(0.20f, 0.21f, 0.23f),  0.9f, 0.32f },
			{ TEXT("dark"),       FLinearColor(0.045f, 0.05f, 0.06f), 0.8f, 0.40f },
			{ TEXT("poly"),       FLinearColor(0.022f, 0.025f, 0.03f),0.0f, 0.55f },
			{ TEXT("rubber"),     FLinearColor(0.012f, 0.012f, 0.014f),0.0f, 0.85f },
			{ TEXT("wood"),       FLinearColor(0.30f, 0.12f, 0.035f), 0.0f, 0.45f },
			{ TEXT("tan"),        FLinearColor(0.26f, 0.13f, 0.035f), 0.5f, 0.42f },
			{ TEXT("olive"),      FLinearColor(0.12f, 0.17f, 0.08f),  0.0f, 0.60f },
			{ TEXT("glass"),      FLinearColor(0.05f, 0.25f, 0.45f),  0.9f, 0.05f },
			{ TEXT("red"),        FLinearColor(1.0f, 0.03f, 0.02f),   0.0f, 0.30f },
			{ TEXT("glove"),      FLinearColor(0.025f, 0.03f, 0.038f),0.0f, 0.75f },
			{ TEXT("sleeve"),     FLinearColor(0.04f, 0.065f, 0.13f), 0.0f, 0.90f },
		};
		const TArray<FName> SlotNames = C->GetMaterialSlotNames();
		for (int32 i = 0; i < SlotNames.Num(); ++i)
		{
			const FString Slot = SlotNames[i].ToString();
			for (const FSlot& S : Slots)
			{
				if (Slot.Contains(S.Name)) { C->SetMaterial(i, MetalMat(this, S.Color, S.Metal, S.Rough)); break; }
			}
		}
		return true;
	};
	if (AddModel(TEXT("SM_W")))
	{
		if (bVM) AddModel(TEXT("SM_H"));
		return;
	}

	const FLinearColor Steel(0.30f, 0.32f, 0.35f), SteelL(0.62f, 0.65f, 0.69f), Dark(0.075f, 0.085f, 0.10f), Poly(0.05f, 0.055f, 0.065f);
	const FLinearColor Rubber(0.035f, 0.037f, 0.042f), Wood(0.42f, 0.21f, 0.08f), WoodD(0.28f, 0.14f, 0.055f), Olive(0.23f, 0.30f, 0.19f), OliveD(0.15f, 0.20f, 0.13f);
	const FLinearColor Gold(0.72f, 0.55f, 0.25f), GlassC(0.35f, 0.72f, 0.95f), SightRed(1.0f, 0.15f, 0.1f), Glove(0.055f, 0.062f, 0.075f), Sleeve(0.10f, 0.14f, 0.22f);
	const float D2R = PI / 180.f;

	auto Box = [&](const FVector& Size, const FVector& Pos, const FLinearColor& Col, const FVector& RotDeg = FVector::ZeroVector)
	{
		AddGunPart(Parent, BevelCubeMesh ? BevelCubeMesh.Get() : CubeMesh.Get(), Pos, Size, MetalMat(this, Col), RotDeg, bVM, OutParts);
	};
	auto Cyl = [&](float R, float H, const FVector& Pos, const FLinearColor& Col, const FVector& RotDeg = FVector(90.f, 0.f, 0.f))
	{
		AddGunPart(Parent, CylinderMesh, Pos, FVector(R * 2.f, H, R * 2.f), MetalMat(this, Col), RotDeg, bVM, OutParts);
	};
	auto Sph = [&](float R, const FVector& Pos, const FLinearColor& Col)
	{
		AddGunPart(Parent, SphereMesh, Pos, FVector(R * 2.f), MetalMat(this, Col), FVector::ZeroVector, bVM, OutParts);
	};
	auto Pistol = [&](float S, const FLinearColor& Slide, bool bSuppressor, bool bBoxy)
	{
		Box(FVector(0.048f, 0.060f, 0.245f) * S, FVector(0, 0.038f, -0.055f) * S, Slide);
		if (bBoxy) Box(FVector(0.050f, 0.022f, 0.20f) * S, FVector(0, 0.022f, -0.05f) * S, Dark);
		else Box(FVector(0.036f, 0.014f, 0.18f) * S, FVector(0, 0.070f, -0.06f) * S, Steel);
		Box(FVector(0.044f, 0.042f, 0.205f) * S, FVector(0, -0.005f, -0.04f) * S, Poly);
		Cyl(0.0125f * S, 0.07f * S, FVector(0, 0.038f, -0.19f) * S, Steel);
		if (bSuppressor)
		{
			Cyl(0.027f * S, 0.21f * S, FVector(0, 0.038f, -0.285f) * S, Poly);
			Cyl(0.029f * S, 0.015f * S, FVector(0, 0.038f, -0.385f) * S, Steel);
		}
		Box(FVector(0.047f, 0.135f, 0.068f) * S, FVector(0, -0.095f, 0.055f) * S, Poly, FVector(12.6f, 0, 0));
		for (int32 i = 0; i < 3; ++i)
			Box(FVector(0.050f, 0.012f, 0.062f) * S, FVector(0, -0.066f - i * 0.03f, 0.031f + i * 0.007f) * S, Rubber, FVector(12.6f, 0, 0));
		Box(FVector(0.050f, 0.016f, 0.075f) * S, FVector(0, -0.165f, 0.080f) * S, Steel, FVector(12.6f, 0, 0));
		Box(FVector(0.020f, 0.012f, 0.065f) * S, FVector(0, -0.046f, -0.012f) * S, Dark);
		Box(FVector(0.016f, 0.036f, 0.012f) * S, FVector(0, -0.036f, -0.040f) * S, Dark);
		Box(FVector(0.032f, 0.012f, 0.018f) * S, FVector(0, 0.074f, 0.055f) * S, Dark);
		Box(FVector(0.012f, 0.014f, 0.02f) * S, FVector(0, 0.076f, -0.17f) * S, Dark);
	};

	if (Id == TEXT("knife"))
	{
		Box(FVector(0.036f, 0.048f, 0.16f), FVector(0, -0.055f, 0.07f), Rubber, FVector(-6.9f, 0, 0));
		for (int32 i = 0; i < 4; ++i)
			Box(FVector(0.040f, 0.050f, 0.012f), FVector(0, -0.064f - i * 0.006f, 0.015f + i * 0.035f), Dark, FVector(-6.9f, 0, 0));
		Box(FVector(0.11f, 0.02f, 0.03f), FVector(0, -0.03f, -0.015f), Steel, FVector(-6.9f, 0, 0));
		Box(FVector(0.014f, 0.052f, 0.25f), FVector(0, -0.012f, -0.155f), SteelL, FVector(-3.4f, 0, 0));
		Box(FVector(0.010f, 0.018f, 0.25f), FVector(0.004f, 0.006f, -0.155f), Steel, FVector(-3.4f, 0, 0));
		Box(FVector(0.014f, 0.036f, 0.07f), FVector(0, 0.002f, -0.305f), SteelL, FVector(-14.3f, 0, 0));
	}
	else if (Id == TEXT("usp")) Pistol(1.0f, Dark, true, false);
	else if (Id == TEXT("glock")) Pistol(1.02f, Dark, false, true);
	else if (Id == TEXT("deagle"))
	{
		Pistol(1.28f, SteelL, false, false);
		Box(FVector(0.030f, 0.018f, 0.20f), FVector(0, 0.074f, -0.08f), SteelL);
		Box(FVector(0.05f, 0.016f, 0.06f), FVector(0, 0.064f, -0.175f), Gold);
	}
	else if (Id == TEXT("mp9"))
	{
		Box(FVector(0.062f, 0.085f, 0.32f), FVector(0, 0, -0.06f), Poly);
		Box(FVector(0.05f, 0.022f, 0.28f), FVector(0, 0.052f, -0.07f), Steel);
		Box(FVector(0.066f, 0.03f, 0.10f), FVector(0, 0.003f, -0.20f), Dark);
		Cyl(0.014f, 0.10f, FVector(0, 0.016f, -0.27f), Steel);
		Cyl(0.021f, 0.04f, FVector(0, 0.016f, -0.325f), Dark);
		Box(FVector(0.035f, 0.07f, 0.19f), FVector(0.054f, 0.012f, 0.13f), Dark);
		Box(FVector(0.042f, 0.115f, 0.058f), FVector(0, -0.098f, 0.045f), Poly, FVector(11.5f, 0, 0));
		Box(FVector(0.036f, 0.21f, 0.052f), FVector(0, -0.215f, 0.078f), Dark, FVector(11.5f, 0, 0));
		Box(FVector(0.052f, 0.022f, 0.064f), FVector(0, -0.318f, 0.100f), Steel, FVector(11.5f, 0, 0));
		Box(FVector(0.05f, 0.045f, 0.075f), FVector(0, 0.083f, -0.015f), Dark);
		Sph(0.008f, FVector(0, 0.095f, -0.045f), SightRed);
		Box(FVector(0.02f, 0.02f, 0.09f), FVector(0, -0.062f, -0.17f), Poly);
	}
	else if (Id == TEXT("ak47"))
	{
		Box(FVector(0.058f, 0.088f, 0.34f), FVector(0, 0, 0.02f), Dark);
		Box(FVector(0.052f, 0.03f, 0.26f), FVector(0, 0.055f, 0.0f), Steel);
		Box(FVector(0.05f, 0.088f, 0.30f), FVector(0, -0.038f, 0.32f), Wood, FVector(-5.7f, 0, 0));
		Box(FVector(0.058f, 0.115f, 0.022f), FVector(0, -0.062f, 0.468f), Dark, FVector(-5.7f, 0, 0));
		Box(FVector(0.044f, 0.125f, 0.062f), FVector(0, -0.105f, 0.105f), WoodD, FVector(14.9f, 0, 0));
		Box(FVector(0.066f, 0.062f, 0.25f), FVector(0, -0.006f, -0.285f), Wood);
		Box(FVector(0.048f, 0.042f, 0.20f), FVector(0, 0.050f, -0.265f), WoodD);
		Cyl(0.014f, 0.20f, FVector(0, 0.066f, -0.37f), Steel);
		Cyl(0.013f, 0.38f, FVector(0, 0.014f, -0.47f), Dark);
		Cyl(0.020f, 0.055f, FVector(0, 0.014f, -0.675f), Steel);
		Box(FVector(0.014f, 0.075f, 0.025f), FVector(0, 0.075f, -0.615f), Dark);
		Box(FVector(0.034f, 0.03f, 0.045f), FVector(0, 0.06f, -0.12f), Dark);
		Box(FVector(0.042f, 0.11f, 0.075f), FVector(0, -0.115f, -0.055f), Gold, FVector(10.3f, 0, 0));
		Box(FVector(0.042f, 0.11f, 0.075f), FVector(0, -0.205f, -0.085f), Gold, FVector(24.1f, 0, 0));
		Box(FVector(0.040f, 0.11f, 0.075f), FVector(0, -0.285f, -0.132f), Gold, FVector(37.8f, 0, 0));
		Cyl(0.010f, 0.06f, FVector(0.038f, 0.02f, 0.10f), Steel, FVector(0, 0, 90.f));
		Box(FVector(0.008f, 0.018f, 0.14f), FVector(0.032f, 0.035f, 0.09f), Steel);
	}
	else if (Id == TEXT("m4"))
	{
		Box(FVector(0.052f, 0.072f, 0.30f), FVector(0, 0.025f, -0.02f), Dark);
		Box(FVector(0.052f, 0.062f, 0.23f), FVector(0, -0.032f, 0.02f), Steel);
		Cyl(0.021f, 0.23f, FVector(0, 0.012f, 0.26f), Dark);
		Box(FVector(0.052f, 0.105f, 0.21f), FVector(0, -0.022f, 0.35f), Poly);
		Box(FVector(0.058f, 0.125f, 0.024f), FVector(0, -0.022f, 0.462f), Rubber);
		Box(FVector(0.042f, 0.115f, 0.058f), FVector(0, -0.112f, 0.085f), Poly, FVector(18.3f, 0, 0));
		Box(FVector(0.036f, 0.18f, 0.068f), FVector(0, -0.145f, 0.005f), Steel, FVector(6.9f, 0, 0));
		Box(FVector(0.058f, 0.068f, 0.30f), FVector(0, 0.012f, -0.30f), Poly);
		Box(FVector(0.032f, 0.018f, 0.31f), FVector(0, 0.054f, -0.30f), Steel);
		for (int32 i = 0; i < 5; ++i)
			Box(FVector(0.06f, 0.014f, 0.02f), FVector(0, -0.012f, -0.20f - i * 0.05f), Dark);
		Cyl(0.029f, 0.27f, FVector(0, 0.016f, -0.59f), Poly);
		Cyl(0.031f, 0.022f, FVector(0, 0.016f, -0.735f), Dark);
		Box(FVector(0.018f, 0.05f, 0.03f), FVector(0, 0.07f, -0.41f), Dark);
		Box(FVector(0.034f, 0.035f, 0.03f), FVector(0, 0.07f, 0.075f), Dark);
		Box(FVector(0.06f, 0.02f, 0.035f), FVector(0, 0.066f, 0.115f), Steel);
	}
	else if (Id == TEXT("awp"))
	{
		Box(FVector(0.064f, 0.105f, 0.44f), FVector(0, -0.008f, 0.22f), Olive);
		Box(FVector(0.07f, 0.034f, 0.22f), FVector(0, 0.055f, 0.25f), OliveD);
		Box(FVector(0.066f, 0.13f, 0.025f), FVector(0, -0.02f, 0.452f), Rubber);
		Box(FVector(0.056f, 0.13f, 0.075f), FVector(0, -0.105f, 0.105f), OliveD, FVector(15.5f, 0, 0));
		Box(FVector(0.066f, 0.082f, 0.31f), FVector(0, 0.012f, -0.035f), OliveD);
		Box(FVector(0.05f, 0.072f, 0.11f), FVector(0, -0.058f, -0.02f), Dark);
		Cyl(0.020f, 0.62f, FVector(0, 0.024f, -0.50f), Dark);
		Cyl(0.029f, 0.095f, FVector(0, 0.024f, -0.845f), Steel);
		Cyl(0.030f, 0.32f, FVector(0, 0.125f, -0.06f), Poly);
		Cyl(0.043f, 0.12f, FVector(0, 0.125f, -0.255f), Poly);
		Cyl(0.037f, 0.10f, FVector(0, 0.125f, 0.135f), Poly);
		Cyl(0.036f, 0.006f, FVector(0, 0.125f, -0.317f), GlassC);
		Cyl(0.031f, 0.006f, FVector(0, 0.125f, 0.187f), GlassC);
		Box(FVector(0.028f, 0.065f, 0.035f), FVector(0, 0.075f, -0.16f), Dark);
		Box(FVector(0.028f, 0.065f, 0.035f), FVector(0, 0.075f, 0.055f), Dark);
		// Bolt handle.
		Cyl(0.010f, 0.055f, FVector(0.047f, 0.045f, 0.055f), SteelL, FVector(0, 0, 90.f));
		Sph(0.018f, FVector(0.075f, 0.045f, 0.055f), SteelL);
	}
	else
	{
		Pistol(1.0f, Dark, false, false);
	}

	if (bVM)
	{
		// Gloved hands + sleeves.
		const bool bPistol = Id == TEXT("usp") || Id == TEXT("glock") || Id == TEXT("deagle");
		const bool bKnife = Id == TEXT("knife");
		if (bKnife)
		{
			Box(FVector(0.085f, 0.095f, 0.10f), FVector(0, -0.075f, 0.09f), Glove, FVector(11.5f, 0, 0));
			Box(FVector(0.10f, 0.10f, 0.42f), FVector(0.06f, -0.20f, 0.34f), Sleeve, FVector(28.f, 12.f, 0));
		}
		else
		{
			Box(FVector(0.085f, 0.095f, 0.10f), FVector(0.008f, -0.095f, 0.075f), Glove, FVector(11.5f, 0, 0));
			Box(FVector(0.11f, 0.11f, 0.44f), FVector(0.11f, -0.26f, 0.34f), Sleeve, FVector(30.f, 14.f, 0));
			if (bPistol)
			{
				Box(FVector(0.085f, 0.085f, 0.10f), FVector(-0.03f, -0.115f, 0.075f), Glove, FVector(11.5f, 0, 0));
				Box(FVector(0.11f, 0.11f, 0.44f), FVector(-0.13f, -0.26f, 0.34f), Sleeve, FVector(30.f, -14.f, 0));
			}
			else
			{
				const float HZ = Id == TEXT("mp9") ? -0.20f : -0.29f;
				Box(FVector(0.095f, 0.078f, 0.15f), FVector(-0.006f, -0.045f, HZ), Glove);
				Box(FVector(0.11f, 0.11f, 0.46f), FVector(-0.12f, -0.22f, HZ + 0.30f), Sleeve, FVector(28.f, -18.f, 0));
			}
		}
	}
}

// ============================================================================
// Player viewmodel
// ============================================================================

void ACsGameMode::ClearViewModel()
{
	for (USceneComponent* C : ViewModelComps)
	{
		if (C && IsValid(C)) C->DestroyComponent();
	}
	ViewModelComps.Reset();
	CsDestroyTree(ViewModelRoot);
	ViewModelRoot = nullptr;
	VMGun = nullptr;
	VMMuzzle = nullptr;
	VMGunMesh = nullptr;
	VMMuzzleFlash = nullptr;
	VMWeaponId.Reset();
}

// Barrel end (metres, forward) of each imported weapon model.
static float MuzzleDist(const FString& Id)
{
	if (Id == TEXT("usp")) return 0.42f;
	if (Id == TEXT("glock")) return 0.22f;
	if (Id == TEXT("deagle")) return 0.27f;
	if (Id == TEXT("mp9")) return 0.37f;
	if (Id == TEXT("ak47")) return 0.74f;
	if (Id == TEXT("m4")) return 0.78f;
	if (Id == TEXT("awp")) return 0.92f;
	return 0.55f;
}

void ACsGameMode::BuildPlayerViewModel()
{
	ClearViewModel();
	if (!Pawn.IsValid() || !Player) return;
	USceneComponent* Attach = Pawn->Camera ? (USceneComponent*)Pawn->Camera.Get() : (USceneComponent*)Pawn->GetRootComponent();
	if (!Attach) return;

	ViewModelRoot = NewObject<USceneComponent>(this);
	ViewModelRoot->SetMobility(EComponentMobility::Movable);
	ViewModelRoot->AttachToComponent(Attach, FAttachmentTransformRules::KeepRelativeTransform);
	ViewModelRoot->SetRelativeLocation(CamToUE(VMRestPos) + FVector(18.f, -2.f, -3.f));
	ViewModelRoot->SetRelativeRotation(CamRotToUE(VMRestRot));
	ViewModelRoot->SetRelativeScale3D(FVector(0.64f));
	ViewModelRoot->RegisterComponent();

	VMWeaponId = Player->Current;
	BuildGunModel(ViewModelRoot, VMWeaponId, true);

	// Muzzle flash sphere (unlit, hidden unless firing).
	VMMuzzleFlash = AddVMPart(ViewModelRoot, SphereMesh, FVector(0.f, 0.03f, -MuzzleDist(VMWeaponId)), FVector(0.16f, 0.16f, 0.16f), UnlitColor(FLinearColor(1.f, 0.78f, 0.42f), 1.f, false));
	if (VMMuzzleFlash)
	{
		VMMuzzleFlash->SetVisibility(false, true);
		VMMuzzleFlash->SetCastShadow(false);
	}
}

void ACsGameMode::RefreshViewModel()
{
	if (!Player) return;
	if (ViewModelRoot && VMWeaponId == Player->Current) return;
	BuildPlayerViewModel();
}

void ACsGameMode::UpdateViewModel(float Dt, float Horiz)
{
	if (!Player) return;
	if (!ViewModelRoot || VMWeaponId != Player->Current) BuildPlayerViewModel();
	if (!ViewModelRoot) return;
	FActor& A = *Player;
	const FString Id = A.Current;
	const FWeaponDef& D = WDef(Id);

	// Rest transforms per weapon (Godot camera space).
	FVector RestPos(0.23f, -0.23f, -0.40f), RestRot(0.f, 2.f, 0.f);
	if (Id == TEXT("knife")) { RestPos = FVector(0.30f, -0.18f, -0.52f); RestRot = FVector(84.f, 0.f, -18.f); }
	else if (Id == TEXT("usp") || Id == TEXT("glock")) { RestPos = FVector(0.22f, -0.21f, -0.44f); }
	else if (Id == TEXT("deagle")) { RestPos = FVector(0.24f, -0.23f, -0.46f); }
	else if (Id == TEXT("mp9")) { RestPos = FVector(0.24f, -0.24f, -0.44f); }
	else if (Id == TEXT("awp")) { RestPos = FVector(0.24f, -0.24f, -0.40f); }
	VMRestPos = RestPos; VMRestRot = RestRot;

	A.EquipT = FMath::Min(1.f, A.EquipT + Dt * 4.5f);
	A.Flash = FMath::Max(0.f, A.Flash - Dt);
	if (A.SwingT > 0.f) A.SwingT = FMath::Max(0.f, A.SwingT - Dt);
	if (A.AwpCycleT >= 0.f)
	{
		A.AwpCycleT += Dt;
		if (A.AwpCycleT >= 1.28f) A.AwpCycleT = -1.f;
	}
	A.Sway.X = FMath::Lerp(A.Sway.X, 0.f, FMath::Clamp(Dt * 7.f, 0.f, 1.f));
	A.Sway.Y = FMath::Lerp(A.Sway.Y, 0.f, FMath::Clamp(Dt * 7.f, 0.f, 1.f));

	FVector Pos = RestPos;
	FVector Rot = RestRot;
	const float BobK = A.BobK;
	const float BobX = FMath::Sin(A.WalkBob) * 0.012f * BobK;
	const float BobY = -FMath::Abs(FMath::Sin(A.WalkBob)) * 0.010f * BobK;
	Pos.X += BobX; Pos.Y += BobY;
	Rot.Z += FMath::Sin(A.WalkBob) * 1.6f * BobK;

	// Sway.
	Pos.X += A.Sway.X * 1.4f; Pos.Y += A.Sway.Y * 1.4f;
	Rot.Y += A.Sway.X * 55.f; Rot.X += A.Sway.Y * 55.f;

	// Equip raise.
	const float E = 1.f - A.EquipT;
	Pos.Y -= E * 0.26f;
	Rot.X -= E * 28.f;

	// Recoil kick.
	Pos.Z += A.RecoilKick * 0.022f;
	Rot.X -= A.RecoilKick * 2.6f;

	// Landing dip.
	Pos.Y -= A.LandDip * 0.35f;

	// Reload tilt.
	if (A.ReloadTimer > 0.f && D.Reload > 0.f)
	{
		const float RP = FMath::Clamp(1.f - A.ReloadTimer / D.Reload, 0.f, 1.f);
		const float K = FMath::Sin(FMath::Clamp(RP, 0.f, 1.f) * PI);
		Pos.Y -= K * 0.10f;
		Rot.X -= K * 22.f;
		Rot.Z += K * 10.f;
	}

	// Knife swing.
	if (Id == TEXT("knife") && A.SwingT > 0.f)
	{
		const float K = FMath::Sin((1.f - A.SwingT / 0.32f) * PI);
		Pos.Z -= K * 0.16f;
		Pos.X -= K * 0.08f;
		Rot.X -= K * 35.f;
		Rot.Y += K * 28.f;
	}

	// AWP bolt cycle.
	if (Id == TEXT("awp") && A.AwpCycleT >= 0.f)
	{
		const float T = A.AwpCycleT / 1.28f;
		const float K = FMath::Sin(FMath::Clamp(T, 0.f, 1.f) * PI);
		Pos.Y -= K * 0.06f;
		Pos.Z += K * 0.05f;
		Rot.X -= K * 10.f;
		Rot.Z += K * 14.f;
	}

	// Sprint/crouch tilt.
	Rot.Z += A.Roll * 300.f;

	ViewModelRoot->SetRelativeLocation(CamToUE(Pos) + FVector(18.f, -2.f, -3.f));
	ViewModelRoot->SetRelativeRotation(CamRotToUE(Rot));
	ViewModelRoot->SetRelativeScale3D(FVector(0.64f));

	if (VMMuzzleFlash)
	{
		const bool bFlash = A.Flash > 0.f && Id != TEXT("knife");
		if (VMMuzzleFlash->IsVisible() != bFlash) VMMuzzleFlash->SetVisibility(bFlash, true);
		if (bFlash)
		{
			const float S = FMath::FRandRange(0.13f, 0.22f);
			VMMuzzleFlash->SetRelativeScale3D(FVector(S, S, S));
		}
	}
}

// ============================================================================
// Bot visuals
// ============================================================================

void ACsGameMode::ClearActorVisual(FActor& A)
{
	for (USceneComponent* C : A.Parts)
	{
		if (C && IsValid(C)) C->DestroyComponent();
	}
	A.Parts.Reset();
	CsDestroyTree(A.VisualRoot);
	A.VisualRoot = nullptr; A.Upper = nullptr; A.LegL = nullptr; A.LegR = nullptr; A.GunHolder = nullptr; A.GunMesh = nullptr;
}

void ACsGameMode::BuildBotVisual(FActor& A)
{
	ClearActorVisual(A);
	const bool bCT = A.Team == 0;
	const FLinearColor Uniform = bCT ? FLinearColor(0.16f, 0.23f, 0.36f) : FLinearColor(0.50f, 0.39f, 0.25f);
	const FLinearColor Pants = bCT ? FLinearColor(0.12f, 0.16f, 0.24f) : FLinearColor(0.27f, 0.27f, 0.19f);
	const FLinearColor Vest = bCT ? FLinearColor(0.07f, 0.09f, 0.12f) : FLinearColor(0.23f, 0.17f, 0.10f);
	const FLinearColor Gear(0.035f, 0.04f, 0.05f), Skin(0.72f, 0.51f, 0.38f);
	const FLinearColor Accent = bCT ? FLinearColor(0.25f, 0.55f, 0.95f) : FLinearColor(0.90f, 0.42f, 0.12f);
	const FLinearColor Lens(0.08f, 0.16f, 0.22f);

	USceneComponent* VR = NewObject<USceneComponent>(this);
	VR->SetMobility(EComponentMobility::Movable);
	VR->AttachToComponent(ActorsRoot ? (USceneComponent*)ActorsRoot.Get() : (USceneComponent*)Root.Get(), FAttachmentTransformRules::KeepRelativeTransform);
	VR->SetRelativeLocation(ToUE(A.Pos));
	VR->SetRelativeRotation(FRotator(0.f, -FMath::RadiansToDegrees(A.Yaw), 0.f));
	VR->RegisterComponent();
	A.VisualRoot = VR;
	ActorVisualComps.Add(VR);

	auto Part = [this, &A](USceneComponent* Parent, UStaticMesh* Mesh, const FVector& Pos, const FVector& Size, const FLinearColor& Col, const FVector& RotDeg = FVector::ZeroVector) -> UStaticMeshComponent*
	{
		UStaticMeshComponent* C = AddMesh(Mesh, Pos, Size, ColorMat(Col), RotDeg, Parent);
		if (C) A.Parts.Add(C);
		return C;
	};
	auto Box = [this, &Part](USceneComponent* Parent, const FVector& Pos, const FVector& Size, const FLinearColor& Col, const FVector& RotDeg = FVector::ZeroVector)
	{
		Part(Parent, BevelCubeMesh ? BevelCubeMesh.Get() : CubeMesh.Get(), Pos, Size, Col, RotDeg);
	};
	auto Cyl = [this, &Part](USceneComponent* Parent, const FVector& Pos, float R, float H, const FLinearColor& Col)
	{
		Part(Parent, CylinderMesh, Pos, FVector(R * 2.f, H, R * 2.f), Col);
	};
	auto Sph = [this, &Part](USceneComponent* Parent, const FVector& Pos, float R, const FLinearColor& Col)
	{
		Part(Parent, SphereMesh, Pos, FVector(R * 2.f), Col);
	};

	// Legs (pivot at hip).
	for (int32 s = 0; s < 2; ++s)
	{
		const float Side = s == 0 ? -1.f : 1.f;
		USceneComponent* Leg = NewObject<USceneComponent>(this);
		Leg->SetMobility(EComponentMobility::Movable);
		Leg->AttachToComponent(VR, FAttachmentTransformRules::KeepRelativeTransform);
		Leg->SetRelativeLocation(ToUE(FVector(0.115f * Side, 0.94f, 0.f)));
		Leg->RegisterComponent();
		A.Parts.Add(Leg);
		Box(Leg, FVector(0, -0.23f, 0), FVector(0.19f, 0.46f, 0.21f), Pants);
		Box(Leg, FVector(0, -0.66f, 0.01f), FVector(0.155f, 0.42f, 0.175f), Pants);
		Box(Leg, FVector(0, -0.90f, -0.05f), FVector(0.17f, 0.12f, 0.30f), Gear);
		if (s == 0) A.LegL = Leg; else A.LegR = Leg;
	}
	// Pelvis + belt.
	Box(VR, FVector(0, 0.93f, 0), FVector(0.36f, 0.18f, 0.25f), Pants);
	Box(VR, FVector(0, 1.0f, 0), FVector(0.37f, 0.06f, 0.26f), Gear);

	// Upper body (pivot at y = 1.0).
	USceneComponent* Up = NewObject<USceneComponent>(this);
	Up->SetMobility(EComponentMobility::Movable);
	Up->AttachToComponent(VR, FAttachmentTransformRules::KeepRelativeTransform);
	Up->SetRelativeLocation(ToUE(FVector(0.f, 1.0f, 0.f)));
	Up->RegisterComponent();
	A.Parts.Add(Up);
	A.Upper = Up;

	Box(Up, FVector(0, 0.25f, 0), FVector(0.44f, 0.50f, 0.26f), Uniform);
	Box(Up, FVector(0, 0.25f, -0.01f), FVector(0.40f, 0.38f, 0.30f), Vest);
	for (int32 i = 0; i < 3; ++i)
		Box(Up, FVector((i - 1) * 0.103f, 0.14f, -0.165f), FVector(0.09f, 0.12f, 0.06f), Gear);
	Box(Up, FVector(0, 0.26f, 0.18f), FVector(0.28f, 0.32f, 0.12f), Gear);
	Box(Up, FVector(0, 0.36f, -0.17f), FVector(0.10f, 0.04f, 0.02f), Accent);
	for (int32 s = 0; s < 2; ++s)
	{
		const float Side = s == 0 ? -1.f : 1.f;
		Box(Up, FVector(0.24f * Side, 0.44f, 0), FVector(0.16f, 0.14f, 0.18f), Uniform);
		Box(Up, FVector(0.24f * Side, 0.28f, -0.10f), FVector(0.13f, 0.34f, 0.14f), Uniform, FVector(18.f, 0, 0));
		Box(Up, FVector(0.15f * Side, 0.22f, -0.27f), FVector(0.11f, 0.30f, 0.12f), Uniform, FVector(48.f, 0, 0));
		Box(Up, FVector(0.10f * Side, 0.27f, -0.40f), FVector(0.10f, 0.10f, 0.10f), Gear);
	}
	Box(Up, FVector(0, 0.55f, 0), FVector(0.11f, 0.13f, 0.11f), bCT ? Skin : Gear);
	Box(Up, FVector(0, 0.70f, 0), FVector(0.20f, 0.22f, 0.22f), bCT ? Skin : Gear);
	if (bCT)
	{
		Box(Up, FVector(0, 0.80f, 0.01f), FVector(0.24f, 0.12f, 0.26f), Vest);
		Box(Up, FVector(0, 0.70f, -0.115f), FVector(0.18f, 0.05f, 0.02f), Lens);
	}
	else
	{
		Box(Up, FVector(0, 0.78f, 0.005f), FVector(0.23f, 0.07f, 0.25f), Accent);
		Box(Up, FVector(0.04f, 0.70f, -0.115f), FVector(0.035f, 0.03f, 0.02f), Gear);
		Box(Up, FVector(-0.04f, 0.70f, -0.115f), FVector(0.035f, 0.03f, 0.02f), Gear);
	}
	// Gun holder.
	USceneComponent* GH = NewObject<USceneComponent>(this);
	GH->SetMobility(EComponentMobility::Movable);
	GH->AttachToComponent(Up, FAttachmentTransformRules::KeepRelativeTransform);
	const bool bRifle = !(A.Current == TEXT("usp") || A.Current == TEXT("glock") || A.Current == TEXT("deagle") || A.Current == TEXT("knife"));
	GH->SetRelativeLocation(ToUE(bRifle ? FVector(0.10f, 0.27f, -0.34f) : FVector(0.08f, 0.32f, -0.46f)));
	GH->RegisterComponent();
	A.Parts.Add(GH);
	A.GunHolder = GH;
	A.GunMesh = GH;
	RefreshBotGun(A);
}

void ACsGameMode::RefreshBotGun(FActor& A)
{
	if (!A.GunHolder) return;
	for (int32 i = A.Parts.Num() - 1; i >= 0; --i)
	{
		USceneComponent* C = A.Parts[i];
		if (C && C != A.GunHolder && C->GetAttachParent() == A.GunHolder)
		{
			if (IsValid(C)) C->DestroyComponent();
			A.Parts.RemoveAt(i);
		}
	}
	const bool bRifle = !(A.Current == TEXT("usp") || A.Current == TEXT("glock") || A.Current == TEXT("deagle") || A.Current == TEXT("knife"));
	A.GunHolder->SetRelativeLocation(ToUE(bRifle ? FVector(0.10f, 0.27f, -0.34f) : FVector(0.08f, 0.32f, -0.46f)));
	BuildGunModel(A.GunHolder, A.Current, false, &A.Parts);
}

void ACsGameMode::UpdateBotVisual(FActor& A, float Dt)
{
	if (!A.VisualRoot) return;
	const float YawDeg = FMath::RadiansToDegrees(A.Yaw);
	if (!A.bAlive)
	{
		// Death animation: sink, then topple sideways.
		const float T = FMath::Clamp(A.DeathT, 0.f, 0.62f);
		float Lift = 0.f;
		if (T < 0.2f) Lift = -0.28f * (T / 0.2f);
		else Lift = FMath::Lerp(-0.28f, 0.14f, FMath::Clamp((T - 0.2f) / 0.4f, 0.f, 1.f));
		const float Fall = 1.52f * FMath::Clamp((T - 0.2f) / 0.4f, 0.f, 1.f);
		A.VisualRoot->SetRelativeLocation(ToUE(A.Pos) + FVector(0.f, 0.f, Lift * 100.f));
		A.VisualRoot->SetRelativeRotation(FRotator(FMath::RadiansToDegrees(Fall) * A.DeathFallDir, -YawDeg, 0.f));
		if (A.LegL) A.LegL->SetRelativeRotation(FRotator(0.f, 0.f, FMath::RadiansToDegrees(0.25f * FMath::Clamp(T / 0.2f, 0.f, 1.f))));
		if (A.LegR) A.LegR->SetRelativeRotation(FRotator(0.f, 0.f, FMath::RadiansToDegrees(0.25f * FMath::Clamp(T / 0.2f, 0.f, 1.f))));
		return;
	}
	const float Speed = FVector2D(A.Vel.X, A.Vel.Z).Size();
	const float Ratio = FMath::Clamp(Speed / CsConst::MOVE_SPEED, 0.f, 1.f);
	float Bob = 0.f;
	if (Speed > 0.25f && A.bOnFloor)
	{
		A.WalkPhase += Dt * (6.f + Speed * 1.35f);
		const float Swing = FMath::Sin(A.WalkPhase) * 0.62f * Ratio;
		if (A.LegL) A.LegL->SetRelativeRotation(FRotator(0.f, 0.f, FMath::RadiansToDegrees(Swing)));
		if (A.LegR) A.LegR->SetRelativeRotation(FRotator(0.f, 0.f, -FMath::RadiansToDegrees(Swing)));
		Bob = FMath::Abs(FMath::Sin(A.WalkPhase)) * 0.028f * Ratio;
	}
	else
	{
		if (A.LegL) A.LegL->SetRelativeRotation(FMath::RInterpTo(A.LegL->GetRelativeRotation(), FRotator::ZeroRotator, Dt, 10.f));
		if (A.LegR) A.LegR->SetRelativeRotation(FMath::RInterpTo(A.LegR->GetRelativeRotation(), FRotator::ZeroRotator, Dt, 10.f));
	}
	A.AimPitch = FMath::Lerp(A.AimPitch, A.AimPitchTarget, FMath::Clamp(Dt * 10.f, 0.f, 1.f));
	if (A.Upper) A.Upper->SetRelativeRotation(FRotator(0.f, 0.f, FMath::RadiansToDegrees(A.AimPitch)));
	A.VisualRoot->SetRelativeLocation(ToUE(A.Pos) + FVector(0.f, 0.f, Bob * 100.f));
	A.VisualRoot->SetRelativeRotation(FRotator(0.f, -YawDeg, 0.f));
}

// ============================================================================
// Misc
// ============================================================================

void ACsGameMode::DestroyAllEffects()
{
	for (FEffect& E : Effects) if (E.Comp && IsValid(E.Comp)) E.Comp->DestroyComponent();
	Effects.Reset();
	for (FGrenade& G : Grenades) CsDestroyTree(G.Comp);
	Grenades.Reset();
	for (FSmoke& S : Smokes) CsDestroyTree(S.Comp);
	Smokes.Reset();
}

void ACsGameMode::MaybeAutoShot(float Dt)
{
	if (AutoPlay.IsEmpty() && ShotPath.IsEmpty()) return;
	if (!AutoPlay.IsEmpty() && !bAutoStarted && State == ECsState::Menu)
	{
		bAutoStarted = true;
		if (AutoPlay == TEXT("settings")) bSettingsVisible = true;
		else if (AutoPlay == TEXT("ct") || AutoPlay == TEXT("t") || AutoPlay == TEXT("play")) StartMatch(AutoPlay == TEXT("t") ? 1 : 0);
	}
	if (!ShotPath.IsEmpty())
	{
		if (ShotTime < 0.f) ShotTime = 0.f;
		ShotTime += Dt;
		if (ShotTime >= ShotDelay)
		{
			ShotTime = -1000.f;
			UE_LOG(LogTemp, Display, TEXT("CsAutoShot: requesting screenshot '%s'"), *ShotPath);
			FScreenshotRequest::RequestScreenshot(ShotPath, true, false);
			QuitTimer = 2.0f;
		}
	}
	if (QuitTimer > 0.f)
	{
		QuitTimer -= Dt;
		if (QuitTimer <= 0.f)
		{
			QuitTimer = -1.f;
			FPlatformMisc::RequestExit(false);
		}
	}
}
