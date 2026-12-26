#pragma once

#include "CoreMinimal.h"

// ============================================================================
// Core data for the Counter-Strike: Mini port.
// Gameplay logic is written in "Godot space": X = right, Y = up, Z = depth.
// ToUE() converts Godot metres to Unreal centimetres: (X, Z, Y) with Z up, Y = Godot Z.
// ============================================================================

inline FVector ToUE(const FVector& G) { return FVector(G.X, G.Z, G.Y) * 100.f; }
inline FVector FromUE(const FVector& U) { return FVector(U.X, U.Z, U.Y) / 100.f; }

namespace CsConst
{
	constexpr float CELL = 3.0f;
	constexpr int32 GRID_W = 24;
	constexpr int32 GRID_H = 22;
	constexpr float WALL_H = 4.6f;
	constexpr float OUTER_H = 8.4f;

	constexpr float EYE_H = 1.58f;
	constexpr float HEAD_THRESHOLD = 1.50f;
	constexpr float MOVE_SPEED = 6.2f;
	constexpr float WALK_SPEED = 3.1f;
	constexpr float GRAVITY = 22.0f;
	constexpr float SMOKE_RADIUS = 3.2f;
	constexpr float ACTOR_RADIUS = 0.32f;
	constexpr float ACTOR_HEIGHT = 1.78f;

	constexpr int32 WIN_ROUNDS = 5;
	constexpr float ROUND_TIME = 105.0f;
	constexpr float BUY_TIME = 8.0f;
	constexpr float FREEZE_END = 20.0f;
	constexpr float BOMB_TIME = 40.0f;
}

struct FWeaponDef
{
	FString Id;
	FString Name;
	FString Parody;
	int32 Price = 0;
	int32 Slot = 3;
	float Damage = 0.f;
	float HeadMult = 1.f;
	float Caps = 0.f;
	float Rpm = 100.f;
	int32 Mag = 0;
	int32 Reserve = 0;
	float Reload = 0.f;
	float Spread = 0.f;
	float MoveSpread = 0.f;
	float Recoil = 0.f;
	bool bAuto = false;
	float Range = 0.f;
	FString Sound;
	bool bScope = false;
	FLinearColor Color = FLinearColor::White;
};

const FWeaponDef& WDef(const FString& Id);
const TArray<FString>& AllWeaponIds();

struct FAmmo
{
	int32 Mag = 0;
	int32 Reserve = 0;
};

// Returns Godot-space cell centre for grid cell (i, j).
inline FVector CellToWorld(int32 i, int32 j)
{
	return FVector((i - 11.5f) * CsConst::CELL, 0.f, (j - 10.5f) * CsConst::CELL);
}

inline FIntPoint WorldToCell(const FVector& P)
{
	return FIntPoint(FMath::RoundToInt(P.X / CsConst::CELL + 11.5f), FMath::RoundToInt(P.Z / CsConst::CELL + 10.5f));
}
