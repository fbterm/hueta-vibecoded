#include "CsMapPreview.h"
#include "CsGameMode.h"
#include "Components/SceneComponent.h"
#include "Engine/World.h"

ACsMapPreview::ACsMapPreview()
{
	PrimaryActorTick.bCanEverTick = false;
	SetActorEnableCollision(false);
}

void ACsMapPreview::PostLoad()
{
	Super::PostLoad();
	// On map load GetWorld() can still be null; rebuild unconditionally (BeginPlay tears it down in game).
	RebuildPreview();
}

void ACsMapPreview::PostRegisterAllComponents()
{
	Super::PostRegisterAllComponents();
	if (!GetWorld() || !GetWorld()->IsGameWorld()) RebuildPreview();
}

void ACsMapPreview::OnConstruction(const FTransform& Transform)
{
	Super::OnConstruction(Transform);
	if (GetWorld() && GetWorld()->IsGameWorld())
	{
		TearDownPreview();
		return;
	}
	RebuildPreview();
}

#if WITH_EDITOR
void ACsMapPreview::PostEditChangeProperty(FPropertyChangedEvent& PropertyChangedEvent)
{
	Super::PostEditChangeProperty(PropertyChangedEvent);
	if (GetWorld() && !GetWorld()->IsGameWorld()) RebuildPreview();
}
#endif

void ACsMapPreview::BeginPlay()
{
	TearDownPreview();
	SetActorHiddenInGame(true);
}

void ACsMapPreview::TearDownPreview()
{
	if (Builder)
	{
		Builder->ClearMap();
		CsDestroyTree(Builder->Root);
		Builder->Root = nullptr;
		Builder = nullptr;
	}
	if (PreviewRoot && IsValid(PreviewRoot))
	{
		PreviewRoot->DestroyComponent();
		PreviewRoot = nullptr;
	}
	SetRootComponent(nullptr);
}

void ACsMapPreview::RebuildPreview()
{
	TearDownPreview();

	PreviewRoot = NewObject<USceneComponent>(this, TEXT("CsPreviewRoot"), RF_Transient);
	PreviewRoot->SetMobility(EComponentMobility::Movable);
	PreviewRoot->RegisterComponent();
	SetRootComponent(PreviewRoot);

	Builder = NewObject<ACsGameMode>(this, TEXT("CsMapBuilder"), RF_Transient);
	Builder->Root = NewObject<USceneComponent>(Builder, TEXT("CsRoot"), RF_Transient);
	Builder->Root->SetMobility(EComponentMobility::Movable);
	Builder->Root->AttachToComponent(PreviewRoot, FAttachmentTransformRules::KeepRelativeTransform);
	Builder->Root->RegisterComponent();

	Builder->InitRenderAssets();
	Builder->BuildMap(FMath::Clamp(PreviewVariant, 0, 2));
}
