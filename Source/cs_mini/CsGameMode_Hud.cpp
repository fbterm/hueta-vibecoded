#include "CsGameMode.h"
#include "CsPlayerController.h"
#include "CsHud.h"
#include "Engine/World.h"
#include "Engine/Engine.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/KismetSystemLibrary.h"
#include "Kismet/GameplayStatics.h"
#include "InputCoreTypes.h"

// ============================================================================
// Buy helpers
// ============================================================================

static int32 BuyPrice(const FString& Id)
{
	if (Id == TEXT("kevlar")) return 650;
	if (Id == TEXT("helmet")) return 1000;
	if (Id == TEXT("grenade")) return 300;
	return WDef(Id).Price;
}

bool ACsGameMode::IsItemOwned(const FString& Id) const
{
	if (!Player) return false;
	if (Id == TEXT("kevlar")) return Player->Armor >= 100;
	if (Id == TEXT("helmet")) return Player->bHelmet;
	if (Id == TEXT("grenade")) return Player->Grenades >= 2;
	return Id == Player->Primary || Id == Player->Secondary;
}

bool ACsGameMode::CanBuyItem(const FString& Id) const
{
	if (!Player || !Player->bAlive || IsItemOwned(Id)) return false;
	if (!CanBuy(*Player)) return false;
	return Player->Money >= BuyPrice(Id);
}

void ACsGameMode::TryBuy(const FString& Id)
{
	if (!bBuyOpen || !bBuyVisible || !CanBuyItem(Id)) return;
	if (Player) Buy(*Player, Id);
}

FString ACsGameMode::BuyIdForKey(const FKey& Key) const
{
	if (Key == EKeys::One || Key == EKeys::NumPadOne) return TEXT("usp");
	if (Key == EKeys::Two || Key == EKeys::NumPadTwo) return TEXT("glock");
	if (Key == EKeys::Three || Key == EKeys::NumPadThree) return TEXT("deagle");
	if (Key == EKeys::Four || Key == EKeys::NumPadFour) return TEXT("mp9");
	if (Key == EKeys::Five || Key == EKeys::NumPadFive) return TEXT("ak47");
	if (Key == EKeys::Six || Key == EKeys::NumPadSix) return TEXT("m4");
	if (Key == EKeys::Seven || Key == EKeys::NumPadSeven) return TEXT("awp");
	if (Key == EKeys::Eight || Key == EKeys::NumPadEight) return TEXT("kevlar");
	if (Key == EKeys::Nine || Key == EKeys::NumPadNine) return TEXT("helmet");
	if (Key == EKeys::Zero || Key == EKeys::NumPadZero) return TEXT("grenade");
	return TEXT("");
}

// ============================================================================
// HUD actions
// ============================================================================

void ACsGameMode::Activate(const FString& Id, bool bFromHud)
{
	if (Id == TEXT("play_ct")) { StartMatch(0); return; }
	if (Id == TEXT("play_t")) { StartMatch(1); return; }
	if (Id == TEXT("quit"))
	{
		if (UWorld* W = GetWorld()) UKismetSystemLibrary::QuitGame(W, W->GetFirstPlayerController(), EQuitPreference::Quit, false);
		return;
	}
	if (Id == TEXT("resume")) { if (bPaused) TogglePause(); return; }
	if (Id == TEXT("restart")) { bPaused = false; bPauseVisible = false; bSettingsVisible = false; RestartMatch(); return; }
	if (Id == TEXT("menu")) { GoToMenu(); return; }
	if (Id == TEXT("again")) { bEndVisible = false; RestartMatch(); return; }
	if (Id == TEXT("close_buy")) { bBuyOpen = false; bBuyVisible = false; ApplyInputMode(); return; }
	if (Id == TEXT("settings")) { bSettingsVisible = true; return; }
	if (Id == TEXT("settings_back")) { bSettingsVisible = false; return; }
	if (Id == TEXT("settings_defaults")) { Settings.ApplyPreset(TEXT("high")); ApplySettings(); return; }
	if (Id == TEXT("preset_low")) { Settings.ApplyPreset(TEXT("low")); ApplySettings(); return; }
	if (Id == TEXT("preset_medium")) { Settings.ApplyPreset(TEXT("medium")); ApplySettings(); return; }
	if (Id == TEXT("preset_high")) { Settings.ApplyPreset(TEXT("high")); ApplySettings(); return; }
	if (Id == TEXT("scale_down")) { Settings.RenderScale = FMath::Clamp(Settings.RenderScale - 0.25f, 0.5f, 1.0f); ApplySettings(); return; }
	if (Id == TEXT("scale_up")) { Settings.RenderScale = FMath::Clamp(Settings.RenderScale + 0.25f, 0.5f, 1.0f); ApplySettings(); return; }
	if (Id == TEXT("toggle_shadows")) { Settings.bShadows = !Settings.bShadows; ApplySettings(); return; }
	if (Id == TEXT("cycle_msaa")) { Settings.Msaa = (Settings.Msaa + 1) % 3; ApplySettings(); return; }
	if (Id == TEXT("toggle_fog")) { Settings.bFog = !Settings.bFog; ApplySettings(); return; }
	if (Id == TEXT("toggle_effects")) { Settings.bEffects = !Settings.bEffects; ApplySettings(); return; }
	if (Id == TEXT("cycle_fps"))
	{
		if (Settings.FpsLimit == 0) Settings.FpsLimit = 60;
		else if (Settings.FpsLimit == 60) Settings.FpsLimit = 120;
		else if (Settings.FpsLimit == 120) Settings.FpsLimit = 144;
		else Settings.FpsLimit = 0;
		ApplySettings();
		return;
	}
	if (Id == TEXT("toggle_aniso")) { Settings.bAniso = !Settings.bAniso; ApplySettings(); return; }
	if (Id == TEXT("toggle_fullscreen"))
	{
		if (APlayerController* C = PC.Get()) C->ConsoleCommand(TEXT("ToggleFullscreen"));
		return;
	}
}

void ACsGameMode::HandleHudClick(const FVector2D& VirtualPos)
{
	for (int32 i = Buttons.Num() - 1; i >= 0; --i)
	{
		const FButton& B = Buttons[i];
		if (!B.bEnabled || !B.Contains(VirtualPos)) continue;
		if (B.Id.StartsWith(TEXT("buy:")))
		{
			TryBuy(B.Id.RightChop(4));
		}
		else
		{
			Activate(B.Id, true);
		}
		return;
	}
}

void ACsGameMode::OnMouseDown(const FKey& Key)
{
	if (Key == EKeys::LeftMouseButton) HandleLmbPress();
}

void ACsGameMode::OnMouseUp(const FKey& Key)
{
	if (Key == EKeys::LeftMouseButton) HandleLmbRelease();
}
