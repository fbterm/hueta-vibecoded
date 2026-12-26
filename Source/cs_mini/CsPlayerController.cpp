#include "CsPlayerController.h"
#include "CsGameMode.h"
#include "CsPawn.h"
#include "Engine/World.h"
#include "GameFramework/PlayerInput.h"
#include "InputCoreTypes.h"

ACsPlayerController::ACsPlayerController()
{
	PrimaryActorTick.bCanEverTick = true;
	bShowMouseCursor = false;
	bEnableClickEvents = false;
	bEnableMouseOverEvents = false;
	bAutoManageActiveCameraTarget = false;
}

void ACsPlayerController::BeginPlay()
{
	Super::BeginPlay();
	if (PlayerCameraManager)
	{
		PlayerCameraManager->bGameCameraCutThisFrame = true;
	}
}

ACsGameMode* ACsPlayerController::GetCsGameMode() const
{
	return GetWorld() ? Cast<ACsGameMode>(GetWorld()->GetAuthGameMode()) : nullptr;
}

void ACsPlayerController::PlayerTick(float DeltaTime)
{
	Super::PlayerTick(DeltaTime);
	ACsGameMode* GM = GetCsGameMode();
	if (!GM) return;

	GM->PC = this;
	GM->Pawn = Cast<ACsPawn>(GetPawn());

	// Mouse look deltas (captured mode only; GM decides).
	float DX = 0.f, DY = 0.f;
	GetInputMouseDelta(DX, DY);
	GM->AddMouseLook(DX, DY);

	// Continuous movement keys.
	FInputState& I = GM->Input;
	I.bW = IsInputKeyDown(EKeys::W) || IsInputKeyDown(EKeys::Up);
	I.bA = IsInputKeyDown(EKeys::A) || IsInputKeyDown(EKeys::Left);
	I.bS = IsInputKeyDown(EKeys::S) || IsInputKeyDown(EKeys::Down);
	I.bD = IsInputKeyDown(EKeys::D) || IsInputKeyDown(EKeys::Right);
	I.bShift = IsInputKeyDown(EKeys::LeftShift) || IsInputKeyDown(EKeys::RightShift);
	I.bCtrl = IsInputKeyDown(EKeys::LeftControl) || IsInputKeyDown(EKeys::RightControl);
	I.bE = IsInputKeyDown(EKeys::E);
	I.bFire = IsInputKeyDown(EKeys::LeftMouseButton);

	static const FKey EdgeKeys[] = {
		EKeys::Escape, EKeys::Tab, EKeys::B, EKeys::R, EKeys::One, EKeys::Two, EKeys::Three, EKeys::Four, EKeys::Five,
		EKeys::Q, EKeys::F, EKeys::G, EKeys::SpaceBar, EKeys::LeftMouseButton, EKeys::RightMouseButton,
		EKeys::MouseScrollUp, EKeys::MouseScrollDown, EKeys::A, EKeys::D, EKeys::Left, EKeys::Right,
		EKeys::Zero, EKeys::Six, EKeys::Seven, EKeys::Eight, EKeys::Nine
	};
	for (const FKey& K : EdgeKeys)
	{
		if (WasInputKeyJustPressed(K)) GM->OnKeyDown(K);
		if (WasInputKeyJustReleased(K)) GM->OnKeyUp(K);
	}

	// Cursor clicks while the HUD has the mouse (menus, buy, pause, settings...).
	if (!GM->IsCaptured() && WasInputKeyJustPressed(EKeys::LeftMouseButton))
	{
		float MX = 0.f, MY = 0.f;
		int32 VX = 0, VY = 0;
		GetViewportSize(VX, VY);
		if (GetMousePosition(MX, MY) && VX > 0 && VY > 0)
		{
			float K = FMath::Min((float)VX / 1600.f, (float)VY / 900.f);
			float OffX = ((float)VX - 1600.f * K) * 0.5f;
			float OffY = ((float)VY - 900.f * K) * 0.5f;
			GM->HandleHudClick(FVector2D((MX - OffX) / K, (MY - OffY) / K));
		}
	}
}
