#include "CsGameMode.h"

// ============================================================================
// Custom kinematic collision (axis-aligned boxes + ground plane).
// All positions/sizes are in Godot space (Y up).
// ============================================================================

bool ACsGameMode::ResolveHorizontal(FVector& Pos, float Radius, float Height, float StepUp) const
{
	bool bHit = false;
	for (int32 Iter = 0; Iter < 3; ++Iter)
	{
		for (const FColBox& B : Colliders)
		{
			if (B.Max.Y <= Pos.Y + StepUp || B.Min.Y >= Pos.Y + Height) continue;
			float CX = FMath::Clamp(Pos.X, B.Min.X, B.Max.X);
			float CZ = FMath::Clamp(Pos.Z, B.Min.Z, B.Max.Z);
			float DX = Pos.X - CX;
			float DZ = Pos.Z - CZ;
			float D2 = DX * DX + DZ * DZ;
			if (D2 >= Radius * Radius) continue;
			if (D2 > 1e-10f)
			{
				float D = FMath::Sqrt(D2);
				Pos.X += DX / D * (Radius - D);
				Pos.Z += DZ / D * (Radius - D);
			}
			else
			{
				// Centre is inside the box: push out through the closest face.
				float L = Pos.X - B.Min.X, R = B.Max.X - Pos.X;
				float F = Pos.Z - B.Min.Z, K = B.Max.Z - Pos.Z;
				float M = FMath::Min(FMath::Min(L, R), FMath::Min(F, K));
				if (M == L) Pos.X = B.Min.X - Radius;
				else if (M == R) Pos.X = B.Max.X + Radius;
				else if (M == F) Pos.Z = B.Min.Z - Radius;
				else Pos.Z = B.Max.Z + Radius;
			}
			bHit = true;
		}
	}
	return bHit;
}

float ACsGameMode::ComputeSupport(const FVector& Pos, float Radius, float StepUp) const
{
	float Support = 0.f;
	for (const FColBox& B : Colliders)
	{
		if (B.Max.Y > Pos.Y + StepUp) continue;
		float CX = FMath::Clamp(Pos.X, B.Min.X, B.Max.X);
		float CZ = FMath::Clamp(Pos.Z, B.Min.Z, B.Max.Z);
		float DX = Pos.X - CX, DZ = Pos.Z - CZ;
		if (DX * DX + DZ * DZ <= (Radius * 0.6f) * (Radius * 0.6f))
		{
			Support = FMath::Max(Support, B.Max.Y);
		}
	}
	return Support;
}

void ACsGameMode::MoveActor(FActor& A, float Dt, float StepUp)
{
	A.Vel.Y -= CsConst::GRAVITY * Dt;
	A.Pos.X += A.Vel.X * Dt;
	A.Pos.Z += A.Vel.Z * Dt;
	ResolveHorizontal(A.Pos, CsConst::ACTOR_RADIUS, CsConst::ACTOR_HEIGHT, StepUp);
	A.Pos.Y += A.Vel.Y * Dt;
	float Support = ComputeSupport(A.Pos, CsConst::ACTOR_RADIUS, StepUp);
	if (A.Pos.Y <= Support && A.Vel.Y <= 0.f)
	{
		A.Pos.Y = Support;
		A.Vel.Y = 0.f;
		A.bOnFloor = true;
	}
	else
	{
		A.bOnFloor = false;
	}
}

bool ACsGameMode::TraceWorld(const FVector& A, const FVector& B, FVector& OutHit, FVector& OutNormal, float Radius) const
{
	FVector D = B - A;
	float BestT = 1.f;
	bool bHit = false;
	FVector BestN = -D.GetSafeNormal();
	for (const FColBox& Box : Colliders)
	{
		FVector Mn = Box.Min - FVector(Radius, Radius, Radius);
		FVector Mx = Box.Max + FVector(Radius, Radius, Radius);
		float TMin = 0.f, TMax = 1.f;
		FVector N = FVector::ZeroVector;
		bool bMiss = false;
		for (int32 Ax = 0; Ax < 3; ++Ax)
		{
			float O = A[Ax], Dir = D[Ax];
			if (FMath::Abs(Dir) < 1e-8f)
			{
				if (O < Mn[Ax] || O > Mx[Ax]) { bMiss = true; break; }
			}
			else
			{
				float T1 = (Mn[Ax] - O) / Dir;
				float T2 = (Mx[Ax] - O) / Dir;
				float Sign = -1.f;
				if (T1 > T2) { Swap(T1, T2); Sign = 1.f; }
				if (T1 > TMin)
				{
					TMin = T1;
					N = FVector::ZeroVector;
					N[Ax] = Sign;
				}
				TMax = FMath::Min(TMax, T2);
				if (TMin > TMax) { bMiss = true; break; }
			}
		}
		if (!bMiss && TMin <= TMax && TMin >= 0.f && TMin < BestT)
		{
			BestT = TMin;
			BestN = N.IsNearlyZero() ? FVector(0, 1, 0) : N;
			bHit = true;
		}
	}
	// Ground plane y = 0
	if (D.Y < -1e-6f)
	{
		float T = -A.Y / D.Y;
		if (T >= 0.f && T < BestT)
		{
			BestT = T;
			BestN = FVector(0, 1, 0);
			bHit = true;
		}
	}
	if (bHit)
	{
		OutHit = A + D * BestT;
		OutNormal = BestN;
	}
	return bHit;
}

bool ACsGameMode::TraceActors(const FVector& A, const FVector& B, const FActor* Ignore, const FActor* TeamOf, FVector& OutHit, FActor*& OutActor) const
{
	FVector D = B - A;
	float BestT = 2.f;
	FActor* Best = nullptr;
	for (FActor* C : Actors)
	{
		if (!C || C == Ignore || !C->bAlive) continue;
		if (TeamOf && C->Team == TeamOf->Team) continue;
		const float R = 0.30f;
		float Ox = A.X - C->Pos.X, Oz = A.Z - C->Pos.Z;
		float dx = D.X, dz = D.Z;
		float a = dx * dx + dz * dz;
		float b = 2.f * (Ox * dx + Oz * dz);
		float c = Ox * Ox + Oz * Oz - R * R;
		float t = -1.f;
		if (c <= 0.f)
		{
			t = 0.f;
		}
		else if (a > 1e-9f)
		{
			float Disc = b * b - 4.f * a * c;
			if (Disc < 0.f) continue;
			float Sq = FMath::Sqrt(Disc);
			float T1 = (-b - Sq) / (2.f * a);
			float T2 = (-b + Sq) / (2.f * a);
			if (T1 >= 0.f && T1 <= 1.f) t = T1;
			else if (T2 >= 0.f && T2 <= 1.f) t = T2;
		}
		else
		{
			continue;
		}
		if (t < 0.f) continue;
		float HitY = A.Y + D.Y * t;
		if (HitY < C->Pos.Y || HitY > C->Pos.Y + CsConst::ACTOR_HEIGHT) continue;
		if (t < BestT)
		{
			BestT = t;
			Best = C;
		}
	}
	if (Best)
	{
		OutHit = A + D * BestT;
		OutActor = Best;
		return true;
	}
	OutActor = nullptr;
	return false;
}

bool ACsGameMode::LineOfSight(const FVector& A, const FVector& B) const
{
	FVector Hit, N;
	return !TraceWorld(A, B, Hit, N, 0.f);
}

bool ACsGameMode::SmokeBlocks(const FVector& A, const FVector& B) const
{
	FVector AB = B - A;
	float Len2 = AB.SizeSquared();
	for (const FSmoke& S : Smokes)
	{
		if (S.Scale < 0.35f) continue;
		float T = Len2 > 1e-6f ? FMath::Clamp(FVector::DotProduct(S.Pos - A, AB) / Len2, 0.f, 1.f) : 0.f;
		FVector Near = A + AB * T;
		if (FVector::Dist(Near, S.Pos) < CsConst::SMOKE_RADIUS * S.Scale) return true;
	}
	return false;
}

FIntPoint ACsGameMode::NearestOpenCell(const FVector& P) const
{
	FIntPoint C = WorldToCell(P);
	if (Nav.Contains(C)) return C;
	FIntPoint Best = C;
	float BestD = FLT_MAX;
	for (const auto& KV : Nav)
	{
		float D = FVector::DistSquared(CellToWorld(KV.Key.X, KV.Key.Y), P);
		if (D < BestD) { BestD = D; Best = KV.Key; }
	}
	return Best;
}

bool ACsGameMode::FindPath(const FVector& From, const FVector& To, TArray<FVector>& OutPath) const
{
	OutPath.Reset();
	FIntPoint Start = NearestOpenCell(From);
	FIntPoint Goal = NearestOpenCell(To);
	auto Heur = [&](const FIntPoint& P) { return (float)(FMath::Abs(Goal.X - P.X) + FMath::Abs(Goal.Y - P.Y)); };
	if (Start == Goal)
	{
		OutPath.Add(CellToWorld(Goal.X, Goal.Y));
		OutPath.Add(FVector(To.X, 0.f, To.Z));
		return true;
	}
	TArray<FIntPoint> Open;
	Open.Add(Start);
	TMap<FIntPoint, FIntPoint> CameFrom;
	TMap<FIntPoint, float> GScore;
	TMap<FIntPoint, float> FScore;
	GScore.Add(Start, 0.f);
	FScore.Add(Start, Heur(Start));
	while (Open.Num() > 0)
	{
		int32 BestIdx = 0;
		float BestF = FScore.FindRef(Open[0]);
		for (int32 k = 1; k < Open.Num(); ++k)
		{
			float F = FScore.FindRef(Open[k]);
			if (F < BestF) { BestF = F; BestIdx = k; }
		}
		FIntPoint Cur = Open[BestIdx];
		Open.RemoveAt(BestIdx);
		if (Cur == Goal)
		{
			TArray<FIntPoint> Chain;
			FIntPoint C = Cur;
			while (const FIntPoint* FromCell = CameFrom.Find(C))
			{
				Chain.Insert(C, 0);
				C = *FromCell;
			}
			Chain.Insert(Start, 0);
			for (const FIntPoint& S : Chain) OutPath.Add(CellToWorld(S.X, S.Y));
			OutPath.Add(FVector(To.X, 0.f, To.Z));
			return true;
		}
		if (const TArray<FIntPoint>* Nbs = Nav.Find(Cur))
		{
			for (const FIntPoint& Nb : *Nbs)
			{
				float Tent = GScore.FindRef(Cur) + 1.f;
				const float* Known = GScore.Find(Nb);
				if (!Known || Tent < *Known)
				{
					CameFrom.Add(Nb, Cur);
					GScore.Add(Nb, Tent);
					FScore.Add(Nb, Tent + Heur(Nb));
					if (!Open.Contains(Nb)) Open.Add(Nb);
				}
			}
		}
	}
	OutPath.Add(FVector(To.X, 0.f, To.Z));
	return false;
}
