#include "CsGameMode.h"
#include "Components/StaticMeshComponent.h"
#include "Components/SceneComponent.h"
#include "Materials/MaterialInstanceDynamic.h"

void CsDestroyTree(USceneComponent* C)
{
	if (!C || !IsValid(C)) return;
	TArray<USceneComponent*> Kids;
	C->GetChildrenComponents(true, Kids);
	for (USceneComponent* K : Kids) if (K && IsValid(K)) K->DestroyComponent();
	C->DestroyComponent();
}

UStaticMeshComponent* ACsGameMode::AddEffectMesh(UStaticMesh* Mesh, const FVector& PosG, const FVector& ScaleUE, UMaterialInstanceDynamic* MID, bool bAttachToEffects, bool bAddToMapComps)
{
	if (!Mesh) return nullptr;
	UStaticMeshComponent* C = NewObject<UStaticMeshComponent>(this);
	C->SetMobility(EComponentMobility::Movable);
	C->SetStaticMesh(Mesh);
	if (MID) C->SetMaterial(0, MID);
	C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	C->SetCastShadow(false);
	USceneComponent* Parent = (bAttachToEffects && EffectsRoot) ? (USceneComponent*)EffectsRoot.Get() : (USceneComponent*)Root.Get();
	C->AttachToComponent(Parent, FAttachmentTransformRules::KeepRelativeTransform);
	C->SetRelativeLocation(ToUE(PosG));
	C->SetRelativeScale3D(ScaleUE);
	C->RegisterComponent();
	return C;
}

FEffect* ACsGameMode::SpawnPuff(const FVector& PosG, const FLinearColor& Color, float Size, float Ttl, float Grow)
{
	UMaterialInstanceDynamic* MID = ColorMat(FLinearColor(Color.R, Color.G, Color.B, Color.A), true);
	FVector Scale(Size);
	UStaticMeshComponent* C = AddEffectMesh(SphereMesh, PosG, Scale * 0.7f, MID);
	if (!C) return nullptr;
	FEffect E;
	E.Comp = C; E.MID = MID; E.Ttl = Ttl; E.MaxTtl = Ttl; E.Kind = TEXT("puff");
	E.Alpha0 = Color.A; E.Grow = Grow; E.Scale0 = Scale; E.Start = PosG;
	Effects.Add(E);
	return &Effects.Last();
}

void ACsGameMode::SpawnTracer(const FVector& FromG, const FVector& ToG, const FLinearColor& Color, bool bHeadshot, const FVector& Normal, bool bHitWorld, bool bHitActor)
{
	const float Dist = FVector::Dist(FromG, ToG);
	if (Dist < 0.2f) return;
	const FVector FromUE = ToUE(FromG), ToUEv = ToUE(ToG);
	const FVector MidG = (FromG + ToG) * 0.5f;
	const FRotator Rot = (ToUEv - FromUE).GetSafeNormal().Rotation();
	UMaterialInstanceDynamic* TM = UnlitColor(FLinearColor(FMath::Min(1.f, Color.R * 1.4f), FMath::Min(1.f, Color.G * 1.4f), FMath::Min(1.f, Color.B * 1.4f)), 1.f, false);
	FVector Scale(Dist, 0.035f, 0.035f);
	UStaticMeshComponent* C = AddEffectMesh(CubeMesh, MidG, Scale, TM);
	if (C)
	{
		C->SetRelativeRotation(Rot);
		FEffect E; E.Comp = C; E.MID = TM; E.Ttl = 0.07f; E.MaxTtl = 0.07f; E.Kind = TEXT("tracer"); E.Scale0 = Scale;
		Effects.Add(E);
	}
	// Muzzle spark.
	{
		UMaterialInstanceDynamic* SM = UnlitColor(Color, 1.f, false);
		FVector SS(0.14f, 0.14f, 0.14f);
		UStaticMeshComponent* SC = AddEffectMesh(SphereMesh, FromG, SS, SM);
		if (SC)
		{
			FEffect E; E.Comp = SC; E.MID = SM; E.Ttl = 0.05f; E.MaxTtl = 0.05f; E.Kind = TEXT("spark"); E.Scale0 = SS;
			Effects.Add(E);
		}
	}

	if (bHitActor && Settings.bEffects)
	{
		SpawnPuff(ToG, FLinearColor(0.55f, 0.02f, 0.02f, 0.8f), 0.14f, 0.22f, 2.8f);
		SpawnBurst(ToG, (ToG - FromG).GetSafeNormal() * 0.6f, FLinearColor(0.4f, 0.01f, 0.01f, 1.f), bHeadshot ? 8 : 4, 0.014f, 2.4f);
		if (bHeadshot)
		{
			SpawnPuff(ToG, FLinearColor(0.85f, 0.12f, 0.08f, 0.85f), 0.30f, 0.30f, 2.6f);
			SpawnPuff(ToG, FLinearColor(0.55f, 0.05f, 0.05f, 0.75f), 0.16f, 0.22f, 2.2f);
		}
		else
		{
			SpawnPuff(ToG, FLinearColor(0.65f, 0.10f, 0.07f, 0.65f), 0.18f, 0.20f, 2.2f);
		}
	}

	if (bHitWorld && Settings.bEffects)
	{
		const FVector N = Normal.SizeSquared() > 0.001f ? Normal.GetSafeNormal() : FVector(0.f, 1.f, 0.f);
		SpawnPuff(ToG + N * 0.06f, FLinearColor(0.82f, 0.74f, 0.60f, 0.55f), 0.22f, 0.28f, 3.4f);
		SpawnPuff(ToG + N * 0.03f, FLinearColor(1.0f, 0.78f, 0.42f, 0.9f), 0.075f, 0.09f, 1.6f);
		SpawnBurst(ToG + N * 0.02f, N, FLinearColor(1.0f, 0.7f, 0.3f, 1.f), 5, 0.008f, 3.5f);
	}
}

void ACsGameMode::SpawnBurst(const FVector& PosG, const FVector& DirG, const FLinearColor& Color, int32 Count, float Size, float Speed)
{
	for (int32 i = 0; i < Count; ++i)
	{
		const FVector Spread(FMath::FRandRange(-1.f, 1.f), FMath::FRandRange(-0.5f, 1.f), FMath::FRandRange(-1.f, 1.f));
		const FVector Vel = (DirG + Spread * 0.7f) * Speed * FMath::FRandRange(0.5f, 1.0f);
		const float S = Size;
		ThrowParticleSized(CubeMesh, PosG, Vel, FMath::FRandRange(0.2f, 0.4f), Color, FVector(S, S, S * 2.5f));
	}
}

void ACsGameMode::ThrowParticle(UStaticMesh* Mesh, const FVector& PosG, const FVector& VelG, float Ttl, const FLinearColor& Color)
{
	ThrowParticleSized(Mesh, PosG, VelG, Ttl, Color, FVector(0.04f, 0.04f, 0.04f));
}

void ACsGameMode::ThrowParticleSized(UStaticMesh* Mesh, const FVector& PosG, const FVector& VelG, float Ttl, const FLinearColor& Color, const FVector& ScaleG)
{
	UMaterialInstanceDynamic* MID = ColorMat(FLinearColor(Color.R, Color.G, Color.B, Color.A), true);
	FVector ScaleUE(ScaleG.X, ScaleG.Z, ScaleG.Y);
	UStaticMeshComponent* C = AddEffectMesh(Mesh, PosG, ScaleUE, MID);
	if (!C) return;
	FEffect E;
	E.Comp = C; E.MID = MID; E.Ttl = Ttl; E.MaxTtl = Ttl; E.Kind = TEXT("particle");
	E.bBallistic = true; E.Start = PosG; E.Vel = VelG;
	E.Spin = FVector(FMath::FRandRange(-9.f, 9.f), FMath::FRandRange(-9.f, 9.f), FMath::FRandRange(-9.f, 9.f));
	E.Scale0 = ScaleUE;
	Effects.Add(E);
}

void ACsGameMode::Explosion(const FVector& PosG, float MaxDmg, float Radius, FActor* Thrower)
{
	SfxAt(TEXT("explosion"), PosG, GetListenerPos(), 1.f);
	UMaterialInstanceDynamic* MID = ColorMat(FLinearColor(1.f, 0.5f, 0.12f, 0.85f), true);
	FVector Scale(2.0f, 2.0f, 2.0f);
	UStaticMeshComponent* C = AddEffectMesh(SphereMesh, PosG, Scale, MID);
	if (C)
	{
		FEffect E; E.Comp = C; E.MID = MID; E.Ttl = 0.42f; E.MaxTtl = 0.42f; E.Kind = TEXT("boom"); E.Scale0 = Scale;
		Effects.Add(E);
	}
	if (Settings.bEffects)
	{
		SpawnPuff(PosG + FVector(0.f, 0.6f, 0.f), FLinearColor(0.22f, 0.20f, 0.18f, 0.55f), 1.4f, 0.9f, 3.6f);
	}
	// Damage snapshot (copy array: TakeDamage may kill actors but doesn't modify Actors).
	TArray<FActor*> Snapshot = Actors;
	for (FActor* A : Snapshot)
	{
		if (!A || !A->bAlive) continue;
		const float D = FVector::Dist(A->Pos, PosG);
		if (D < Radius)
		{
			DamageActor(*A, MaxDmg * (1.f - D / Radius), Thrower, false, PosG);
		}
	}
}

void ACsGameMode::ThrowGrenade(const FVector& OriginG, const FVector& DirG, FActor* Thrower, const FString& Kind)
{
	USceneComponent* RootC = NewObject<USceneComponent>(this);
	RootC->SetMobility(EComponentMobility::Movable);
	RootC->AttachToComponent(EffectsRoot, FAttachmentTransformRules::KeepRelativeTransform);
	RootC->SetRelativeLocation(ToUE(OriginG));
	RootC->RegisterComponent();

	FLinearColor Col(0.22f, 0.30f, 0.20f);
	if (Kind == TEXT("flash")) Col = FLinearColor(0.75f, 0.77f, 0.80f);
	else if (Kind == TEXT("smoke")) Col = FLinearColor(0.25f, 0.30f, 0.42f);
	UMaterialInstanceDynamic* MID = ColorMat(Col);
	UStaticMeshComponent* Body = AddEffectMesh(SphereMesh, FVector::ZeroVector, FVector(0.17f, 0.17f, 0.21f), MID, true);
	if (Body) Body->AttachToComponent(RootC, FAttachmentTransformRules::KeepRelativeTransform);
	UMaterialInstanceDynamic* Band = ColorMat(FLinearColor(0.55f, 0.52f, 0.30f));
	UStaticMeshComponent* Cap = AddEffectMesh(CylinderMesh, FVector(0.f, 0.105f, 0.f), FVector(0.10f, 0.10f, 0.05f), Band, true);
	if (Cap) Cap->AttachToComponent(RootC, FAttachmentTransformRules::KeepRelativeTransform);

	FGrenade G;
	G.Comp = RootC; G.Pos = OriginG; G.Vel = DirG * 17.f + FVector(0.f, 4.f, 0.f);
	G.Ttl = 1.75f; G.Owner = Thrower; G.Type = Kind;
	Grenades.Add(G);
}

void ACsGameMode::LobGrenade(FActor& Thrower, const FVector& TargetG, const FString& Kind, float Time)
{
	const FVector Origin = Thrower.Pos + FVector(0.f, CsConst::EYE_H, 0.f);
	FVector Vel = (TargetG - Origin) / FMath::Max(0.05f, Time);
	Vel.Y += 10.f * Time;
	ThrowGrenade(Origin, Vel.GetSafeNormal(), &Thrower, Kind);
	if (Grenades.Num() > 0)
	{
		Grenades.Last().Vel = Vel;
		Grenades.Last().Ttl = Time + 0.15f;
	}
}

void ACsGameMode::Flashbang(const FVector& PosG)
{
	SfxAt(TEXT("explosion"), PosG, GetListenerPos(), 0.6f);
	SpawnPuff(PosG, FLinearColor(1.f, 1.f, 1.f, 0.95f), 0.6f, 0.15f, 4.0f);
	TArray<FActor*> Snapshot = Actors;
	for (FActor* A : Snapshot)
	{
		if (!A || !A->bAlive) continue;
		const FVector Eye = A->Pos + FVector(0.f, CsConst::EYE_H, 0.f);
		const FVector To = PosG - Eye;
		if (To.Size() > 28.f) continue;
		if (!LineOfSight(Eye, PosG) || SmokeBlocks(Eye, PosG)) continue;
		const FVector Fwd = AimDir(*A);
		const float Time = FVector::DotProduct(Fwd, To.GetSafeNormal()) > 0.3f ? 2.8f : 0.7f;
		A->BlindTimer = Time;
		if (A == Player)
		{
			FlashDuration = FMath::Max(FlashDuration, Time);
			FlashAlpha = FMath::Min(FlashDuration, 1.f);
		}
	}
}

void ACsGameMode::SmokeAt(const FVector& PosG)
{
	USceneComponent* RootC = NewObject<USceneComponent>(this);
	RootC->SetMobility(EComponentMobility::Movable);
	RootC->AttachToComponent(EffectsRoot, FAttachmentTransformRules::KeepRelativeTransform);
	RootC->SetRelativeLocation(ToUE(PosG + FVector(0.f, 1.3f, 0.f)));
	RootC->SetRelativeScale3D(FVector(0.1f));
	RootC->RegisterComponent();

	UMaterialInstanceDynamic* MID = ColorMat(FLinearColor(0.72f, 0.72f, 0.74f, 0.62f), true);
	MID->SetScalarParameterValue(TEXT("Opacity"), 0.62f);
	for (int32 i = 0; i < 26; ++i)
	{
		const FVector Off(FMath::FRandRange(-1.f, 1.f), FMath::FRandRange(-0.5f, 0.6f), FMath::FRandRange(-1.f, 1.f));
		const FVector OffM = Off * 2.2f;
		const float R = FMath::FRandRange(0.9f, 1.4f);
		UStaticMeshComponent* Ball = NewObject<UStaticMeshComponent>(this);
		Ball->SetMobility(EComponentMobility::Movable);
		Ball->SetStaticMesh(SphereMesh);
		Ball->SetMaterial(0, MID);
		Ball->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		Ball->SetCastShadow(false);
		Ball->AttachToComponent(RootC, FAttachmentTransformRules::KeepRelativeTransform);
		Ball->SetRelativeLocation(ToUE(OffM));
		Ball->SetRelativeScale3D(FVector(R * 2.f));
		Ball->RegisterComponent();
	}
	FSmoke S;
	S.Comp = RootC; S.Pos = PosG + FVector(0.f, 1.3f, 0.f); S.Scale = 0.1f; S.Age = 0.f;
	Smokes.Add(S);
}

void ACsGameMode::UpdateGrenades(float Dt)
{
	for (int32 i = Grenades.Num() - 1; i >= 0; --i)
	{
		FGrenade& G = Grenades[i];
		G.Ttl -= Dt;
		G.Vel.Y -= 20.f * Dt;
		FVector Next = G.Pos + G.Vel * Dt;
		if (Next.Y < 0.12f)
		{
			Next.Y = 0.12f;
			G.Vel.Y = FMath::Abs(G.Vel.Y) * 0.42f;
			G.Vel.X *= 0.72f;
			G.Vel.Z *= 0.72f;
		}
		FVector Hit, N;
		if (TraceWorld(G.Pos, Next, Hit, N, 0.f) && FMath::Abs(N.Y) < 0.7f)
		{
			G.Vel = G.Vel.MirrorByVector(N) * 0.45f;
			Next = Hit + N * 0.1f;
		}
		G.Pos = Next;
		if (G.Comp)
		{
			G.Comp->SetRelativeLocation(ToUE(G.Pos));
			G.Comp->AddLocalRotation(FRotator(FMath::RadiansToDegrees(Dt * 6.f), 0.f, 0.f));
		}
		if (G.Ttl <= 0.f)
		{
			const FVector P = Next;
			FActor* Owner = G.Owner;
			const FString Type = G.Type;
			CsDestroyTree(G.Comp);
			Grenades.RemoveAt(i);
			if (Type == TEXT("flash")) Flashbang(P + FVector(0.f, 0.4f, 0.f));
			else if (Type == TEXT("smoke")) SmokeAt(P);
			else Explosion(P, 95.f, 7.5f, Owner);
		}
	}
}

void ACsGameMode::UpdateSmokes(float Dt)
{
	const float GrowT = 0.8f, HoldT = 14.f, FadeT = 1.2f;
	for (int32 i = Smokes.Num() - 1; i >= 0; --i)
	{
		FSmoke& S = Smokes[i];
		S.Age += Dt;
		float Sc = 1.f;
		bool bDone = false;
		if (S.Age < GrowT)
		{
			const float t = S.Age / GrowT;
			Sc = 0.1f + 0.9f * (1.f - FMath::Pow(1.f - t, 3.f));
		}
		else if (S.Age < GrowT + HoldT) Sc = 1.f;
		else if (S.Age < GrowT + HoldT + FadeT)
		{
			const float t = (S.Age - GrowT - HoldT) / FadeT;
			Sc = FMath::Max(0.01f, 1.f - t);
		}
		else bDone = true;
		if (bDone)
		{
			CsDestroyTree(S.Comp);
			Smokes.RemoveAt(i);
			continue;
		}
		S.Scale = Sc;
		if (S.Comp) S.Comp->SetRelativeScale3D(FVector(Sc));
	}
}

void ACsGameMode::UpdateEffects(float Dt)
{
	for (int32 i = Effects.Num() - 1; i >= 0; --i)
	{
		FEffect& E = Effects[i];
		E.Ttl -= Dt;
		if (E.Ttl <= 0.f)
		{
			if (E.Comp) E.Comp->DestroyComponent();
			Effects.RemoveAt(i);
			continue;
		}
		if (!E.Comp) continue;
		if (E.Kind == TEXT("boom"))
		{
			const float t = 1.f - E.Ttl / FMath::Max(0.001f, E.MaxTtl);
			E.Comp->SetRelativeScale3D(E.Scale0 * (1.f + t * 5.f));
			if (E.MID) E.MID->SetScalarParameterValue(TEXT("Opacity"), 0.85f * (1.f - t));
		}
		else if (E.Kind == TEXT("puff"))
		{
			const float pt = FMath::Clamp(1.f - E.Ttl / FMath::Max(0.001f, E.MaxTtl), 0.f, 1.f);
			if (E.MID) E.MID->SetScalarParameterValue(TEXT("Opacity"), E.Alpha0 * FMath::Pow(1.f - pt, 1.25f));
			const float Sc = FMath::Lerp(0.7f, E.Grow, pt);
			E.Comp->SetRelativeScale3D(E.Scale0 * Sc);
		}
		else if (E.Kind == TEXT("spark"))
		{
			const float Sc = FMath::Clamp(E.Ttl / 0.05f, 0.05f, 1.f);
			E.Comp->SetRelativeScale3D(E.Scale0 * Sc);
		}
		else if (E.Kind == TEXT("particle") && E.bBallistic)
		{
			const float t = E.MaxTtl - E.Ttl;
			const FVector P = E.Start + E.Vel * t + FVector(0.f, -4.9f * t * t, 0.f);
			E.Comp->SetRelativeLocation(ToUE(P));
			E.Comp->SetRelativeRotation(FRotator(E.Spin.Y * t * 20.f, E.Spin.Z * t * 20.f, E.Spin.X * t * 20.f));
		}
	}
}

void ACsGameMode::OnPlayerShot()
{
	if (!Settings.bEffects || !Player) return;
	SpawnShell();
}

void ACsGameMode::SpawnShell()
{
	if (!Player) return;
	const float Yaw = Player->Yaw + Player->RecoilYaw, Pitch = Player->Pitch + Player->RecoilPitch;
	const FVector F = AimDir(*Player);
	const FVector R(FMath::Cos(Yaw), 0.f, -FMath::Sin(Yaw));
	const FVector U(0.f, 1.f, 0.f);
	const FVector Eye = Player->Pos + FVector(0.f, Player->Eye, 0.f);
	const FVector Pos = Eye + R * 0.2f - U * 0.14f + F * 0.45f;
	const FVector Vel = R * FMath::FRandRange(1.0f, 1.6f) + U * FMath::FRandRange(0.8f, 1.4f) + F * FMath::FRandRange(-0.2f, 0.3f);
	ThrowParticleSized(CubeMesh, Pos, Vel, 0.6f, FLinearColor(0.85f, 0.62f, 0.22f, 1.f), FVector(0.028f, 0.012f, 0.012f));
}

void ACsGameMode::DropGun(FActor& A)
{
	// Visual only; world guns are refreshed with each bot.
}
