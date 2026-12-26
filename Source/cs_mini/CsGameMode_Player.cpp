#include "CsGameMode.h"
#include "CsPawn.h"
#include "CsPlayerController.h"
#include "CsHud.h"
#include "Camera/CameraComponent.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Components/SceneComponent.h"

static const float kJumpVelocity = 7.2f;
static const float kJumpBufferTime = 0.12f;
static const float kCoyoteTime = 0.11f;
static const float kKnifeSwingTime = 0.32f;
static const float kAwpCycleTime = 1.28f;

static void GatherSpectateTargets(const TArray<FActor*>& Actors, const FActor* Player, TArray<FActor*>& Out)
{
	Out.Reset();
	for (FActor* A : Actors)
	{
		if (A && A != Player && A->bAlive) Out.Add(A);
	}
}

void ACsGameMode::TickPlayer(FActor& A, float Dt)
{
	if (!A.bAlive)
	{
		A.ActionProgress = 0.f; A.ActionLabel = TEXT("");
		A.bWantFire = false; A.FireBuffer = 0.f; A.bShotThisPress = false;
		return;
	}
	if (bPaused || !(State == ECsState::Buy || State == ECsState::Live))
	{
		A.bWantFire = false; A.FireBuffer = 0.f; A.bShotThisPress = false;
		A.ActionProgress = FMath::Max(0.f, A.ActionProgress - Dt * 3.f);
		if (A.ActionProgress <= 0.f) A.ActionLabel = TEXT("");
		return;
	}

	const bool bFrozen = (State == ECsState::Buy);
	const bool bLookCaptured = IsCaptured() && !bBuyOpen;
	bool bFiringHeld = bLookCaptured && Input.bFire;

	// Recoil settles back toward the player's true aim.
	const FWeaponDef& D0 = WDef(A.Current);
	const bool bSpraying = bFiringHeld && D0.bAuto && GetAmmo(A).Mag > 0;
	const float Recover = bSpraying ? 3.8f : 8.0f;
	A.RecoilPitch = FMath::Lerp(A.RecoilPitch, 0.f, FMath::Clamp(Dt * Recover, 0.f, 1.f));
	A.RecoilYaw = FMath::Lerp(A.RecoilYaw, 0.f, FMath::Clamp(Dt * Recover, 0.f, 1.f));

	// Movement (frozen during buy time).
	float IX = (Input.bD ? 1.f : 0.f) - (Input.bA ? 1.f : 0.f);
	float IY = (Input.bS ? 1.f : 0.f) - (Input.bW ? 1.f : 0.f);
	if (!bLookCaptured) { IX = 0.f; IY = 0.f; }
	const float InLen = FMath::Sqrt(IX * IX + IY * IY);
	if (InLen > 1.f) { IX /= InLen; IY /= InLen; }
	const bool bWalking = Input.bShift && bLookCaptured;
	const bool bCrouching = (Input.bCtrl && bLookCaptured) || A.bWantCrouch;
	float Speed = (bWalking || bCrouching) ? CsConst::WALK_SPEED : CsConst::MOVE_SPEED;
	if (bCrouching) Speed = A.bOnFloor ? 2.7f : CsConst::MOVE_SPEED; // crouch-jump keeps momentum
	Speed *= (A.Current == TEXT("knife")) ? 1.1f : (A.Current == TEXT("deagle")) ? 0.96f : (A.Current == TEXT("ak47")) ? 0.93f : (A.Current == TEXT("m4")) ? 0.95f : (A.Current == TEXT("awp")) ? 0.85f : 1.0f;
	if (A.bScoped && D0.bScope) Speed *= 0.6f;

	const float SY = FMath::Sin(A.Yaw), CY = FMath::Cos(A.Yaw);
	const FVector Forward(-SY, 0.f, -CY);
	const FVector Right(CY, 0.f, -SY);
	FVector Wish = (Forward * (-IY) + Right * IX) * Speed;
	if (bFrozen) Wish = FVector::ZeroVector;
	float Accel = A.bOnFloor ? 14.f : 4.2f;
	if (InLen < 0.001f) Accel = A.bOnFloor ? 16.f : 1.0f;
	A.Vel.X = FMath::Lerp(A.Vel.X, Wish.X, FMath::Clamp(Dt * Accel, 0.f, 1.f));
	A.Vel.Z = FMath::Lerp(A.Vel.Z, Wish.Z, FMath::Clamp(Dt * Accel, 0.f, 1.f));

	// Forgiving jump: input buffer + coyote time.
	const bool bJumpDown = (Input.bSpace || bSimJumpPressed) && bLookCaptured;
	if (!bLookCaptured)
	{
		bJumpHeldPrev = false; A.JumpBuffer = 0.f; A.Coyote = 0.f;
	}
	else
	{
		if (bJumpDown && !bJumpHeldPrev) A.JumpBuffer = kJumpBufferTime;
		bJumpHeldPrev = bJumpDown;
		A.JumpBuffer = FMath::Max(0.f, A.JumpBuffer - Dt);
		if (A.bOnFloor) A.Coyote = kCoyoteTime;
		else A.Coyote = FMath::Max(0.f, A.Coyote - Dt);
		if (A.JumpBuffer > 0.f && (A.bOnFloor || A.Coyote > 0.f))
		{
			A.Vel.Y = kJumpVelocity;
			A.JumpBuffer = 0.f; A.Coyote = 0.f; bJumpHeldPrev = true;
		}
	}

	const float FallSpeed = -A.Vel.Y;
	const bool bWasFloor = A.bOnFloor;
	const float StepUp = (!bWasFloor && bCrouching) ? 0.70f : 0.35f; // crouch-jump tucks the legs
	const float PrevY = A.Pos.Y;
	MoveActor(A, Dt, StepUp);
	// Don't snap the camera when climbing onto a ledge.
	if (!bWasFloor && A.bOnFloor && A.Pos.Y > PrevY) A.Eye -= A.Pos.Y - PrevY;
	if (!bWasFloor && A.bOnFloor && FallSpeed > 4.f)
	{
		A.LandDip = FMath::Min(FallSpeed * 0.016f, 0.16f);
		Sfx(TEXT("footstep"), 0.5f);
	}

	const float Horiz = FVector2D(A.Vel.X, A.Vel.Z).Size();
	const float TargetEye = bCrouching ? 1.12f : CsConst::EYE_H;
	A.Eye = FMath::Lerp(A.Eye, TargetEye, FMath::Clamp(Dt * 12.f, 0.f, 1.f));
	A.LandDip = FMath::Lerp(A.LandDip, 0.f, FMath::Clamp(Dt * 9.f, 0.f, 1.f));
	const float BobTarget = (A.bOnFloor && !A.bScoped) ? FMath::Clamp(Horiz / CsConst::MOVE_SPEED, 0.f, 1.f) : 0.f;
	A.BobK = FMath::Lerp(A.BobK, BobTarget, FMath::Clamp(Dt * 8.f, 0.f, 1.f));
	A.Roll = FMath::Lerp(A.Roll, (bFrozen || A.bScoped) ? 0.f : -IX * 0.012f, FMath::Clamp(Dt * 8.f, 0.f, 1.f));

	if (!bFrozen && A.bOnFloor && Horiz > 0.5f)
	{
		A.WalkBob += Dt * (bWalking ? 7.f : 11.f);
		if (A.WalkBob > 2.f * PI) A.WalkBob -= 2.f * PI;
		StepPhase += Dt * (bWalking ? 7.f : 11.f);
		if (StepPhase >= PI)
		{
			StepPhase -= PI;
			Sfx(TEXT("footstep"), (bWalking || bCrouching) ? 0.14f : 0.26f);
		}
	}
	else
	{
		StepPhase = FMath::Min(StepPhase, PI * 0.5f);
	}

	const FWeaponDef& D = WDef(A.Current);
	// Shooting.
	if (bFrozen || bBuyOpen || !bLookCaptured)
	{
		A.FireBuffer = bFrozen || bBuyOpen ? 0.f : A.FireBuffer;
		if (bFrozen || bBuyOpen) A.bShotThisPress = false;
		bFiringHeld = false;
	}
	const bool bWantsShot = (bFiringHeld && (D.bAuto || !A.bShotThisPress)) || A.FireBuffer > 0.f;
	A.FireBuffer = FMath::Max(0.f, A.FireBuffer - Dt);
	if (bWantsShot && !bFrozen && !bBuyOpen)
	{
		const FVector Origin = A.Pos + FVector(0.f, A.Eye - A.LandDip + FMath::Abs(FMath::Sin(Player->WalkBob)) * 0.028f * Player->BobK, 0.f);
		if (TryShoot(A, Origin, AimDir(A), Horiz > 1.2f, bCrouching))
		{
			A.bShotThisPress = true;
			A.FireBuffer = 0.f;
			if (D.Name == TEXT("Knife"))
			{
				A.Flash = 0.f;
				A.SwingT = kKnifeSwingTime;
			}
			else
			{
				A.Flash = 0.05f;
				if (A.Current == TEXT("awp")) { A.AwpCycleT = 0.f; A.bScoped = false; }
				const float RC = D.Recoil;
				A.RecoilKick += RC * 0.4f;
				A.RecoilPitch += RC * 0.0105f + FMath::FRandRange(0.0015f, 0.004f) * (0.5f + RC);
				A.RecoilYaw += FMath::FRandRange(-1.f, 1.f) * RC * 0.0055f;
				CamShake = 0.03f;
			}
		}
	}
	if (!bFiringHeld) A.bShotThisPress = false;

	// Auto-reload when empty.
	FAmmo Am = GetAmmo(A);
	if (D.Name != TEXT("Knife") && Am.Mag <= 0 && A.ReloadTimer <= 0.f && Am.Reserve > 0) StartReload(A);

	// Plant / defuse (hold E).
	PlayerUpdateAction(A, Dt);

	// Viewmodel animation.
	UpdateViewModel(Dt, Horiz);
}

// ============================================================================
// Camera
// ============================================================================

void ACsGameMode::UpdateCamera(float Dt)
{
	if (!Pawn.IsValid())
	{
		if (UWorld* W = GetWorld())
		{
			if (APlayerController* RawPC = W->GetFirstPlayerController())
			{
				PC = Cast<ACsPlayerController>(RawPC);
				if (RawPC->GetPawn()) Pawn = Cast<ACsPawn>(RawPC->GetPawn());
			}
		}
	}
	ACsPawn* P = Pawn.Get();
	if (!P || !P->Camera) return;
	UCameraComponent* Cam = P->Camera;

	bool bShowVM = false;
	if (State == ECsState::Menu)
	{
		UpdateMenuCamera(Dt);
	}
	else if (Player)
	{
		FVector EyeG;
		float UseYaw = 0.f, UsePitch = 0.f, Roll = 0.f;
		float TargetFov = 78.f;
		if (Spectated && Spectated->bAlive)
		{
			EyeG = Spectated->Pos + FVector(0.f, CsConst::EYE_H, 0.f);
			UseYaw = Spectated->Yaw;
			UsePitch = Spectated->AimPitch * 0.6f;
			TargetFov = 78.f;
			if (SpectateZoomT >= 0.f)
			{
				SpectateZoomT += Dt;
				const float T = SpectateZoomT;
				if (T < 0.42f) TargetFov = FMath::Lerp(78.f, 48.f, FMath::Clamp(T / 0.42f, 0.f, 1.f));
				else if (T < 1.47f) TargetFov = 48.f;
				else if (T < 2.12f) TargetFov = FMath::Lerp(48.f, 78.f, FMath::Clamp((T - 1.47f) / 0.65f, 0.f, 1.f));
				else SpectateZoomT = -1.f;
			}
			Cam->SetFieldOfView(TargetFov);
		}
		else
		{
			const float BobY = FMath::Abs(FMath::Sin(Player->WalkBob)) * 0.028f * Player->BobK;
			EyeG = Player->Pos + FVector(0.f, Player->Eye - Player->LandDip + BobY, 0.f);
			UseYaw = Player->Yaw + Player->RecoilYaw;
			UsePitch = Player->Pitch + Player->RecoilPitch;
			Roll = Player->Roll;
			if (Player->bScoped && WDef(Player->Current).bScope) TargetFov = 24.f;
			else TargetFov = 78.f;
			const float Cur = Cam->FieldOfView;
			Cam->SetFieldOfView(FMath::Lerp(Cur, TargetFov, FMath::Clamp(Dt * 16.f, 0.f, 1.f)));
			const bool bScope = Player->bScoped && WDef(Player->Current).bScope;
			bShowVM = Player->bAlive && !Spectated && (State == ECsState::Buy || State == ECsState::Live) && !bScope && Player->EquipT > 0.02f;
		}
		if (Spectated && Spectated->bAlive)
		{
			bShowVM = false;
		}
		const FRotator Rot(FMath::RadiansToDegrees(UsePitch), -FMath::RadiansToDegrees(UseYaw) - 90.f, -FMath::RadiansToDegrees(Roll));
		P->SetActorLocationAndRotation(ToUE(EyeG), Rot, false, nullptr, ETeleportType::TeleportPhysics);
		// PlayerCameraManager uses the possessed controller's ControlRotation, not the pawn actor rotation.
		if (PC.IsValid()) PC->SetControlRotation(Rot);
	}
	if (ViewModelRoot)
	{
		const bool bCur = ViewModelRoot->IsVisible();
		if (bCur != bShowVM) ViewModelRoot->SetVisibility(bShowVM, true);
	}
}

void ACsGameMode::UpdateMenuCamera(float Dt)
{
	MenuAngle += Dt * 0.04f;
	const float Radius = 49.f;
	const FVector PosG(FMath::Cos(MenuAngle) * Radius, 27.f, FMath::Sin(MenuAngle) * Radius);
	const FVector TargetG(0.f, 1.f, -1.f);
	ACsPawn* P = Pawn.Get();
	if (!P) return;
	const FVector PosUE = ToUE(PosG);
	const FVector Dir = (ToUE(TargetG) - PosUE).GetSafeNormal();
	P->SetActorLocationAndRotation(PosUE, Dir.Rotation(), false, nullptr, ETeleportType::TeleportPhysics);
	if (PC.IsValid()) PC->SetControlRotation(Dir.Rotation());
	if (P->Camera)
	{
		P->Camera->SetFieldOfView(52.f);
	}
}

// ============================================================================
// Spectating
// ============================================================================

void ACsGameMode::StartSpectate(FActor* Killer)
{
	TArray<FActor*> Targets;
	GatherSpectateTargets(Actors, Player, Targets);
	if (Targets.Num() == 0) return;
	if (Killer && Killer->bAlive && Targets.Contains(Killer))
	{
		DeathKiller = Killer;
		SetSpectateTarget(Killer, true);
		return;
	}
	FActor* Teammate = nullptr;
	for (FActor* A : Targets)
	{
		if (A->Team == (Player ? Player->Team : 0)) { Teammate = A; break; }
	}
	SetSpectateTarget(Teammate ? Teammate : Targets[0], false);
}

void ACsGameMode::SetSpectateTarget(FActor* Target, bool bZoomKiller)
{
	if (!Target || !Target->bAlive) return;
	ClearSpectate();
	Spectated = Target;
	TArray<FActor*> Targets;
	GatherSpectateTargets(Actors, Player, Targets);
	SpectateIndex = Targets.Find(Target);
	if (Target->VisualRoot) Target->VisualRoot->SetVisibility(false, true);
	SpectateZoomT = bZoomKiller ? 0.f : -1.f;
	if (Player && ViewModelRoot) ViewModelRoot->SetVisibility(false, true);
}

void ACsGameMode::CycleSpectate(int32 Dir)
{
	if (!Player || Player->bAlive) return;
	TArray<FActor*> Targets;
	GatherSpectateTargets(Actors, Player, Targets);
	if (Targets.Num() == 0) return;
	int32 Idx = Targets.Find(Spectated);
	if (Idx == INDEX_NONE) Idx = Dir > 0 ? 0 : Targets.Num() - 1;
	else Idx = ((Idx + Dir) % Targets.Num() + Targets.Num()) % Targets.Num();
	SetSpectateTarget(Targets[Idx], false);
}
