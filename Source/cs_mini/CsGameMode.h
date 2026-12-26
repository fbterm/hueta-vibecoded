#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "CsCore.h"
#include "CsGameMode.generated.h"

class UStaticMesh;
class UStaticMeshComponent;
class USceneComponent;
class UMaterialInterface;
class UMaterialInstanceDynamic;
class UCameraComponent;
class UPointLightComponent;
class USoundBase;
class UTexture2D;
class ADirectionalLight;
class ASkyLight;
class AExponentialHeightFog;
class ACsPawn;
class ACsPlayerController;

// DestroyComponent() alone leaves attached children in the world.
void CsDestroyTree(USceneComponent* C);

UENUM()
enum class ECsState : uint8 { Menu, Buy, Live, RoundEnd, End };

struct FColBox
{
	FVector Min = FVector::ZeroVector;
	FVector Max = FVector::ZeroVector;
};

struct FBotCarry
{
	FString Primary;
	FString Secondary;
	FString Current;
	TMap<FString, FAmmo> Ammo;
	int32 Grenades = 0;
	int32 Armor = 0;
	bool bHelmet = false;
	int32 Money = 800;
};

struct FActor
{
	// identity / team
	bool bPlayer = false;
	int32 Team = 0; // 0 = CT, 1 = T
	FString DisplayName = TEXT("Bot");

	// vitals / economy
	int32 Health = 100;
	int32 Armor = 0;
	bool bHelmet = false;
	int32 Money = 800;
	int32 Kills = 0;
	int32 Deaths = 0;
	bool bAlive = true;

	// inventory
	FString Primary;
	FString Secondary = TEXT("usp");
	FString Current = TEXT("knife");
	FString LastWeapon;
	TMap<FString, FAmmo> Ammo;
	int32 Grenades = 0;
	int32 Flashes = 1;
	int32 Smokes = 1;

	// combat state
	float BlindTimer = 0.f;
	int32 RoundKills = 0;
	float FireTimer = 0.f;
	float ReloadTimer = 0.f;
	float RecoilKick = 0.f;
	bool bScoped = false;
	float Bloom = 0.f;
	FVector LastDamageFrom = FVector::ZeroVector;
	FActor* LastAttacker = nullptr;
	int32 DamageDealtToPlayer = 0;

	// physics / orientation (Godot space)
	FVector Pos = FVector::ZeroVector; // feet
	FVector Vel = FVector::ZeroVector;
	float Yaw = 0.f;   // radians
	float Pitch = 0.f; // radians
	bool bOnFloor = true;

	// bot fields
	int32 AssignedSite = 0;
	FVector Goal = FVector::ZeroVector;
	TArray<FVector> Path;
	int32 PathIdx = 0;
	float RepathTimer = 0.f;
	float StrafeTimer = 0.f;
	float StrafeDir = 1.f;
	FActor* Target = nullptr;
	float ActionTimer = 0.f;
	float StuckTimer = 0.f;
	FVector LastPos = FVector::ZeroVector;
	float Skill = 0.f;
	float React = 0.f;
	float Track = 0.f;
	FActor* Seen = nullptr;
	float Unseen = 0.f;
	FVector AlertPos = FVector::ZeroVector;
	float Alert = 0.f;
	float UtilCooldown = 3.0f;

	// visual state
	float AimPitch = 0.f;
	float AimPitchTarget = 0.f;
	float WalkPhase = 0.f;
	float DeathT = -1.f;
	float DeathFallDir = 1.f;
	float DeathKnee = 0.6f;
	bool bDropped = false;

	// --- player-only state ---
	bool bWantFire = false;
	bool bTouchFire = false;
	FVector2D Sway = FVector2D::ZeroVector;
	float WalkBob = 0.f;
	float Flash = 0.f;
	float EquipT = 1.0f;
	float SwingT = 0.f;
	float AwpCycleT = -1.0f;
	float JumpBuffer = 0.f;
	float Coyote = 0.f;
	float WallPull = 0.f;
	float WallTilt = 0.f;
	float FireBuffer = 0.f;
	float Eye = CsConst::EYE_H;
	float LandDip = 0.f;
	float BobK = 0.f;
	float Roll = 0.f;
	float RecoilPitch = 0.f;
	float RecoilYaw = 0.f;
	bool bShotThisPress = false;
	bool bWantCrouch = false;
	bool bTouchUse = false;
	float ActionProgress = 0.f;
	FString ActionLabel;

	// --- rendering components (owned by the game mode) ---
	USceneComponent* VisualRoot = nullptr;
	USceneComponent* Upper = nullptr;
	USceneComponent* LegL = nullptr;
	USceneComponent* LegR = nullptr;
	USceneComponent* GunHolder = nullptr;
	USceneComponent* GunMesh = nullptr;
	TArray<USceneComponent*> Parts;
};

struct FEffect
{
	UStaticMeshComponent* Comp = nullptr;
	UMaterialInstanceDynamic* MID = nullptr;
	float Ttl = 0.f;
	float MaxTtl = 1.f;
	FString Kind;
	float Alpha0 = 0.5f;
	float Grow = 3.f;
	FVector Vel = FVector::ZeroVector;
	FVector Start = FVector::ZeroVector;
	FVector Spin = FVector::ZeroVector;
	bool bBallistic = false;
	FVector Scale0 = FVector::OneVector;
};

struct FGrenade
{
	USceneComponent* Comp = nullptr;
	FVector Pos = FVector::ZeroVector;
	FVector Vel = FVector::ZeroVector;
	float Ttl = 1.75f;
	FActor* Owner = nullptr;
	FString Type = TEXT("he");
};

struct FSmoke
{
	USceneComponent* Comp = nullptr;
	FVector Pos = FVector::ZeroVector; // cloud center (Godot space, +1.3 up)
	float Scale = 0.1f;
	float Age = 0.f;
	int32 Phase = 0; // 0 grow, 1 hold, 2 fade
};

struct FDamageDir
{
	FVector From = FVector::ZeroVector;
	float Ttl = 1.4f;
};

struct FKillfeedItem
{
	FString Killer;
	FString Victim;
	FString Weapon;
	bool bHeadshot = false;
	int32 KillerTeam = -1;
	int32 VictimTeam = -1;
	float Ttl = 6.f;
};

struct FButton
{
	FString Id;
	FVector2D Pos = FVector2D::ZeroVector;
	FVector2D Size = FVector2D::ZeroVector;
	bool bEnabled = true;
	bool Contains(const FVector2D& P) const { return P.X >= Pos.X && P.Y >= Pos.Y && P.X <= Pos.X + Size.X && P.Y <= Pos.Y + Size.Y; }
};

struct FCsSettings
{
	FString Preset = TEXT("high");
	float RenderScale = 1.0f;
	bool bShadows = true;
	bool bFog = true;
	bool bEffects = true;
	int32 Msaa = 2;
	int32 FpsLimit = 0;
	bool bAniso = true;
	void ApplyPreset(const FString& P);
	void SaveTo(const FString& FileName) const;
	bool LoadFrom(const FString& FileName);
	FString MsaaLabel() const;
	FString FpsLabel() const;
	FString PresetLabel() const;
};

struct FInputState
{
	bool bW = false, bA = false, bS = false, bD = false;
	bool bSpace = false, bShift = false, bCtrl = false, bE = false;
	bool bFire = false;
};

UCLASS()
class CS_MINI_API ACsGameMode : public AGameModeBase
{
	GENERATED_BODY()

public:
	ACsGameMode();
	virtual void BeginPlay() override;
	virtual void Tick(float DeltaSeconds) override;

	// ---------------- global state ----------------
	ECsState State = ECsState::Menu;
	bool bPaused = false;
	bool bBuyOpen = false;
	bool bScoreOpen = false;

	int32 ScoreCT = 0;
	int32 ScoreT = 0;
	int32 RoundNo = 1;
	float RoundTimer = CsConst::ROUND_TIME;
	float BuyTimer = CsConst::BUY_TIME;
	float EndTimer = 0.f;
	float RoundElapsed = 0.f;
	int32 MatchWinner = -1;

	FActor* Player = nullptr;
	TArray<FActor*> Actors;
	FActor* Spectated = nullptr;
	int32 SpectateIndex = -1;
	float SpectateZoomT = -1.f;
	int32 MapVariant = 0;
	int32 MapRotation = 0;
	FString MapName = TEXT("Dust2");
	bool bFreshMatch = true;
	TMap<FString, FBotCarry> BotCarry;
	FActor* DeathKiller = nullptr;
	float MenuAngle = 1.08f;

	// bomb
	FActor* BombCarrier = nullptr;
	bool bBombPlanted = false;
	bool bBombDropped = false;
	FVector BombPosition = FVector::ZeroVector;
	FString BombSite;
	float BombTimer = CsConst::BOMB_TIME;
	float BeepTimer = 0.f;
	USceneComponent* BombVisual = nullptr;
	UStaticMeshComponent* BombLED = nullptr;
	UPointLightComponent* BombLight = nullptr;

	// HUD state
	float HitmarkerTimer = 0.f;
	bool bHitmarkerHead = false;
	bool bHitmarkerKill = false;
	float HurtFlash = 0.f;
	TArray<FDamageDir> DamageDirs;
	float BannerTimer = 0.f;
	float BannerDuration = 1.f;
	FString BannerTitle;
	FString BannerSub;
	FLinearColor BannerColor = FLinearColor(1.f, 0.80f, 0.42f);
	TArray<FKillfeedItem> Killfeed;
	bool bBuyVisible = false;
	bool bScoreVisible = false;
	bool bSettingsVisible = false;
	bool bStartVisible = true;
	bool bDeathVisible = false;
	bool bPauseVisible = false;
	bool bEndVisible = false;
	int32 EndWinner = -1;
	float FlashAlpha = 0.f;
	bool bFlashWhite = true;
	float FlashT = 0.f;
	TArray<FButton> Buttons;

	// input (filled by the player controller)
	FInputState Input;
	float MouseDX = 0.f;
	float MouseDY = 0.f;

	// settings
	FCsSettings Settings;

	// map / collision
	TArray<FString> Layout; // rows of GRID_H strings
	TArray<FColBox> Colliders;
	TArray<FVector> CrateCells; // unused placeholder
	FVector SiteA = FVector::ZeroVector;
	FVector SiteB = FVector::ZeroVector;
	TArray<FVector> CTSpawns;
	TArray<FVector> TSpawns;
	TMap<FIntPoint, TArray<FIntPoint>> Nav;

	// ---------------- world / rendering ----------------
	UPROPERTY(Transient) TObjectPtr<USceneComponent> Root;
	UPROPERTY(Transient) TObjectPtr<USceneComponent> EffectsRoot;
	UPROPERTY(Transient) TObjectPtr<UStaticMesh> CubeMesh;
	UPROPERTY(Transient) TObjectPtr<UStaticMesh> BevelCubeMesh;
	UPROPERTY(Transient) TObjectPtr<UStaticMesh> CylinderMesh;
	UPROPERTY(Transient) TObjectPtr<UStaticMesh> SphereMesh;
	UPROPERTY(Transient) TObjectPtr<UStaticMesh> PlaneMesh;
	UPROPERTY(Transient) TObjectPtr<UMaterialInterface> MatBasic;
	UPROPERTY(Transient) TObjectPtr<UMaterialInterface> MatTex;
	UPROPERTY(Transient) TObjectPtr<UMaterialInterface> MatUnlit;
	UPROPERTY(Transient) TObjectPtr<UMaterialInterface> MatTrans;
	UPROPERTY(Transient) TObjectPtr<ADirectionalLight> SunLight;
	UPROPERTY(Transient) TObjectPtr<ADirectionalLight> FillLight;
	UPROPERTY(Transient) TObjectPtr<ASkyLight> SkyLight;
	UPROPERTY(Transient) TObjectPtr<AExponentialHeightFog> FogActor;
	UPROPERTY(Transient) TMap<FString, TObjectPtr<USoundBase>> Sounds;
	UPROPERTY(Transient) TMap<FString, TObjectPtr<UTexture2D>> Textures;
	UPROPERTY(Transient) TMap<FString, TObjectPtr<UMaterialInstanceDynamic>> ColorMIDs;
	UPROPERTY(Transient) TMap<FString, TObjectPtr<UMaterialInstanceDynamic>> MetalMIDs;
	UPROPERTY(Transient) TArray<TObjectPtr<USceneComponent>> MapComps;
	UPROPERTY(Transient) TArray<TObjectPtr<USceneComponent>> ViewModelComps;
	UPROPERTY(Transient) TArray<TObjectPtr<USceneComponent>> ActorVisualComps;
	UPROPERTY(Transient) TArray<TObjectPtr<UObject>> ClipObjects;
	UPROPERTY(Transient) TObjectPtr<USceneComponent> ActorsRoot;
	UPROPERTY(Transient) TObjectPtr<USceneComponent> VMGun;
	UPROPERTY(Transient) TObjectPtr<USceneComponent> VMMuzzle;
	UPROPERTY(Transient) TObjectPtr<UStaticMeshComponent> VMGunMesh;
	UPROPERTY(Transient) TObjectPtr<UStaticMeshComponent> VMMuzzleFlash;
	bool bAutoStarted = false;
	float QuitTimer = -1.f;

	USceneComponent* ViewModelRoot = nullptr;
	FVector VMRestPos = FVector(0.24f, -0.24f, -0.40f); // Godot camera space
	FVector VMRestRot = FVector::ZeroVector; // Godot degrees
	FString VMWeaponId;
	float StepPhase = 0.f;
	bool bJumpHeldPrev = false;
	float FlashDuration = 0.f;
	float CamShake = 0.f;
	FString ShotPath;
	float ShotTime = -1.f;
	float ShotDelay = 4.f;
	FString AutoPlay;
	FString TestGun;
	bool bTestJump = false;
	float TestJumpAt = -1.f;
	bool bSimJumpPressed = false;

	void AddMouseLook(float DX, float DY);
	void OnMouseWheel(int32 Dir);
	void MaybeAutoShot(float Dt);
	void RefreshViewModel();
	void RefreshBotGun(FActor& A);
	void BuildGunModel(USceneComponent* Parent, const FString& Id, bool bVM, TArray<USceneComponent*>* OutParts = nullptr);
	UStaticMeshComponent* AddVMPart(USceneComponent* Parent, UStaticMesh* Mesh, const FVector& PosG, const FVector& SizeG, UMaterialInterface* Mat, const FVector& RotG = FVector::ZeroVector);
	UStaticMeshComponent* AddGunPart(USceneComponent* Parent, UStaticMesh* Mesh, const FVector& PosG, const FVector& SizeG, UMaterialInterface* Mat, const FVector& RotG, bool bVM, TArray<USceneComponent*>* OutParts);

	UPROPERTY() mutable TArray<TObjectPtr<UMaterialInstanceDynamic>> EffectMIDs;

	TWeakObjectPtr<ACsPlayerController> PC;
	TWeakObjectPtr<ACsPawn> Pawn;

	TArray<FEffect> Effects;
	TArray<FGrenade> Grenades;
	TArray<FSmoke> Smokes;

	// ---------------- setup / world ----------------
	void InitRenderAssets();
	void SetupWorld();
	void ApplySettings();
	void LoadSettings();
	void SaveSettings();
	UStaticMeshComponent* AddMesh(UStaticMesh* Mesh, const FVector& PosG, const FVector& SizeG, UMaterialInterface* Mat, const FVector& RotG = FVector::ZeroVector, USceneComponent* Parent = nullptr);
	UStaticMeshComponent* AddBoxVis(const FVector& PosG, const FVector& SizeG, UMaterialInterface* Mat, const FVector& RotG = FVector::ZeroVector, USceneComponent* Parent = nullptr);
	UStaticMeshComponent* AddCylVis(const FVector& PosG, float Radius, float Height, UMaterialInterface* Mat, USceneComponent* Parent = nullptr);
	UStaticMeshComponent* AddSphereVis(const FVector& PosG, float Radius, UMaterialInterface* Mat, USceneComponent* Parent = nullptr);
	UMaterialInstanceDynamic* ColorMat(const FLinearColor& C, bool bTrans = false);
	UMaterialInstanceDynamic* UnlitColor(const FLinearColor& C, float Opacity, bool bTrans);
	UMaterialInstanceDynamic* TexMat(UTexture2D* Tex, const FLinearColor& Tint, float Tile);
	UTexture2D* GetTex(const FString& Name);
	void AddCol(const FVector& CenterG, const FVector& SizeG);
	void BuildMap(int32 Variant);
	void ClearMap();
	void BuildWalls();
	void BuildCrates();
	void BuildDecor();
	void BuildSkyline();
	void BuildSite(const FString& Letter, const FVector& Center, const FLinearColor& C);
	void BuildBotVisual(FActor& A);
	void UpdateBotVisual(FActor& A, float Dt);
	void BuildPlayerViewModel();
	void ClearViewModel();
	void UpdateViewModel(float Dt, float Horiz);
	void ClearActorVisual(FActor& A);
	void DestroyAllEffects();
	UStaticMeshComponent* AddEffectMesh(UStaticMesh* Mesh, const FVector& PosG, const FVector& ScaleUE, UMaterialInstanceDynamic* MID, bool bAttachToEffects = true, bool bAddToMapComps = true);

	// ---------------- audio ----------------
	USoundBase* GetSound(const FString& Name);
	void Sfx(const FString& Name, float Vol = 1.f, float Pitch = 1.f);
	void SfxAt(const FString& Name, const FVector& PosG, const FVector& ListenerG, float Vol = 1.f);

	// ---------------- helpers ----------------
	bool IsPlaying() const { return !bPaused && (State == ECsState::Buy || State == ECsState::Live); }
	const TCHAR* StateName() const;
	FVector GetListenerPos() const;
	bool CanBuy(const FActor& A) const;
	float BuyTimeLeft() const;
	int32 GetCurrentSite(const FVector& Pos) const;
	FVector GetSiteCenter(int32 Site) const;
	FString GetInteractAction(const FActor& A) const;
	void ShowBanner(const FString& Title, const FString& Sub, float Duration = 3.f, FLinearColor Color = FLinearColor(1.f, 0.80f, 0.42f));
	void ShowHitmarker(bool bHead, bool bKill);
	void AddKillfeed(const FString& Killer, const FString& Victim, const FString& Weapon, bool bHeadshot, int32 KTeam, int32 VTeam);

	// ---------------- collision / physics ----------------
	bool ResolveHorizontal(FVector& Pos, float Radius, float Height, float StepUp = 0.35f) const;
	float ComputeSupport(const FVector& Pos, float Radius, float StepUp = 0.35f) const;
	void MoveActor(FActor& A, float Dt, float StepUp = 0.35f);
	bool TraceWorld(const FVector& A, const FVector& B, FVector& OutHit, FVector& OutNormal, float Radius = 0.f) const;
	bool TraceActors(const FVector& A, const FVector& B, const FActor* Ignore, const FActor* TeamOf, FVector& OutHit, FActor*& OutActor) const;
	bool LineOfSight(const FVector& A, const FVector& B) const;
	bool SmokeBlocks(const FVector& A, const FVector& B) const;
	bool FindPath(const FVector& From, const FVector& To, TArray<FVector>& OutPath) const;
	FIntPoint NearestOpenCell(const FVector& P) const;

	// ---------------- match flow ----------------
	void StartMatch(int32 PlayerTeam);
	void RestartMatch();
	void GoToMenu();
	void TogglePause();
	void StartRound();
	void EndRound(int32 Winner, const FString& Title, const FString& Subtitle);
	void OnActorDied(FActor& Victim, FActor* Killer, bool bHeadshot);
	void PlantBomb(FActor& A);
	void DefuseBomb(FActor& A);
	void UpdateBombVisual();
	void ClearActors();
	void SetupRoundBot(FActor& B, const FVector& Pos, int32 Team);
	void BuyLoadout(FActor& B);

	// ---------------- actor logic ----------------
	void ResetInventory(FActor& A);
	void ResetForRound(FActor& A, const FVector& Pos, int32 NewTeam = -1, bool bKeepLoadout = false);
	void Equip(FActor& A, const FString& Id);
	bool EquipLast(FActor& A);
	bool Buy(FActor& A, const FString& Id);
	void StartReload(FActor& A);
	void FinishReload(FActor& A);
	FAmmo GetAmmo(const FActor& A) const;
	void SetAmmo(FActor& A, const FAmmo& Am);
	bool TryShoot(FActor& A, const FVector& Origin, const FVector& Dir, bool bMoving, bool bCrouch);
	float CurrentSpread(const FActor& A, bool bCrouch) const;
	void MeleeSlash(FActor& A, const FVector& Origin, const FVector& Fwd);
	void DamageActor(FActor& A, float Amount, FActor* Attacker, bool bHeadshot, const FVector& FromPos);
	void Die(FActor& A, FActor* Killer, bool bHeadshot);
	void TickCsActor(FActor& A, float Dt);
	void TickPlayer(FActor& A, float Dt);
	void TickBot(FActor& A, float Dt);
	void BotAwareness(FActor& B, float Dt);
	void BotUseUtility(FActor& B, float Dt);
	FActor* BotFindTarget(FActor& B);
	FVector BotChooseGoal(FActor& B);
	void BotBombAction(FActor& B, float Dt);
	void BotEnsureLoaded(FActor& B);
	void PlayerUpdateAction(FActor& A, float Dt);
	void ToggleScope(FActor& A);
	void ThrowUtility(FActor& A, const FString& Kind);
	void ThrowGrenadeAction(FActor& A);
	FVector AimDir(const FActor& A) const;
	void CycleWeapon(FActor& A, int32 Dir);
	void CycleSpectate(int32 Dir);
	void StartSpectate(FActor* Killer);
	void SetSpectateTarget(FActor* Target, bool bZoomKiller = false);
	void ClearSpectate();

	// ---------------- effects / grenades ----------------
	FEffect* SpawnPuff(const FVector& PosG, const FLinearColor& Color, float Size, float Ttl, float Grow = 3.0f);
	void SpawnTracer(const FVector& FromG, const FVector& ToG, const FLinearColor& Color, bool bHeadshot, const FVector& Normal, bool bHitWorld, bool bHitActor);
	void SpawnBurst(const FVector& PosG, const FVector& DirG, const FLinearColor& Color, int32 Count, float Size, float Speed);
	void ThrowParticle(UStaticMesh* Mesh, const FVector& PosG, const FVector& VelG, float Ttl, const FLinearColor& Color);
	void ThrowParticleSized(UStaticMesh* Mesh, const FVector& PosG, const FVector& VelG, float Ttl, const FLinearColor& Color, const FVector& ScaleG);
	void Explosion(const FVector& PosG, float MaxDmg, float Radius, FActor* Thrower);
	void ThrowGrenade(const FVector& OriginG, const FVector& DirG, FActor* Thrower, const FString& Kind = TEXT("he"));
	void LobGrenade(FActor& Thrower, const FVector& TargetG, const FString& Kind, float Time = 1.2f);
	void Flashbang(const FVector& PosG);
	void SmokeAt(const FVector& PosG);
	void UpdateGrenades(float Dt);
	void UpdateEffects(float Dt);
	void UpdateSmokes(float Dt);
	void OnPlayerShot();
	void SpawnShell();
	void DropGun(FActor& A);

	// ---------------- HUD API ----------------
	void UpdateHudTimers(float Dt);
	void OnPlayerHurt(float Amount, FActor* Attacker, bool bHeadshot);
	bool IsTouchUi() const { return false; }
	void Activate(const FString& Id, bool bFromHud = true);
	void HandleHudClick(const FVector2D& VirtualPos);
	void HandleLmbPress();
	void HandleLmbRelease();
	void OpenBuyFromTouch();
	bool CanBuyItem(const FString& Id) const;
	void TryBuy(const FString& Id);
	bool IsItemOwned(const FString& Id) const;
	FString BuyIdForKey(const FKey& Key) const;

	// ---------------- input handlers ----------------
	void OnKeyDown(const FKey& Key);
	void OnKeyUp(const FKey& Key);
	void OnMouseDown(const FKey& Key);
	void OnMouseUp(const FKey& Key);
	void HandleEscape();
	bool IsCaptured() const;
	void ApplyInputMode();
	void UpdateCamera(float Dt);
	void UpdateMenuCamera(float Dt);
};
