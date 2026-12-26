#pragma once

#include "CoreMinimal.h"
#include "GameFramework/PlayerController.h"
#include "CsPlayerController.generated.h"

class ACsGameMode;

UCLASS()
class CS_MINI_API ACsPlayerController : public APlayerController
{
	GENERATED_BODY()

public:
	ACsPlayerController();
	virtual void BeginPlay() override;
	virtual void PlayerTick(float DeltaTime) override;

	ACsGameMode* GetCsGameMode() const;
};
