#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Pawn.h"
#include "CsPawn.generated.h"

class UCameraComponent;

UCLASS()
class CS_MINI_API ACsPawn : public APawn
{
	GENERATED_BODY()

public:
	ACsPawn();

	UPROPERTY() TObjectPtr<USceneComponent> RootScene;
	UPROPERTY() TObjectPtr<UCameraComponent> Camera;
};
