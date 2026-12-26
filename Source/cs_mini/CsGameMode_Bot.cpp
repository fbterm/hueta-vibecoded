#include "CsGameMode.h"

static float LerpAngleRad(float Cur, float Target, float Alpha)
{
	return Cur + FMath::FindDeltaAngleRadians(Cur, Target) * FMath::Clamp(Alpha, 0.f, 1.f);
}

void ACsGameMode::BotEnsureLoaded(FActor& B)
{
	const FWeaponDef& D = WDef(B.Current);
	if (D.Name == TEXT("Knife") || B.ReloadTimer > 0.f) return;
	FAmmo Am = GetAmmo(B);
	if (Am.Mag > 0) return;
	if (Am.Reserve > 0)
	{
		StartReload(B);
		return;
	}
	if (B.Current != B.Secondary && B.Secondary != TEXT(""))
	{
		const FAmmo* Sec = B.Ammo.Find(B.Secondary);
		if (Sec && Sec->Mag > 0)
		{
			Equip(B, B.Secondary);
			return;
		}
	}
	if (B.Current != TEXT("knife")) Equip(B, TEXT("knife"));
}

FActor* ACsGameMode::BotFindTarget(FActor& B)
{
	if (B.BlindTimer > 0.f) return nullptr;
	FActor* Best = nullptr;
	float BestD = 42.f;
	const FVector Eye = B.Pos + FVector(0.f, CsConst::EYE_H, 0.f);
	const float SY = FMath::Sin(B.Yaw), CY = FMath::Cos(B.Yaw);
	const FVector Fwd(-SY, 0.f, -CY);
	for (FActor* A : Actors)
	{
		if (!A || A == &B || !A->bAlive || A->Team == B.Team) continue;
		const float D = FVector::Dist(B.Pos, A->Pos);
		if (D >= BestD) continue;
		const FVector AEye = A->Pos + FVector(0.f, CsConst::EYE_H, 0.f);
		const FVector Dir = (AEye - Eye).GetSafeNormal();
		if (FVector::DotProduct(Fwd, Dir) < -0.25f) continue;
		if (LineOfSight(Eye, AEye) && !SmokeBlocks(Eye, AEye))
		{
			Best = A;
			BestD = D;
		}
	}
	return Best;
}

FVector ACsGameMode::BotChooseGoal(FActor& B)
{
	if (B.Team == 1)
	{
		if (bBombPlanted) return BombPosition + FVector(1.5f, 0.f, 1.0f);
		if (BombCarrier == &B) return B.AssignedSite == 0 ? SiteA : SiteB;
		if (bBombDropped) return BombPosition;
		if (BombCarrier) return BombCarrier->Pos + FVector(FMath::FRandRange(-2.f, 2.f), 0.f, FMath::FRandRange(-2.f, 2.f));
		return B.AssignedSite == 0 ? SiteA : SiteB;
	}
	if (bBombPlanted) return BombPosition;
	int32 CarrierSite = (BombCarrier && !BombCarrier->bPlayer) ? BombCarrier->AssignedSite : 0;
	if (BombCarrier && State == ECsState::Live && B.AssignedSite == (CarrierSite == 0 ? 1 : 0))
	{
		return B.AssignedSite == 0 ? SiteA : SiteB;
	}
	const FVector Site = B.AssignedSite == 0 ? SiteA : SiteB;
	const float Off = B.AssignedSite == 1 ? FMath::FRandRange(-2.f, 2.f) : 2.0f;
	return Site + FVector(Off, 0.f, 2.0f);
}

void ACsGameMode::BotBombAction(FActor& B, float Dt)
{
	if (B.Team == 1)
	{
		if (BombCarrier == &B && !bBombPlanted)
		{
			const int32 Site = GetCurrentSite(B.Pos);
			if (Site != -1 && FVector::Dist(B.Pos, GetSiteCenter(Site)) < 3.8f)
			{
				B.ActionTimer += Dt;
				if (B.ActionTimer >= 3.f)
				{
					B.ActionTimer = 0.f;
					PlantBomb(B);
				}
				return;
			}
		}
		B.ActionTimer = FMath::Max(0.f, B.ActionTimer - Dt * 2.f);
		return;
	}
	if (bBombPlanted)
	{
		if (FVector::Dist(B.Pos, BombPosition) < 2.2f)
		{
			B.ActionTimer += Dt;
			if (B.ActionTimer >= 5.f)
			{
				B.ActionTimer = 0.f;
				DefuseBomb(B);
			}
			return;
		}
		B.ActionTimer = FMath::Max(0.f, B.ActionTimer - Dt);
	}
	else
	{
		B.ActionTimer = FMath::Max(0.f, B.ActionTimer - Dt * 2.f);
	}
}

void ACsGameMode::BotAwareness(FActor& B, float Dt)
{
	B.Alert = FMath::Max(0.f, B.Alert - Dt);
	if (!B.Target)
	{
		B.Unseen += Dt;
		B.Track = 0.f;
		return;
	}
	if (B.Target != B.Seen || B.Unseen > 1.2f)
	{
		B.React = FMath::FRandRange(0.28f, 0.55f) / FMath::Max(0.1f, B.Skill);
		if (B.Alert > 0.f) B.React *= 0.5f;
		B.Track = 0.f;
	}
	B.Seen = B.Target;
	B.Unseen = 0.f;
	B.Track += Dt;
	B.React = FMath::Max(0.f, B.React - Dt);
}

void ACsGameMode::BotUseUtility(FActor& B, float Dt)
{
	B.UtilCooldown -= Dt;
	if (B.UtilCooldown > 0.f || B.BlindTimer > 0.f || State != ECsState::Live) return;
	B.UtilCooldown = 1.f;
	if (B.Target)
	{
		const float D = FVector::Dist(B.Pos, B.Target->Pos);
		if (D < 9.f || D > 24.f || FMath::FRand() > 0.18f * B.Skill) return;
		if (B.Grenades > 0)
		{
			B.Grenades--;
			LobGrenade(B, B.Target->Pos + FVector(0.f, 0.3f, 0.f), TEXT("he"), 1.1f);
		}
		else if (B.Flashes > 0)
		{
			B.Flashes--;
			LobGrenade(B, B.Target->Pos + FVector(0.f, 2.2f, 0.f), TEXT("flash"), 0.9f);
		}
		else
		{
			return;
		}
		B.UtilCooldown = 8.f;
	}
	else if (B.Team == 1 && B.Smokes > 0 && !bBombPlanted)
	{
		const FVector Site = B.AssignedSite == 0 ? SiteA : SiteB;
		const float D = FVector::Dist(B.Pos, Site);
		if (D > 10.f && D < 22.f && FMath::FRand() < 0.25f)
		{
			B.Smokes--;
			LobGrenade(B, FMath::Lerp(B.Pos, Site, 0.7f), TEXT("smoke"), 1.4f);
			B.UtilCooldown = 10.f;
		}
	}
}

void ACsGameMode::TickBot(FActor& B, float Dt)
{
	if (!B.bAlive || !(State == ECsState::Buy || State == ECsState::Live)) return;
	if (B.Skill <= 0.f) B.Skill = FMath::FRandRange(0.8f, 1.15f);
	BotEnsureLoaded(B);

	if (State == ECsState::Buy)
	{
		B.AimPitchTarget = 0.f;
		B.Vel.X = 0.f; B.Vel.Z = 0.f;
		MoveActor(B, Dt);
		UpdateBotVisual(B, Dt);
		return;
	}

	B.Target = BotFindTarget(B);
	BotUseUtility(B, Dt);
	BotAwareness(B, Dt);
	bool bMoving = false;

	if (B.Target)
	{
		B.AlertPos = B.Target->Pos;
		B.Alert = 3.0f - 0.8f;
		const FVector Eye = B.Pos + FVector(0.f, CsConst::EYE_H, 0.f);
		const FVector To = B.Target->Pos + FVector(0.f, 1.22f, 0.f) - Eye;
		const float DistTo = To.Size();
		const FVector Aim = To.GetSafeNormal();
		B.AimPitchTarget = FMath::Clamp(FMath::Asin(FMath::Clamp(Aim.Y, -1.f, 1.f)), -0.5f, 0.5f);
		const float WantYaw = FMath::Atan2(-Aim.X, -Aim.Z);
		B.Yaw = LerpAngleRad(B.Yaw, WantYaw, Dt * 11.f);
		B.StrafeTimer -= Dt;
		if (B.StrafeTimer <= 0.f)
		{
			B.StrafeTimer = FMath::FRandRange(0.45f, 1.3f);
			if (FMath::FRand() < 0.6f) B.StrafeDir = -B.StrafeDir;
		}
		const float SY = FMath::Sin(B.Yaw), CY = FMath::Cos(B.Yaw);
		const FVector Fwd(-SY, 0.f, -CY);
		const FVector Right(CY, 0.f, -SY);
		FVector Wish = Right * B.StrafeDir * 2.6f + Fwd * (DistTo > 14.f ? 1.6f : -0.8f);
		FVector FlatAim(Aim.X, 0.f, Aim.Z);
		FlatAim = FlatAim.GetSafeNormal();
		if (B.Current == TEXT("knife") && DistTo > 2.2f) Wish = FlatAim * CsConst::MOVE_SPEED;
		else if (B.Current == TEXT("knife")) Wish = FVector::ZeroVector;
		const bool bOnBomb = B.Team == 0 && bBombPlanted && FVector::Dist(B.Pos, BombPosition) < 2.2f;
		const bool bPlanting = B.Team == 1 && BombCarrier == &B && !bBombPlanted && GetCurrentSite(B.Pos) != -1
			&& FVector::Dist(B.Pos, GetSiteCenter(GetCurrentSite(B.Pos))) < 3.8f;
		if (bOnBomb || bPlanting) Wish = FVector::ZeroVector;
		B.Vel.X = FMath::Lerp(B.Vel.X, Wish.X, FMath::Clamp(Dt * 9.f, 0.f, 1.f));
		B.Vel.Z = FMath::Lerp(B.Vel.Z, Wish.Z, FMath::Clamp(Dt * 9.f, 0.f, 1.f));
		if (!bOnBomb && !bPlanting) B.ActionTimer = 0.f;

		float Err = FMath::Clamp(DistTo * 0.0013f, 0.007f, 0.052f) / FMath::Max(0.1f, B.Skill);
		Err *= FMath::Lerp(2.4f, 1.0f, FMath::Clamp(B.Track / 1.1f, 0.f, 1.f));
		const FVector ShootDir = (Aim + FVector(FMath::FRandRange(-Err, Err), FMath::FRandRange(-Err, Err), FMath::FRandRange(-Err, Err))).GetSafeNormal();
		if (!(bOnBomb || bPlanting) && B.React <= 0.f)
		{
			if (TryShoot(B, Eye, ShootDir, true, false))
			{
				B.FireTimer += FMath::FRandRange(0.08f, 0.22f);
				B.RecoilKick += 0.3f;
			}
		}
	}
	else
	{
		B.AimPitchTarget = 0.f;
		const FWeaponDef& D = WDef(B.Current);
		if (D.Name != TEXT("Knife") && B.ReloadTimer <= 0.f)
		{
			const FAmmo Am = GetAmmo(B);
			if (Am.Mag > 0 && Am.Mag < D.Mag / 2 && Am.Reserve > 0) StartReload(B);
		}
		B.Goal = BotChooseGoal(B);
		const bool bBusy = BombCarrier == &B || (B.Team == 0 && bBombPlanted);
		if (B.Alert > 0.f && !bBusy) B.Goal = B.AlertPos;
		B.RepathTimer -= Dt;
		if (B.RepathTimer <= 0.f || B.Path.Num() == 0)
		{
			B.RepathTimer = FMath::FRandRange(0.55f, 0.9f);
			FindPath(B.Pos, B.Goal, B.Path);
			B.PathIdx = 0;
		}
		if (B.PathIdx < B.Path.Num())
		{
			const FVector Wp = B.Path[B.PathIdx];
			const FVector Flat(Wp.X - B.Pos.X, 0.f, Wp.Z - B.Pos.Z);
			if (Flat.Size() < 0.85f)
			{
				B.PathIdx++;
			}
			else
			{
				const FVector Dir = Flat.GetSafeNormal();
				float WantYaw = FMath::Atan2(-Dir.X, -Dir.Z);
				if (B.Alert > 3.0f - 0.8f) WantYaw = FMath::Atan2(B.Pos.X - B.AlertPos.X, B.Pos.Z - B.AlertPos.Z);
				B.Yaw = LerpAngleRad(B.Yaw, WantYaw, Dt * 8.f);
				B.Vel.X = FMath::Lerp(B.Vel.X, Dir.X * CsConst::MOVE_SPEED * 0.82f, FMath::Clamp(Dt * 9.f, 0.f, 1.f));
				B.Vel.Z = FMath::Lerp(B.Vel.Z, Dir.Z * CsConst::MOVE_SPEED * 0.82f, FMath::Clamp(Dt * 9.f, 0.f, 1.f));
				bMoving = true;
			}
		}
		else
		{
			B.Vel.X = FMath::Lerp(B.Vel.X, 0.f, FMath::Clamp(Dt * 9.f, 0.f, 1.f));
			B.Vel.Z = FMath::Lerp(B.Vel.Z, 0.f, FMath::Clamp(Dt * 9.f, 0.f, 1.f));
		}
	}

	// Simple unstuck nudge. Threshold is a minimum speed (0.8 m/s) scaled by Dt,
	// otherwise at 240+ FPS even a moving bot covers <0.02m per frame and looks stuck.
	if (FVector::Dist(B.LastPos, B.Pos) < 0.8f * Dt && bMoving)
	{
		B.StuckTimer += Dt;
		if (B.StuckTimer > 0.45f)
		{
			B.StuckTimer = 0.f;
			FindPath(B.Pos, B.Goal, B.Path);
			B.PathIdx = 0;
			B.Vel.X += FMath::FRandRange(-3.f, 3.f);
			B.Vel.Z += FMath::FRandRange(-3.f, 3.f);
		}
	}
	else
	{
		B.StuckTimer = 0.f;
	}
	B.LastPos = B.Pos;

	MoveActor(B, Dt);
	BotBombAction(B, Dt);
	UpdateBotVisual(B, Dt);
}
