#include "CsGameMode.h"
#include "CsPlayerController.h"
#include "CsPawn.h"
#include "CsHud.h"
#include "Engine/World.h"
#include "Engine/Engine.h"
#include "Engine/StaticMesh.h"
#include "Components/StaticMeshComponent.h"
#include "Components/SceneComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Camera/CameraComponent.h"
#include "Components/PointLightComponent.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/KismetSystemLibrary.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Misc/App.h"
#include "UnrealClient.h"
#include "HAL/PlatformMisc.h"
#include "InputCoreTypes.h"

static const TCHAR* kCtNames[4] = { TEXT("Sgt. Ping"), TEXT("Officer Clutch"), TEXT("Agent 404"), TEXT("Capt. Respawn") };
static const TCHAR* kTNames[4] = { TEXT("Mr. Lag"), TEXT("Bomb Brian"), TEXT("Spray'n'Pray"), TEXT("NoScope Ned") };

static bool IsWeaponId(const FString& Id)
{
	for (const FString& W : AllWeaponIds()) if (W == Id) return true;
	return false;
}

static float WeaponMoveSpeed(const FString& Id)
{
	if (Id == TEXT("knife")) return 1.1f;
	if (Id == TEXT("deagle")) return 0.96f;
	if (Id == TEXT("ak47")) return 0.93f;
	if (Id == TEXT("m4")) return 0.95f;
	if (Id == TEXT("awp")) return 0.85f;
	return 1.0f;
}

// ============================================================================
// Match flow
// ============================================================================

void ACsGameMode::StartMatch(int32 PlayerTeam)
{
	ScoreCT = 0; ScoreT = 0; RoundNo = 1; MatchWinner = -1;
	bFreshMatch = true; DeathKiller = nullptr; BotCarry.Reset();
	bPaused = false; bBuyOpen = false; bBuyVisible = false; bPauseVisible = false; bSettingsVisible = false;
	bStartVisible = false; bDeathVisible = false; bEndVisible = false; DamageDirs.Reset(); Killfeed.Reset(); BannerTimer = 0.f;
	ClearActors();
	BuildMap(MapRotation);
	MapRotation = (MapRotation + 1) % 3;
	if (!Player)
	{
		Player = new FActor();
		Player->bPlayer = true;
		Player->DisplayName = TEXT("You");
	}
	Player->Team = PlayerTeam;
	Player->Money = 800;
	Player->Kills = 0;
	Player->Deaths = 0;
	ApplyInputMode();
	StartRound();
}

void ACsGameMode::RestartMatch()
{
	int32 T = Player ? Player->Team : 0;
	ClearActors();
	if (Player)
	{
		delete Player;
		Player = nullptr;
	}
	StartMatch(T);
}

void ACsGameMode::GoToMenu()
{
	State = ECsState::Menu;
	bPaused = false; bBuyOpen = false; bBuyVisible = false; bPauseVisible = false; bSettingsVisible = false;
	bDeathVisible = false; bEndVisible = false; bStartVisible = true;
	ClearActors();
	bBombPlanted = false; bBombDropped = false; BombCarrier = nullptr;
	UpdateBombVisual();
	ApplyInputMode();
}

void ACsGameMode::TogglePause()
{
	if (State == ECsState::Menu || State == ECsState::End) return;
	bPaused = !bPaused;
	bPauseVisible = bPaused;
	if (!bPaused) bSettingsVisible = false;
	ApplyInputMode();
}

void ACsGameMode::ClearSpectate()
{
	if (Spectated)
	{
		if (Spectated->VisualRoot) Spectated->VisualRoot->SetVisibility(true, true);
		if (Spectated->GunMesh) Spectated->GunMesh->SetVisibility(Spectated->bAlive, true);
	}
	Spectated = nullptr;
	SpectateIndex = -1;
	SpectateZoomT = -1.f;
}

void ACsGameMode::ClearActors()
{
	ClearSpectate();
	for (FActor* A : Actors)
	{
		if (!A || A == Player) continue;
		ClearActorVisual(*A);
		delete A;
	}
	Actors.Reset();
	for (FEffect& E : Effects) CsDestroyTree(E.Comp);
	Effects.Reset();
	for (FGrenade& G : Grenades) CsDestroyTree(G.Comp);
	Grenades.Reset();
	for (FSmoke& S : Smokes) CsDestroyTree(S.Comp);
	Smokes.Reset();
	for (USceneComponent* C : ActorVisualComps) CsDestroyTree(C);
	ActorVisualComps.Reset();
	FlashAlpha = 0.f;
}

void ACsGameMode::ResetInventory(FActor& A)
{
	A.Primary = TEXT("");
	A.Secondary = A.Team == 0 ? TEXT("usp") : TEXT("glock");
	A.Current = TEXT("knife");
	A.LastWeapon = TEXT("");
	A.Ammo.Reset();
	for (const FString& W : AllWeaponIds())
	{
		const FWeaponDef& D = WDef(W);
		FAmmo Am; Am.Mag = D.Mag; Am.Reserve = D.Reserve;
		A.Ammo.Add(W, Am);
	}
	A.Grenades = 0;
	A.Flashes = 1; A.Smokes = 1;
}

void ACsGameMode::ResetForRound(FActor& A, const FVector& Pos, int32 NewTeam, bool bKeepLoadout)
{
	A.DamageDealtToPlayer = 0;
	A.Flashes = 1; A.Smokes = 1;
	A.BlindTimer = 0.f; A.RoundKills = 0;
	if (NewTeam >= 0) A.Team = NewTeam;
	A.Health = 100;
	if (!bKeepLoadout)
	{
		A.Armor = 0; A.bHelmet = false; A.Grenades = 0;
		ResetInventory(A);
	}
	A.bAlive = true;
	A.FireTimer = 0.f; A.ReloadTimer = 0.f; A.RecoilKick = 0.f; A.Bloom = 0.f; A.bScoped = false;
	A.LastAttacker = nullptr; A.LastDamageFrom = FVector::ZeroVector;
	A.Vel = FVector::ZeroVector;
	A.Pos = Pos + FVector(0.f, 0.06f, 0.f);
	A.Pitch = 0.f;
	A.bOnFloor = true;
	A.DeathT = -1.f; A.bDropped = false; A.Target = nullptr; A.Path.Reset(); A.PathIdx = 0;
	A.ActionTimer = 0.f; A.StuckTimer = 0.f; A.StrafeTimer = 0.f; A.StrafeDir = 1.f;
	A.React = 0.f; A.Track = 0.f; A.Seen = nullptr; A.Unseen = 0.f; A.Alert = 0.f;
	A.AlertPos = FVector::ZeroVector; A.UtilCooldown = 3.f;
	A.AimPitch = 0.f; A.AimPitchTarget = 0.f; A.WalkPhase = 0.f;
	A.DeathFallDir = 1.f; A.DeathKnee = 0.6f;
	if (A.VisualRoot)
	{
		A.VisualRoot->SetVisibility(true, true);
		A.VisualRoot->SetRelativeLocation(ToUE(A.Pos));
		A.VisualRoot->SetRelativeRotation(FRotator(0.f, -FMath::RadiansToDegrees(A.Yaw), 0.f));
	}
	if (A.GunMesh) A.GunMesh->SetVisibility(true, true);
	if (bKeepLoadout)
	{
		A.LastWeapon = TEXT("");
		if (!IsWeaponId(A.Current)) A.Current = A.Secondary;
		if (!A.bPlayer) RefreshBotGun(A);
	}
	else
	{
		Equip(A, A.Secondary);
	}
	if (A.Money < 800) A.Money = 800;
}

void ACsGameMode::BuyLoadout(FActor& B)
{
	B.Money = FMath::Min(B.Money + FMath::RandRange(0, 400), 16000);
	TArray<FString> Choices;
	if (B.Team == 0) Choices = { TEXT("m4"), TEXT("ak47"), TEXT("mp9"), TEXT("deagle"), TEXT("usp") };
	else Choices = { TEXT("ak47"), TEXT("m4"), TEXT("mp9"), TEXT("deagle"), TEXT("glock") };
	for (const FString& W : Choices)
	{
		if (B.Money >= WDef(W).Price + 300)
		{
			Buy(B, W);
			break;
		}
	}
	if (B.Money >= 1650 && FMath::FRand() < 0.75f)
	{
		Buy(B, TEXT("kevlar"));
		if (B.Money >= 1000 && FMath::FRand() < 0.6f) Buy(B, TEXT("helmet"));
	}
	else if (FMath::FRand() < 0.35f)
	{
		Buy(B, TEXT("kevlar"));
	}
	if (B.Money >= 300 && FMath::FRand() < 0.4f) Buy(B, TEXT("grenade"));
	Equip(B, B.Primary != TEXT("") ? B.Primary : B.Secondary);
}

void ACsGameMode::SetupRoundBot(FActor& B, const FVector& Pos, int32 Team)
{
	if (FBotCarry* C = BotCarry.Find(B.DisplayName))
	{
		B.Money = C->Money;
		B.Primary = C->Primary;
		B.Secondary = C->Secondary;
		B.Current = C->Current;
		B.Ammo = C->Ammo;
		B.Grenades = C->Grenades;
		B.Armor = C->Armor;
		B.bHelmet = C->bHelmet;
		ResetForRound(B, Pos, Team, true);
		RefreshBotGun(B);
	}
	else
	{
		ResetForRound(B, Pos, Team, false);
		BuyLoadout(B);
	}
}

void ACsGameMode::StartRound()
{
	// Snapshot surviving bots before old actors are freed.
	for (FActor* A : Actors)
	{
		if (!A || A == Player) continue;
		if (A->bAlive)
		{
			FBotCarry C;
			C.Primary = A->Primary; C.Secondary = A->Secondary; C.Current = A->Current;
			C.Ammo = A->Ammo; C.Grenades = A->Grenades; C.Armor = A->Armor; C.bHelmet = A->bHelmet; C.Money = A->Money;
			BotCarry.Add(A->DisplayName, C);
		}
		else
		{
			BotCarry.Remove(A->DisplayName);
		}
	}
	const bool bKeepPlayer = !bFreshMatch && Player && Player->bAlive;
	bFreshMatch = false;

	ClearActors();
	State = ECsState::Buy;
	DeathKiller = nullptr;
	BuyTimer = CsConst::BUY_TIME;
	RoundTimer = CsConst::ROUND_TIME;
	RoundElapsed = 0.f;
	bBuyOpen = false; bBuyVisible = false; bDeathVisible = false;
	bBombPlanted = false; bBombDropped = false; BombCarrier = nullptr; BombTimer = CsConst::BOMB_TIME; BeepTimer = 0.f;
	UpdateBombVisual();

	// Reset player-only transient state.
	if (Player)
	{
		Player->bWantFire = false; Player->Sway = FVector2D::ZeroVector; Player->Flash = 0.f;
		Player->ActionProgress = 0.f; Player->ActionLabel = TEXT("");
		Player->FireBuffer = 0.f; Player->bShotThisPress = false;
		Player->RecoilPitch = 0.f; Player->RecoilYaw = 0.f; Player->JumpBuffer = 0.f; Player->Coyote = 0.f;
		Player->WallPull = 0.f; Player->WallTilt = 0.f; Player->SwingT = 0.f; Player->AwpCycleT = -1.f;
		Player->Eye = CsConst::EYE_H; Player->LandDip = 0.f; Player->BobK = 0.f; Player->Roll = 0.f;
		Player->EquipT = 1.f; Player->bWantCrouch = false;
		bJumpHeldPrev = false; StepPhase = 0.f; CamShake = 0.f; FlashAlpha = 0.f; FlashDuration = 0.f;
	}

	const int32 PT = Player ? Player->Team : 0;
	const int32 CtCount = PT == 0 ? 3 : 4;
	const int32 TCount = PT == 1 ? 3 : 4;
	TArray<FString> CtNames, TNames;
	for (int32 i = 0; i < 4; ++i) { CtNames.Add(kCtNames[i]); TNames.Add(kTNames[i]); }
	if (PT == 0) CtNames.RemoveAt(0); else TNames.RemoveAt(0);

	if (Player)
	{
		const FVector Spawn = PT == 0 ? CTSpawns[0] : TSpawns[0];
		ResetForRound(*Player, Spawn, PT, bKeepPlayer);
	if (!TestGun.IsEmpty()) Equip(*Player, TestGun);
		Player->Yaw = PT == 0 ? PI : 0.f;
		Player->Pitch = 0.f;
		Player->EquipT = 1.f;
		Actors.Add(Player);
	}

	for (int32 i = 0; i < CtCount; ++i)
	{
		FActor* B = new FActor();
		B->bPlayer = false;
		B->DisplayName = CtNames.IsValidIndex(i) ? CtNames[i] : FString::Printf(TEXT("Bot %d"), i);
		B->Team = 0;
		B->AssignedSite = i % 2;
		BuildBotVisual(*B);
		const FVector Sp = CTSpawns[(i + 1) % CTSpawns.Num()];
		SetupRoundBot(*B, Sp, 0);
		B->Yaw = PI; // CT bots face +Z (towards T side)
		Actors.Add(B);
	}
	for (int32 i = 0; i < TCount; ++i)
	{
		FActor* B = new FActor();
		B->bPlayer = false;
		B->DisplayName = TNames.IsValidIndex(i) ? TNames[i] : FString::Printf(TEXT("Bot %d"), i);
		B->Team = 1;
		B->AssignedSite = i % 2;
		BuildBotVisual(*B);
		const FVector Sp = TSpawns[(i + 1) % TSpawns.Num()];
		SetupRoundBot(*B, Sp, 1);
		B->Yaw = 0.f;
		Actors.Add(B);
	}
	// Re-position visuals after yaw init.
	for (FActor* A : Actors)
	{
		if (A && A->VisualRoot) A->VisualRoot->SetRelativeRotation(FRotator(0.f, -FMath::RadiansToDegrees(A->Yaw) - 90.f, 0.f));
	}

	TArray<FActor*> Ts;
	for (FActor* A : Actors) if (A && A->Team == 1) Ts.Add(A);
	if (Ts.Num() > 0)
	{
		BombCarrier = Ts[FMath::RandRange(0, Ts.Num() - 1)];
		if (BombCarrier != Player) BombCarrier->AssignedSite = FMath::RandRange(0, 1);
	}

	FString FreezeMsg = TEXT("Buy time! Press B for weapons — don't forget armor.");
	if (BombCarrier == Player)
		FreezeMsg = TEXT("YOU ARE CARRYING THE BOMB! Plant it at site A or B (HOLD USE).");
	else if (PT == 0)
		FreezeMsg = TEXT("Defend sites A & B. Stop the bomb plant!");

	ShowBanner(FString::Printf(TEXT("ROUND %d  —  %s"), RoundNo, *MapName.ToUpper()), FreezeMsg, 3.5f);
	Sfx(TEXT("round_start"), 0.9f);
	ApplyInputMode();
}

void ACsGameMode::EndRound(int32 Winner, const FString& Title, const FString& Subtitle)
{
	if (State == ECsState::RoundEnd || State == ECsState::End || State == ECsState::Menu) return;
	State = ECsState::RoundEnd;
	FString Sub = Subtitle;
	FActor* Mvp = nullptr;
	for (FActor* A : Actors)
	{
		if (A && A->Team == Winner && A->RoundKills > 0 && (!Mvp || A->RoundKills > Mvp->RoundKills)) Mvp = A;
	}
	if (Mvp) Sub += FString::Printf(TEXT("  |  MVP: %s (%d)"), *Mvp->DisplayName, Mvp->RoundKills);
	EndTimer = 5.f;
	bBuyOpen = false; bBuyVisible = false;
	if (Winner == 0) ScoreCT++; else ScoreT++;
	for (FActor* A : Actors)
	{
		if (!A) continue;
		A->Money = FMath::Min(A->Money + (A->Team == Winner ? 3250 : 1900), 16000);
	}
	Sfx(Winner == (Player ? Player->Team : 0) ? TEXT("round_win") : TEXT("round_lose"), 0.9f);
	if (ScoreCT >= CsConst::WIN_ROUNDS || ScoreT >= CsConst::WIN_ROUNDS)
	{
		MatchWinner = ScoreCT >= CsConst::WIN_ROUNDS ? 0 : 1;
		EndWinner = MatchWinner;
		State = ECsState::End;
		ShowBanner(Title, Sub, 2.5f);
		bEndVisible = true; bPauseVisible = false; bSettingsVisible = false; bDeathVisible = false;
		ApplyInputMode();
	}
	else
	{
		ShowBanner(Title, Sub, 4.5f, Winner == 0 ? FLinearColor(0.45f, 0.8f, 1.0f) : FLinearColor(1.f, 0.65f, 0.35f));
	}
}

void ACsGameMode::OnActorDied(FActor& Victim, FActor* Killer, bool bHeadshot)
{
	if (Killer && Killer->Team != Victim.Team)
	{
		Killer->RoundKills++;
		if (Killer == Player && Killer->RoundKills >= 2)
		{
			const TCHAR* Titles[3] = { TEXT("ДАБЛ КИЛЛ"), TEXT("ТРИПЛ КИЛЛ"), TEXT("ЭЙС") };
			ShowBanner(Titles[FMath::Clamp(Killer->RoundKills, 2, 4) - 2], FString::Printf(TEXT("%d за раунд"), Killer->RoundKills), 2.f);
		}
	}
	FString W = TEXT("the bomb");
	if (Killer)
	{
		if (Killer->Current == TEXT("awp")) W = TEXT("AWP");
		else W = WDef(Killer->Current).Name;
	}
	AddKillfeed(Killer ? Killer->DisplayName : TEXT("C4"), Victim.DisplayName, W, bHeadshot, Killer ? Killer->Team : -1, Victim.Team);

	if (&Victim == BombCarrier)
	{
		BombCarrier = nullptr;
		bBombDropped = true;
		BombPosition = Victim.Pos + FVector(0.f, 0.08f, 0.f);
		UpdateBombVisual();
	}
	if (&Victim == Spectated && &Victim != Player)
	{
		StartSpectate(Killer);
	}
	if (&Victim == Player)
	{
		DeathKiller = Killer;
		Sfx(bHeadshot ? TEXT("headshot") : TEXT("hurt"), 0.6f);
		bDeathVisible = true;
		if (ViewModelRoot) ViewModelRoot->SetVisibility(false, true);
		StartSpectate(Killer);
	}
}

void ACsGameMode::PlantBomb(FActor& A)
{
	if (bBombPlanted || BombCarrier != &A || A.Team != 1) return;
	const int32 Site = GetCurrentSite(A.Pos);
	if (Site == -1) return;
	bBombPlanted = true; bBombDropped = false;
	BombSite = Site == 0 ? TEXT("A") : TEXT("B");
	BombPosition = A.Pos + FVector(0.f, 0.08f, 0.f);
	BombCarrier = nullptr;
	BombTimer = CsConst::BOMB_TIME;
	BeepTimer = 0.1f;
	A.Money = FMath::Min(A.Money + 300, 16000);
	Sfx(TEXT("plant"), 0.9f);
	ShowBanner(TEXT("BOMB PLANTED AT SITE ") + BombSite, TEXT("CT team, stop shopping and go defuse it!"), 3.5f, FLinearColor(1.f, 0.35f, 0.2f));
	UpdateBombVisual();
}

void ACsGameMode::DefuseBomb(FActor& A)
{
	if (!bBombPlanted || A.Team != 0 || FVector::Dist(A.Pos, BombPosition) > 2.8f) return;
	bBombPlanted = false;
	A.Money = FMath::Min(A.Money + 300, 16000);
	Sfx(TEXT("defuse"), 0.9f);
	UpdateBombVisual();
	EndRound(0, TEXT("BOMB DEFUSED"), TEXT("CT win — crisis averted, defuse kit did its job."));
}

void ACsGameMode::UpdateBombVisual()
{
	const bool bVis = bBombPlanted || bBombDropped;
	if (BombVisual)
	{
		BombVisual->SetVisibility(bVis, true);
		if (bVis) BombVisual->SetRelativeLocation(ToUE(BombPosition));
	}
	if (!bBombPlanted)
	{
		if (BombLED) BombLED->SetVisibility(false);
		if (BombLight) BombLight->SetIntensity(0.1f);
	}
}

// ============================================================================
// Helpers
// ============================================================================

const TCHAR* ACsGameMode::StateName() const
{
	switch (State)
	{
	case ECsState::Menu: return TEXT("menu");
	case ECsState::Buy: return TEXT("buy");
	case ECsState::Live: return TEXT("live");
	case ECsState::RoundEnd: return TEXT("round_end");
	case ECsState::End: return TEXT("end");
	}
	return TEXT("menu");
}

FVector ACsGameMode::GetListenerPos() const
{
	return Player ? Player->Pos : FVector::ZeroVector;
}

bool ACsGameMode::CanBuy(const FActor& A) const
{
	if (!A.bAlive) return false;
	if (State == ECsState::Buy) return true;
	return State == ECsState::Live && RoundElapsed < CsConst::FREEZE_END;
}

float ACsGameMode::BuyTimeLeft() const
{
	if (State == ECsState::Buy) return FMath::Max(0.f, BuyTimer);
	if (State == ECsState::Live) return FMath::Max(0.f, CsConst::FREEZE_END - RoundElapsed);
	return 0.f;
}

int32 ACsGameMode::GetCurrentSite(const FVector& Pos) const
{
	if (FVector::Dist(Pos, SiteA) <= 4.6f) return 0;
	if (FVector::Dist(Pos, SiteB) <= 4.6f) return 1;
	return -1;
}

FVector ACsGameMode::GetSiteCenter(int32 Site) const
{
	return Site == 0 ? SiteA : SiteB;
}

FString ACsGameMode::GetInteractAction(const FActor& A) const
{
	if (!A.bAlive) return TEXT("");
	if (A.Team == 1 && BombCarrier == &A && !bBombPlanted && GetCurrentSite(A.Pos) != -1) return TEXT("plant");
	if (A.Team == 0 && bBombPlanted && FVector::Dist(A.Pos, BombPosition) < 2.6f) return TEXT("defuse");
	return TEXT("");
}

void ACsGameMode::ShowBanner(const FString& Title, const FString& Sub, float Duration, FLinearColor Color)
{
	BannerTitle = Title; BannerSub = Sub; BannerColor = Color;
	BannerDuration = FMath::Max(0.15f, Duration); BannerTimer = BannerDuration;
}

void ACsGameMode::ShowHitmarker(bool bHead, bool bKill)
{
	Sfx(bHead ? TEXT("headshot") : TEXT("hit"), 0.6f);
	if (bKill) Sfx(TEXT("hit"), 0.9f, 0.65f);
	bHitmarkerHead = bHead; bHitmarkerKill = bKill; HitmarkerTimer = bKill ? 0.34f : 0.17f;
}

void ACsGameMode::AddKillfeed(const FString& Killer, const FString& Victim, const FString& Weapon, bool bHeadshot, int32 KTeam, int32 VTeam)
{
	FKillfeedItem It;
	It.Killer = Killer; It.Victim = Victim; It.Weapon = Weapon; It.bHeadshot = bHeadshot;
	It.KillerTeam = KTeam; It.VictimTeam = VTeam; It.Ttl = 6.f;
	Killfeed.Add(It);
	while (Killfeed.Num() > 5) Killfeed.RemoveAt(0);
}

void ACsGameMode::OnPlayerHurt(float Amount, FActor* Attacker, bool bHeadshot)
{
	HurtFlash = 0.45f;
	if (Player && !Player->LastDamageFrom.IsZero())
	{
		FDamageDir D; D.From = Player->LastDamageFrom; D.Ttl = 1.4f;
		DamageDirs.Add(D);
	}
}

// ============================================================================
// Inventory / weapons
// ============================================================================

FAmmo ACsGameMode::GetAmmo(const FActor& A) const
{
	if (const FAmmo* F = A.Ammo.Find(A.Current)) return *F;
	FAmmo Z; return Z;
}

void ACsGameMode::SetAmmo(FActor& A, const FAmmo& Am)
{
	A.Ammo.Add(A.Current, Am);
}

void ACsGameMode::Equip(FActor& A, const FString& Id)
{
	if (!A.bAlive) return;
	FString Target;
	if (Id == TEXT("primary") && A.Primary != TEXT("")) Target = A.Primary;
	else if (Id == TEXT("secondary")) Target = A.Secondary;
	else if (Id == TEXT("knife")) Target = TEXT("knife");
	else if (IsWeaponId(Id)) Target = Id;
	else return;
	if (Target == A.Current) return;
	A.LastWeapon = A.Current;
	A.Current = Target;
	A.ReloadTimer = 0.f;
	A.bScoped = false;
	A.Bloom = 0.f;
	if (A.bPlayer) RefreshViewModel();
	else RefreshBotGun(A);
}

bool ACsGameMode::EquipLast(FActor& A)
{
	if (!A.bAlive || A.LastWeapon.IsEmpty() || A.LastWeapon == A.Current) return false;
	if (!IsWeaponId(A.LastWeapon)) return false;
	Equip(A, A.LastWeapon);
	return true;
}

void ACsGameMode::CycleWeapon(FActor& A, int32 Dir)
{
	TArray<FString> Order;
	if (A.Primary != TEXT("")) Order.Add(A.Primary);
	Order.Add(A.Secondary);
	Order.Add(TEXT("knife"));
	int32 Idx = Order.Find(A.Current);
	if (Idx == INDEX_NONE) Idx = 0;
	const int32 N = Order.Num();
	Equip(A, Order[((Idx + Dir) % N + N) % N]);
}

bool ACsGameMode::Buy(FActor& A, const FString& Id)
{
	if (!A.bAlive || !CanBuy(A)) return false;
	if (Id == TEXT("kevlar"))
	{
		if (A.Armor >= 100 || A.Money < 650) return false;
		A.Money -= 650; A.Armor = 100; return true;
	}
	if (Id == TEXT("helmet"))
	{
		if (A.bHelmet || A.Money < 1000) return false;
		A.Money -= 1000; A.bHelmet = true;
		if (A.Armor < 100) A.Armor = 100;
		return true;
	}
	if (Id == TEXT("grenade"))
	{
		if (A.Grenades >= 2 || A.Money < 300) return false;
		A.Money -= 300; A.Grenades++; return true;
	}
	if (!IsWeaponId(Id) || Id == TEXT("knife")) return false;
	const FWeaponDef& D = WDef(Id);
	if (A.Money < D.Price) return false;
	A.Money -= D.Price;
	FAmmo Am; Am.Mag = D.Mag; Am.Reserve = D.Reserve;
	A.Ammo.Add(Id, Am);
	if (D.Slot == 1)
	{
		A.Primary = Id;
		if (A.Current != Id) { A.LastWeapon = A.Current; A.Current = Id; }
	}
	else if (D.Slot == 2)
	{
		A.Secondary = Id;
		if (A.Current != Id) { A.LastWeapon = A.Current; A.Current = Id; }
	}
	A.ReloadTimer = 0.f;
	if (A.bPlayer)
	{
		RefreshViewModel();
		Sfx(TEXT("buy"), 0.9f);
	}
	else
	{
		RefreshBotGun(A);
	}
	return true;
}

void ACsGameMode::StartReload(FActor& A)
{
	if (!A.bAlive || A.ReloadTimer > 0.f) return;
	const FWeaponDef& D = WDef(A.Current);
	if (D.Mag == 0 || D.Name == TEXT("Knife")) return;
	FAmmo Am = GetAmmo(A);
	if (Am.Mag >= D.Mag || Am.Reserve <= 0) return;
	A.ReloadTimer = D.Reload;
	if (A.bPlayer) Sfx(TEXT("reload"), 0.9f);
}

void ACsGameMode::FinishReload(FActor& A)
{
	const FWeaponDef& D = WDef(A.Current);
	if (D.Mag <= 0 || D.Name == TEXT("Knife")) return;
	FAmmo Am = GetAmmo(A);
	const int32 Need = D.Mag - Am.Mag;
	if (Need <= 0) return;
	const int32 Take = FMath::Min(Need, Am.Reserve);
	Am.Mag += Take; Am.Reserve -= Take;
	SetAmmo(A, Am);
	if (A.bPlayer) Sfx(TEXT("reload"), 0.5f);
}

void ACsGameMode::ToggleScope(FActor& A)
{
	if (WDef(A.Current).bScope)
	{
		A.bScoped = !A.bScoped;
		Sfx(TEXT("beep"), 0.25f);
	}
}

void ACsGameMode::ThrowUtility(FActor& A, const FString& Kind)
{
	if (!A.bPlayer || !A.bAlive || !(State == ECsState::Buy || State == ECsState::Live) || bBuyOpen) return;
	if (Kind == TEXT("flash"))
	{
		if (A.Flashes <= 0) return;
		A.Flashes--;
	}
	else
	{
		if (A.Smokes <= 0) return;
		A.Smokes--;
	}
	const FVector Dir = AimDir(A);
	const FVector Origin = A.Pos + FVector(0.f, CsConst::EYE_H - 0.1f, 0.f) + Dir * 0.45f;
	ThrowGrenade(Origin, Dir, &A, Kind);
	Sfx(TEXT("grenade"), 0.9f);
}

void ACsGameMode::ThrowGrenadeAction(FActor& A)
{
	if (!A.bAlive || !(State == ECsState::Buy || State == ECsState::Live) || bBuyOpen) return;
	if (A.Grenades <= 0) return;
	A.Grenades--;
	const FVector Dir = AimDir(A);
	const FVector Origin = A.Pos + FVector(0.f, CsConst::EYE_H - 0.1f, 0.f) + Dir * 0.45f;
	ThrowGrenade(Origin, Dir, &A, TEXT("he"));
	Sfx(TEXT("grenade"), 0.9f);
	A.RecoilKick += 0.4f;
}

FVector ACsGameMode::AimDir(const FActor& A) const
{
	float Yaw = A.Yaw;
	float Pitch = A.AimPitch;
	if (A.bPlayer)
	{
		Yaw += A.RecoilYaw;
		Pitch += A.RecoilPitch;
	}
	const float CP = FMath::Cos(Pitch);
	return FVector(-FMath::Sin(Yaw) * CP, FMath::Sin(Pitch), -FMath::Cos(Yaw) * CP);
}

float ACsGameMode::CurrentSpread(const FActor& A, bool bCrouch) const
{
	const FWeaponDef& D = WDef(A.Current);
	if (D.Name == TEXT("Knife")) return 0.f;
	const float Speed = FVector2D(A.Vel.X, A.Vel.Z).Size();
	const float MoveK = FMath::Clamp((Speed - 1.2f) / (CsConst::MOVE_SPEED - 1.2f), 0.f, 1.f);
	const float Air = A.bOnFloor ? 0.f : 0.06f;
	if (A.bScoped && D.bScope) return 0.0012f + D.MoveSpread * MoveK + Air;
	float Spread = D.Spread + D.MoveSpread * MoveK;
	if (bCrouch) Spread *= 0.55f;
	return Spread + A.Bloom + Air;
}

void ACsGameMode::MeleeSlash(FActor& A, const FVector& Origin, const FVector& Fwd)
{
	FActor* Best = nullptr;
	float BestScore = -2.f;
	bool bBestHead = false;
	const float Reach = WDef(A.Current).Range + 0.25f;
	for (FActor* C : Actors)
	{
		if (!C || C == &A || !C->bAlive || C->Team == A.Team) continue;
		const FVector Chest = C->Pos + FVector(0.f, 1.05f, 0.f);
		const FVector Head = C->Pos + FVector(0.f, 1.58f, 0.f);
		const FVector To = Chest - Origin;
		const float Dist = To.Size();
		if (Dist > Reach) continue;
		const float Dot = FVector::DotProduct(To.GetSafeNormal(), Fwd);
		if (Dot < 0.30f) continue;
		if (!LineOfSight(Origin, Chest)) continue;
		const float Score = Dot - Dist * 0.08f;
		if (Score > BestScore)
		{
			BestScore = Score; Best = C;
			bBestHead = FVector::DotProduct(Fwd, (Head - Origin).GetSafeNormal()) > 0.975f;
		}
	}
	if (!Best) return;
	const FWeaponDef& D = WDef(A.Current);
	float Dmg = D.Damage;
	if (bBestHead) Dmg *= D.HeadMult;
	DamageActor(*Best, Dmg, &A, bBestHead, Origin);
	if (A.bPlayer) ShowHitmarker(bBestHead, !Best->bAlive);
}

bool ACsGameMode::TryShoot(FActor& A, const FVector& Origin, const FVector& Dir, bool bMoving, bool bCrouch)
{
	if (!A.bAlive || A.FireTimer > 0.f || A.ReloadTimer > 0.f) return false;
	const FWeaponDef& D = WDef(A.Current);
	FAmmo Am = GetAmmo(A);
	if (D.Name == TEXT("Knife"))
	{
		A.FireTimer = 60.f / FMath::Max(1.f, D.Rpm);
		A.RecoilKick = D.Recoil;
		SfxAt(TEXT("shoot_knife"), A.Pos, Origin, 1.f);
		MeleeSlash(A, Origin, Dir.GetSafeNormal());
		return true;
	}
	if (Am.Mag <= 0)
	{
		StartReload(A);
		return false;
	}
	A.FireTimer = 60.f / D.Rpm;
	A.RecoilKick = D.Recoil;
	float Spread = D.Spread;
	if (bMoving) Spread += D.MoveSpread;
	if (bCrouch) Spread *= 0.55f;
	if (A.bScoped && D.bScope) Spread = 0.0012f;
	if (A.bPlayer)
	{
		Spread = CurrentSpread(A, bCrouch);
		A.Bloom = FMath::Min(A.Bloom + 0.003f + D.Recoil * 0.006f, 0.035f);
	}
	FVector ShotDir = Dir.GetSafeNormal();
	if (Spread > 0.f)
	{
		ShotDir = (ShotDir + FVector(FMath::FRandRange(-Spread, Spread), FMath::FRandRange(-Spread, Spread), FMath::FRandRange(-Spread, Spread))).GetSafeNormal();
	}
	Am.Mag--;
	SetAmmo(A, Am);
	SfxAt(D.Sound, A.Pos, Origin, 1.f);
	if (A.bPlayer) OnPlayerShot();

	FVector End = Origin + ShotDir * D.Range;
	FVector WorldHit = FVector::ZeroVector, WorldNormal = FVector::ZeroVector;
	bool bHitWorld = false;
	if (TraceWorld(Origin, End, WorldHit, WorldNormal, 0.f)) bHitWorld = true;
	float WorldDist = bHitWorld ? FVector::Dist(Origin, WorldHit) : D.Range + 100.f;

	FVector ActorHit = FVector::ZeroVector;
	FActor* HitActor = nullptr;
	bool bHitActor = TraceActors(Origin, End, &A, &A, ActorHit, HitActor);
	float ActorDist = bHitActor ? FVector::Dist(Origin, ActorHit) : D.Range + 100.f;
	// Team check: TraceActors already skips same team.
	if (bHitActor && ActorDist < WorldDist)
	{
		End = ActorHit;
		const bool bHead = (ActorHit.Y - HitActor->Pos.Y) >= CsConst::HEAD_THRESHOLD;
		const float MaxRange = D.Range;
		if (ActorDist > MaxRange) { bHitActor = false; HitActor = nullptr; }
		FVector Right = FVector::CrossProduct(ShotDir, FVector(0.f, 1.f, 0.f));
		if (Right.SizeSquared() < 0.001f) Right = FVector(1.f, 0.f, 0.f);
		Right.Normalize();
		const FVector Muzzle = Origin + Right * 0.16f + FVector(0.f, -0.14f, 0.f) + ShotDir * 0.6f;
		const FLinearColor TCol = A.Team == 0 ? FLinearColor(1.f, 0.85f, 0.45f) : FLinearColor(1.f, 0.62f, 0.28f);
		if (HitActor)
		{
			SpawnTracer(Muzzle, End, TCol, bHead, -ShotDir, false, true);
			float Dmg = D.Damage;
			if (bHead)
			{
				float HM = D.HeadMult;
				if (HitActor->bHelmet) HM *= FMath::Lerp(0.65f, 1.f, D.Caps);
				Dmg *= HM;
			}
			DamageActor(*HitActor, Dmg, &A, bHead, End);
			if (A.bPlayer) ShowHitmarker(bHead, !HitActor->bAlive);
		}
		else
		{
			SpawnTracer(Muzzle, End, TCol, false, -ShotDir, false, false);
		}
	}
	else
	{
		const FVector EndPos = bHitWorld ? WorldHit : End;
		FVector Right = FVector::CrossProduct(ShotDir, FVector(0.f, 1.f, 0.f));
		if (Right.SizeSquared() < 0.001f) Right = FVector(1.f, 0.f, 0.f);
		Right.Normalize();
		const FVector Muzzle = Origin + Right * 0.16f + FVector(0.f, -0.14f, 0.f) + ShotDir * 0.6f;
		const FLinearColor TCol = A.Team == 0 ? FLinearColor(1.f, 0.85f, 0.45f) : FLinearColor(1.f, 0.62f, 0.28f);
		SpawnTracer(Muzzle, EndPos, TCol, false, bHitWorld ? WorldNormal : -ShotDir, bHitWorld, false);
	}
	return true;
}

void ACsGameMode::DamageActor(FActor& A, float Amount, FActor* Attacker, bool bHeadshot, const FVector& FromPos)
{
	if (!A.bAlive || Amount <= 0.f) return;
	const float Caps = Attacker ? WDef(Attacker->Current).Caps : 0.f;
	float FinalDmg = Amount;
	if (A.Armor > 0 && (!bHeadshot || A.bHelmet || Caps >= 0.8f))
	{
		const float Absorbed = Amount * (1.f - Caps) * 0.5f;
		A.Armor = FMath::Max(0, FMath::TruncToInt((float)A.Armor - Absorbed));
		FinalDmg -= Absorbed;
	}
	const int32 DmgInt = FMath::RoundToInt(FinalDmg);
	A.Health -= DmgInt;
	A.LastDamageFrom = !FromPos.IsZero() ? FromPos : (Attacker ? Attacker->Pos : A.Pos);
	A.LastAttacker = Attacker;
	if (Attacker && Attacker->bPlayer) A.DamageDealtToPlayer += FMath::Max(0, DmgInt);
	if (A.bPlayer)
	{
		Sfx(TEXT("hurt"), 0.9f);
		OnPlayerHurt(FinalDmg, Attacker, bHeadshot);
	}
	if (A.Team == 1 && A.Health > 0 && !A.bPlayer)
	{
		// Alert bots when hit (mirrors CSBot.take_damage override).
		if (Attacker && Attacker != &A && Attacker->Team != A.Team)
		{
			A.AlertPos = Attacker->Pos;
			A.Alert = 3.0f;
			A.RepathTimer = 0.f;
		}
	}
	if (A.Health <= 0)
	{
		A.Health = 0;
		Die(A, Attacker, bHeadshot);
	}
}

void ACsGameMode::Die(FActor& A, FActor* Killer, bool bHeadshot)
{
	A.bAlive = false;
	A.Deaths++;
	A.bScoped = false;
	A.bOnFloor = false;
	if (&A != Player)
	{
		A.DeathT = 0.f;
		A.DeathFallDir = bHeadshot ? 1.f : (FMath::RandBool() ? 1.f : -1.f);
		A.DeathKnee = FMath::FRandRange(0.5f, 0.9f);
		if (A.GunMesh) A.GunMesh->SetVisibility(false, true);
	}
	else
	{
		if (ViewModelRoot) ViewModelRoot->SetVisibility(false, true);
	}
	OnActorDied(A, Killer, bHeadshot);
	if (Killer && Killer != &A && Killer->Team != A.Team)
	{
		Killer->Kills++;
		if (Killer == Player) Killer->Money = FMath::Min(Killer->Money + 300, 16000);
	}
}

void ACsGameMode::TickCsActor(FActor& A, float Dt)
{
	if (!A.bAlive)
	{
		return;
	}
	A.FireTimer = FMath::Max(0.f, A.FireTimer - Dt);
	A.BlindTimer = FMath::Max(0.f, A.BlindTimer - Dt);
	if (A.ReloadTimer > 0.f)
	{
		A.ReloadTimer = FMath::Max(0.f, A.ReloadTimer - Dt);
		if (A.ReloadTimer <= 0.f) FinishReload(A);
	}
	A.RecoilKick = FMath::Lerp(A.RecoilKick, 0.f, FMath::Clamp(Dt * 10.f, 0.f, 1.f));
	A.Bloom = FMath::FInterpConstantTo(A.Bloom, 0.f, Dt, 0.03f);
}

void ACsGameMode::PlayerUpdateAction(FActor& A, float Dt)
{
	const bool bHolding = Input.bE && IsCaptured() && !bBuyOpen;
	FString Action; float Duration = 3.f;
	if (bHolding)
	{
		Action = GetInteractAction(A);
		if (Action == TEXT("plant")) Duration = 3.f;
		else if (Action == TEXT("defuse")) Duration = 5.f;
	}
	if (!Action.IsEmpty() && bHolding)
	{
		A.ActionLabel = Action;
		A.ActionProgress += Dt / Duration;
		if (A.ActionProgress >= 1.f)
		{
			A.ActionProgress = 0.f;
			if (Action == TEXT("plant")) PlantBomb(A); else DefuseBomb(A);
			A.ActionLabel = TEXT("");
		}
	}
	else
	{
		A.ActionProgress = FMath::Max(0.f, A.ActionProgress - Dt * 2.f);
		if (A.ActionProgress <= 0.f) A.ActionLabel = TEXT("");
	}
}

// ============================================================================
// Input routing
// ============================================================================

void ACsGameMode::AddMouseLook(float DX, float DY)
{
	if (!IsCaptured() || !Player || !Player->bAlive) return;
	if (!(State == ECsState::Buy || State == ECsState::Live) || bBuyOpen || bPaused) return;
	float Sens = 0.0060f;
	if (Player->bScoped && WDef(Player->Current).bScope) Sens *= 0.42f;
	Player->Yaw -= DX * Sens;
	Player->Pitch = FMath::Clamp(Player->Pitch + DY * Sens, FMath::DegreesToRadians(-85.f), FMath::DegreesToRadians(85.f));
	Player->Sway.X = FMath::Clamp(Player->Sway.X - DX * 0.00032f, -0.025f, 0.025f);
	Player->Sway.Y = FMath::Clamp(Player->Sway.Y - DY * 0.00032f, -0.025f, 0.025f);
}

void ACsGameMode::OnMouseWheel(int32 Dir)
{
	OnKeyDown(Dir > 0 ? EKeys::MouseScrollUp : EKeys::MouseScrollDown);
}

void ACsGameMode::HandleLmbPress() {}
void ACsGameMode::HandleLmbRelease() {}
void ACsGameMode::OpenBuyFromTouch() {}

void ACsGameMode::HandleEscape()
{
	if (bSettingsVisible)
	{
		bSettingsVisible = false;
		return;
	}
	if (bBuyOpen)
	{
		bBuyOpen = false; bBuyVisible = false;
		ApplyInputMode();
		return;
	}
	if (State == ECsState::Menu || State == ECsState::End) return;
	if (bScoreOpen)
	{
		bScoreOpen = false; bScoreVisible = false;
	}
	TogglePause();
}

void ACsGameMode::OnKeyDown(const FKey& Key)
{
	if (Key == EKeys::Escape)
	{
		HandleEscape();
		return;
	}
	if (Key == EKeys::Tab)
	{
		if (State != ECsState::Menu)
		{
			bScoreOpen = true; bScoreVisible = true;
		}
		return;
	}
	if (bBuyOpen)
	{
		if (Key == EKeys::B) { HandleEscape(); return; }
		const FString Id = BuyIdForKey(Key);
		if (!Id.IsEmpty()) TryBuy(Id);
		return;
	}
	if (bPaused || State == ECsState::Menu || State == ECsState::End) return;

	if (Key == EKeys::B)
	{
		if (Player && Player->bAlive && (State == ECsState::Buy || State == ECsState::Live))
		{
			if (CanBuy(*Player))
			{
				bBuyOpen = !bBuyOpen;
				bBuyVisible = bBuyOpen;
				if (bBuyOpen) { Player->FireBuffer = 0.f; Player->bShotThisPress = false; }
				ApplyInputMode();
			}
			else
			{
				ShowBanner(TEXT("BUY TIME OVER"), TEXT("You can only buy during the first 20 seconds."), 1.6f, FLinearColor(1.f, 0.5f, 0.3f));
			}
		}
		return;
	}

	if (!Player) return;

	if (!Player->bAlive)
	{
		if (State == ECsState::Buy || State == ECsState::Live)
		{
			if (Key == EKeys::A || Key == EKeys::Left) CycleSpectate(-1);
			else if (Key == EKeys::D || Key == EKeys::Right) CycleSpectate(1);
			else if (Key == EKeys::MouseScrollUp) CycleSpectate(1);
			else if (Key == EKeys::MouseScrollDown) CycleSpectate(-1);
			else if (Key == EKeys::LeftMouseButton || Key == EKeys::SpaceBar) CycleSpectate(1);
		}
		return;
	}
	if (!(State == ECsState::Buy || State == ECsState::Live)) return;

	if (Key == EKeys::R) StartReload(*Player);
	else if (Key == EKeys::One) Equip(*Player, TEXT("primary"));
	else if (Key == EKeys::Two) Equip(*Player, TEXT("secondary"));
	else if (Key == EKeys::Three) Equip(*Player, TEXT("knife"));
	else if (Key == EKeys::Q) EquipLast(*Player);
	else if (Key == EKeys::F)
	{
		if (Player->ReloadTimer <= 0.f && !Player->bScoped) { Player->EquipT = 0.f; Player->SwingT = 0.f; }
	}
	else if (Key == EKeys::G) ThrowGrenadeAction(*Player);
	else if (Key == EKeys::Four) ThrowUtility(*Player, TEXT("flash"));
	else if (Key == EKeys::Five) ThrowUtility(*Player, TEXT("smoke"));
	else if (Key == EKeys::RightMouseButton) ToggleScope(*Player);
	else if (Key == EKeys::MouseScrollUp) CycleWeapon(*Player, 1);
	else if (Key == EKeys::MouseScrollDown) CycleWeapon(*Player, -1);
	else if (Key == EKeys::LeftMouseButton)
	{
		if (IsCaptured()) Player->FireBuffer = 0.15f;
	}
}

void ACsGameMode::OnKeyUp(const FKey& Key)
{
	if (Key == EKeys::Tab)
	{
		bScoreOpen = false; bScoreVisible = false;
	}
}

bool ACsGameMode::IsCaptured() const
{
	if (bStartVisible || bEndVisible || bPaused || bBuyOpen || bSettingsVisible) return false;
	return State == ECsState::Buy || State == ECsState::Live || State == ECsState::RoundEnd;
}

void ACsGameMode::ApplyInputMode()
{
	if (!PC.IsValid())
	{
		if (UWorld* W = GetWorld())
		{
			if (APlayerController* RawPC = W->GetFirstPlayerController()) PC = Cast<ACsPlayerController>(RawPC);
		}
	}
	ACsPlayerController* C = PC.Get();
	if (!C) return;
	const bool bCap = IsCaptured();
	C->bShowMouseCursor = !bCap;
	if (bCap)
	{
		FInputModeGameOnly M;
		M.SetConsumeCaptureMouseDown(false);
		C->SetInputMode(M);
	}
	else
	{
		FInputModeGameAndUI M;
		M.SetHideCursorDuringCapture(false);
		M.SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock);
		C->SetInputMode(M);
	}
}

// ============================================================================
// Per-frame orchestration
// ============================================================================

void ACsGameMode::UpdateHudTimers(float Dt)
{
	HitmarkerTimer = FMath::Max(0.f, HitmarkerTimer - Dt);
	HurtFlash = FMath::Max(0.f, HurtFlash - Dt);
	if (!bPaused)
	{
		// Full white, then fade out over the last second.
		FlashDuration = FMath::Max(0.f, FlashDuration - Dt);
		FlashAlpha = FMath::Min(FlashDuration, 1.f);
	}
	for (int32 i = DamageDirs.Num() - 1; i >= 0; --i)
	{
		DamageDirs[i].Ttl -= Dt;
		if (DamageDirs[i].Ttl <= 0.f) DamageDirs.RemoveAt(i);
	}
	if (BannerTimer > 0.f) BannerTimer = FMath::Max(0.f, BannerTimer - Dt);
	for (int32 i = Killfeed.Num() - 1; i >= 0; --i)
	{
		Killfeed[i].Ttl -= Dt;
		if (Killfeed[i].Ttl <= 0.f) Killfeed.RemoveAt(i);
	}
}

void ACsGameMode::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	const float Dt = FMath::Min(DeltaSeconds, 0.05f);
	MaybeAutoShot(DeltaSeconds);
	UpdateHudTimers(Dt);

	if (!PC.IsValid())
	{
		if (UWorld* W = GetWorld())
		{
			if (APlayerController* RawPC = W->GetFirstPlayerController())
			{
				PC = Cast<ACsPlayerController>(RawPC);
				ApplyInputMode();
			}
		}
	}

	if (bTestJump && Player && Player->bAlive && TestJumpAt < 0.f && (State == ECsState::Live))
	{
		TestJumpAt = 0.f;
		UE_LOG(LogTemp, Display, TEXT("CsJumpTest: start Y=%.3f floor=%d"), Player->Pos.Y, Player->bOnFloor ? 1 : 0);
	}
	if (TestJumpAt >= 0.f && TestJumpAt < 1.2f)
	{
		TestJumpAt += Dt;
		bSimJumpPressed = TestJumpAt < 0.15f;
		if (Player && TestJumpAt >= 1.15f) UE_LOG(LogTemp, Display, TEXT("CsJumpTest: peak/land Y=%.3f"), Player->Pos.Y);
	}
	else bSimJumpPressed = false;

	if (!bPaused)
	{
		UpdateEffects(Dt);
		UpdateSmokes(Dt);

		if (State == ECsState::Buy)
		{
			UpdateGrenades(Dt);
			BuyTimer -= Dt;
			if (BuyTimer <= 0.f)
			{
				State = ECsState::Live;
				ShowBanner(TEXT("GO GO GO!"), TEXT("Freeze time over — stop buying, start shooting!"), 2.f, FLinearColor(0.45f, 1.f, 0.5f));
				Sfx(TEXT("round_start"), 0.9f);
			}
		}
		else if (State == ECsState::RoundEnd)
		{
			UpdateGrenades(Dt);
			EndTimer -= Dt;
			if (EndTimer <= 0.f)
			{
				RoundNo++;
				StartRound();
			}
		}
		else if (State == ECsState::Live)
		{
			RoundElapsed += Dt;
			RoundTimer -= Dt;
			if (bBombPlanted)
			{
				BombTimer -= Dt;
				BeepTimer -= Dt;
				if (BeepTimer <= 0.f)
				{
					SfxAt(TEXT("beep"), BombPosition, GetListenerPos(), 0.75f);
					BeepTimer = FMath::Clamp(BombTimer / 12.f, 0.12f, 1.f);
				}
				const bool bBlink = BeepTimer > 0.04f;
				if (BombLED) BombLED->SetVisibility(bBlink, true);
				if (BombLight) BombLight->SetIntensity(bBlink ? 1.4f : 0.15f);
				if (BombTimer <= 0.f)
				{
					bBombPlanted = false;
					UpdateBombVisual();
					Explosion(BombPosition, 180.f, 13.f, nullptr);
					EndRound(1, TEXT("BOOM! T WIN"), TEXT("Bomb detonated. CTs forgot to check the site."));
				}
			}
			else
			{
				if (BombLED) BombLED->SetVisibility(false, true);
			}

			if (State == ECsState::Live && bBombDropped)
			{
				for (FActor* A : Actors)
				{
					if (A && A->Team == 1 && A->bAlive && FVector::Dist(A->Pos, BombPosition) < 1.5f)
					{
						BombCarrier = A; bBombDropped = false;
						UpdateBombVisual();
						break;
					}
				}
			}

			UpdateGrenades(Dt);

			if (State == ECsState::Live)
			{
				int32 CtAlive = 0, TAlive = 0;
				for (FActor* A : Actors)
				{
					if (A && A->bAlive) { if (A->Team == 0) CtAlive++; else TAlive++; }
				}
				if (CtAlive == 0) EndRound(1, TEXT("T WIN — CT ELIMINATED"), TEXT("No defenders left. T team takes the round."));
				else if (TAlive == 0 && !bBombPlanted) EndRound(0, TEXT("CT WIN — T ELIMINATED"), TEXT("Clean sweep. The bomb never got planted."));
				else if (RoundTimer <= 0.f && !bBombPlanted) EndRound(0, TEXT("CT WIN — TIME OUT"), TEXT("T team ran out of clock. Classic."));
			}
		}

		if (State == ECsState::Buy || State == ECsState::Live)
		{
			for (int32 i = 0; i < Actors.Num(); ++i)
			{
				FActor* A = Actors[i];
				if (!A || !A->bAlive) continue;
				TickCsActor(*A, Dt);
				if (A == Player) TickPlayer(*A, Dt);
				else TickBot(*A, Dt);
				if (!(State == ECsState::Buy || State == ECsState::Live)) break;
			}
			for (FActor* A : Actors)
			{
				if (A && A != Player && !A->bAlive && A->DeathT >= 0.f)
				{
					if (A->DeathT < 0.7f) A->DeathT += Dt;
					UpdateBotVisual(*A, Dt);
				}
			}
		}
		else
		{
			// Let death animations settle during round end.
			for (FActor* A : Actors)
			{
				if (A && A != Player && !A->bAlive && A->DeathT >= 0.f && A->DeathT < 1.2f) { A->DeathT += Dt; UpdateBotVisual(*A, Dt); }
			}
		}
	}

	UpdateCamera(Dt);
}
