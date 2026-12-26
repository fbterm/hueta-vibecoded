#include "CsPawn.h"
#include "Camera/CameraComponent.h"
#include "Components/SceneComponent.h"

ACsPawn::ACsPawn()
{
	PrimaryActorTick.bCanEverTick = false;
	RootScene = CreateDefaultSubobject<USceneComponent>(TEXT("Root"));
	SetRootComponent(RootScene);
	Camera = CreateDefaultSubobject<UCameraComponent>(TEXT("Camera"));
	Camera->SetupAttachment(RootScene);
	Camera->bUsePawnControlRotation = false;
	Camera->bConstrainAspectRatio = false;
	Camera->SetFieldOfView(78.f);
	Camera->PostProcessSettings.bOverride_VignetteIntensity = true;
	Camera->PostProcessSettings.VignetteIntensity = 0.32f;
	Camera->PostProcessSettings.bOverride_MotionBlurAmount = true;
	Camera->PostProcessSettings.MotionBlurAmount = 0.f;
	AutoPossessPlayer = EAutoReceiveInput::Disabled;
}
