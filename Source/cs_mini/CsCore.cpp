#include "CsCore.h"

static TArray<FWeaponDef> BuildWeapons()
{
	TArray<FWeaponDef> W;
	auto Add = [&W](const TCHAR* Id, const TCHAR* Name, const TCHAR* Parody, int32 Price, int32 Slot, float Damage, float HeadMult, float Caps,
		float Rpm, int32 Mag, int32 Reserve, float Reload, float Spread, float MoveSpread, float Recoil, bool bAuto, float Range,
		const TCHAR* Sound, bool bScope, FLinearColor Color)
	{
		FWeaponDef D;
		D.Id = Id; D.Name = Name; D.Parody = Parody; D.Price = Price; D.Slot = Slot; D.Damage = Damage; D.HeadMult = HeadMult; D.Caps = Caps;
		D.Rpm = Rpm; D.Mag = Mag; D.Reserve = Reserve; D.Reload = Reload; D.Spread = Spread; D.MoveSpread = MoveSpread; D.Recoil = Recoil;
		D.bAuto = bAuto; D.Range = Range; D.Sound = Sound; D.bScope = bScope; D.Color = Color;
		W.Add(D);
	};
	Add(TEXT("knife"), TEXT("Knife"), TEXT("The classic last resort"), 0, 3, 55.f, 1.5f, 0.0f, 125.f, 0, 0, 0.0f, 0.0f, 0.0f, 0.0f, false, 2.5f, TEXT("shoot_knife"), false, FLinearColor(0.75f, 0.78f, 0.82f));
	Add(TEXT("usp"), TEXT("USP-S"), TEXT("Quietly judgmental"), 200, 2, 30.f, 3.5f, 0.15f, 350.f, 12, 48, 1.8f, 0.007f, 0.022f, 0.35f, false, 70.f, TEXT("shoot_pistol"), false, FLinearColor(0.22f, 0.24f, 0.27f));
	Add(TEXT("glock"), TEXT("Glock-18"), TEXT("T-side starter pistol"), 400, 2, 26.f, 3.0f, 0.1f, 420.f, 20, 60, 1.9f, 0.012f, 0.028f, 0.38f, false, 60.f, TEXT("shoot_pistol"), false, FLinearColor(0.18f, 0.19f, 0.21f));
	Add(TEXT("deagle"), TEXT("Desert Eagle"), TEXT("Hand cannon, zero chill"), 700, 2, 58.f, 2.7f, 0.35f, 220.f, 7, 35, 2.1f, 0.009f, 0.045f, 1.25f, false, 95.f, TEXT("shoot_deagle"), false, FLinearColor(0.68f, 0.64f, 0.55f));
	Add(TEXT("mp9"), TEXT("MP9"), TEXT("Spray and pray"), 1250, 1, 24.f, 3.0f, 0.2f, 850.f, 30, 120, 2.0f, 0.02f, 0.032f, 0.28f, true, 60.f, TEXT("shoot_smg"), false, FLinearColor(0.3f, 0.32f, 0.34f));
	Add(TEXT("ak47"), TEXT("AK-47"), TEXT("One tap, no regrets"), 2700, 1, 36.f, 4.0f, 0.45f, 600.f, 30, 90, 2.4f, 0.011f, 0.036f, 0.55f, true, 100.f, TEXT("shoot_ak"), false, FLinearColor(0.52f, 0.29f, 0.14f));
	Add(TEXT("m4"), TEXT("M4A1-S"), TEXT("CT insurance policy"), 3100, 1, 33.f, 4.0f, 0.45f, 650.f, 25, 75, 2.2f, 0.008f, 0.028f, 0.42f, true, 100.f, TEXT("shoot_m4"), false, FLinearColor(0.25f, 0.28f, 0.32f));
	Add(TEXT("awp"), TEXT("AWP"), TEXT("Scope, click, disconnect"), 4750, 1, 120.f, 2.0f, 0.9f, 45.f, 5, 30, 3.2f, 0.035f, 0.07f, 2.2f, false, 130.f, TEXT("shoot_awp"), true, FLinearColor(0.18f, 0.32f, 0.22f));
	return W;
}

static TArray<FString> BuildWeaponIds()
{
	TArray<FString> Ids;
	for (const FWeaponDef& D : BuildWeapons()) Ids.Add(D.Id);
	return Ids;
}

const FWeaponDef& WDef(const FString& Id)
{
	static const TArray<FWeaponDef> Weapons = BuildWeapons();
	for (const FWeaponDef& D : Weapons)
	{
		if (D.Id == Id) return D;
	}
	return Weapons[0];
}

const TArray<FString>& AllWeaponIds()
{
	static const TArray<FString> Ids = BuildWeaponIds();
	return Ids;
}
