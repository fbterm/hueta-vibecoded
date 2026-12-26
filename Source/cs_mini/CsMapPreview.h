#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "CsMapPreview.generated.h"

class ACsGameMode;

/** Editor-only preview of the procedurally generated CS map.
 *  Reuses ACsGameMode::BuildMap to populate the level viewport with the real
 *  game geometry; during play it cleans itself up so the live GameMode owns the world. */
UCLASS(NotBlueprintable)
class CS_MINI_API ACsMapPreview : public AActor
{
	GENERATED_BODY()

public:
	ACsMapPreview();

	UPROPERTY(EditAnywhere, Category = "CS Preview", meta = (ClampMin = "0", ClampMax = "2"))
	int32 PreviewVariant = 0;

	virtual void PostLoad() override;
	virtual void PostRegisterAllComponents() override;
	virtual void OnConstruction(const FTransform& Transform) override;
#if WITH_EDITOR
	virtual void PostEditChangeProperty(FPropertyChangedEvent& ChangedProperty) override;
#endif
	virtual void BeginPlay() override;

private:
	UPROPERTY(Transient) TObjectPtr<ACsGameMode> Builder;
	UPROPERTY(Transient) TObjectPtr<USceneComponent> PreviewRoot;

	void RebuildPreview();
	void TearDownPreview();
};
