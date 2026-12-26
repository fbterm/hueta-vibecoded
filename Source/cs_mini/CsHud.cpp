#include "CsHud.h"
#include "CsGameMode.h"
#include "Engine/Canvas.h"
#include "CanvasItem.h"
#include "TextureResource.h"
#include "Engine/Texture2D.h"
#include "Engine/Font.h"
#include "Fonts/SlateFontInfo.h"
#include "Fonts/FontMeasure.h"
#include "Framework/Application/SlateApplication.h"
#include "Rendering/SlateRenderer.h"
#include "GlobalRenderResources.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"

namespace CsCol
{
	static const FLinearColor Text(0.96f, 0.97f, 0.98f, 1.f);
	static const FLinearColor Dim(0.66f, 0.71f, 0.77f, 1.f);
	static const FLinearColor Amber(1.0f, 0.80f, 0.42f, 1.f);
	static const FLinearColor CT(0.42f, 0.71f, 0.99f, 1.f);
	static const FLinearColor T(1.0f, 0.66f, 0.36f, 1.f);
	static const FLinearColor Green(0.55f, 0.95f, 0.62f, 1.f);
	static const FLinearColor Money(0.60f, 0.97f, 0.66f, 1.f);
	static const FLinearColor Red(1.0f, 0.36f, 0.32f, 1.f);
	static const FLinearColor Dark(0.03f, 0.036f, 0.046f, 1.f);
	static FLinearColor A(const FLinearColor& C, float Alpha) { return FLinearColor(C.R, C.G, C.B, C.A * Alpha); }
}

ACsHud::ACsHud()
{
	PrimaryActorTick.bCanEverTick = false;
}

FSlateFontInfo ACsHud::MakeFont(float Px, bool bBold, bool bMono) const
{
	UFont* F = bMono ? FontMono.Get() : FontRegular.Get();
	if (!F) F = FontRegular.Get();
	FSlateFontInfo Info(F, FMath::Max(4.f, Px * 0.75f * K), bBold ? FName(TEXT("Bold")) : FName(TEXT("Regular")));
	return Info;
}

// ============================================================================
// Primitives
// ============================================================================

void ACsHud::Rect(float X, float Y, float W, float H, const FLinearColor& C)
{
	if (!Canvas || !Canvas->Canvas || W <= 0.f || H <= 0.f) return;
	FCanvasTileItem It(VP(X, Y), FVector2D(W * K, H * K), C);
	It.BlendMode = SE_BLEND_Translucent;
	Canvas->Canvas->DrawItem(It);
}

void ACsHud::Grad(float X, float Y, float W, float H, const FLinearColor& Top, const FLinearColor& Bot)
{
	const int32 Bands = 12;
	for (int32 i = 0; i < Bands; ++i)
	{
		const float T0 = (float)i / Bands;
		const float T1 = (float)(i + 1) / Bands;
		const FLinearColor C = FMath::Lerp(Top, Bot, (T0 + T1) * 0.5f);
		Rect(X, Y + H * T0, W, H * (T1 - T0) + 0.5f, C);
	}
}

void ACsHud::Frame(float X, float Y, float W, float H, const FLinearColor& C, float Thick)
{
	Rect(X, Y, W, Thick, C);
	Rect(X, Y + H - Thick, W, Thick, C);
	Rect(X, Y + Thick, Thick, H - Thick * 2.f, C);
	Rect(X + W - Thick, Y + Thick, Thick, H - Thick * 2.f, C);
}

void ACsHud::Glass(float X, float Y, float W, float H, const FLinearColor& Accent, float Strength)
{
	Grad(X, Y, W, H, FLinearColor(0.075f, 0.09f, 0.112f, 0.72f * Strength), FLinearColor(0.022f, 0.028f, 0.038f, 0.44f * Strength));
	Frame(X, Y, W, H, FLinearColor(1, 1, 1, 0.10f), 1.f);
	if (Accent.A > 0.f) Rect(X, Y, 4.f, H, Accent);
}

float ACsHud::TextW(const FString& Str, float Px, bool bBold, bool bMono) const
{
	if (!FSlateApplication::IsInitialized()) return Str.Len() * Px * 0.55f * K;
	if (FSlateRenderer* R = FSlateApplication::Get().GetRenderer())
	{
		if (TSharedPtr<FSlateFontMeasure> M = R->GetFontMeasureService())
		{
			return M->Measure(Str, MakeFont(Px, bBold, bMono)).X;
		}
	}
	return Str.Len() * Px * 0.55f * K;
}

void ACsHud::Text(float X, float YBaseline, const FString& Str, float Px, const FLinearColor& C, bool bBold, bool bMono, float Outline, const FLinearColor& OutlineCol)
{
	if (!Canvas || !Canvas->Canvas || Str.IsEmpty()) return;
	FSlateFontInfo Info = MakeFont(Px, bBold, bMono);
	if (Outline > 0.f)
	{
		Info.OutlineSettings.OutlineSize = FMath::Max(1, FMath::RoundToInt(Outline * K));
		Info.OutlineSettings.OutlineColor = OutlineCol;
	}
	const FVector2D Pos = VP(X, YBaseline - Px * 0.80f);
	FCanvasTextItem It(Pos, FText::FromString(Str), Info, C);
	It.BlendMode = SE_BLEND_Translucent;
	if (Outline <= 0.f)
	{
		It.ShadowOffset = FVector2D(FMath::Max(1.f, 1.2f * K), FMath::Max(1.f, 1.2f * K));
		It.ShadowColor = FLinearColor(0, 0, 0, 0.45f * C.A);
	}
	Canvas->Canvas->DrawItem(It);
}

void ACsHud::TextC(float X, float Y, float W, float H, const FString& Str, float Px, const FLinearColor& C, bool bBold, bool bMono, float Outline)
{
	const float TW = TextW(Str, Px, bBold, bMono) / FMath::Max(0.001f, K);
	const float Baseline = Y + (H + Px * 0.72f) * 0.5f;
	Text(X + (W - TW) * 0.5f, Baseline, Str, Px, C, bBold, bMono, Outline);
}

void ACsHud::TextR(float X, float Y, float W, float H, const FString& Str, float Px, const FLinearColor& C, bool bBold, bool bMono, float Outline)
{
	const float TW = TextW(Str, Px, bBold, bMono) / FMath::Max(0.001f, K);
	const float Baseline = Y + (H + Px * 0.72f) * 0.5f;
	Text(X + W - TW, Baseline, Str, Px, C, bBold, bMono, Outline);
}

void ACsHud::Icon(const FString& Name, float X, float Y, float W, float H, const FLinearColor& C)
{
	if (!Canvas || !Canvas->Canvas) return;
	TObjectPtr<UTexture2D>* Found = IconCache.Find(Name);
	UTexture2D* Tex = Found ? Found->Get() : nullptr;
	if (!Found)
	{
		const FString Path = FString::Printf(TEXT("/Game/CS/Icons/%s.%s"), *Name, *Name);
		Tex = LoadObject<UTexture2D>(nullptr, *Path);
		IconCache.Add(Name, Tex);
	}
	if (!Tex || !Tex->GetResource()) return;
	FCanvasTileItem It(VP(X, Y), Tex->GetResource(), FVector2D(W * K, H * K), C);
	It.BlendMode = SE_BLEND_Translucent;
	Canvas->Canvas->DrawItem(It);
}

void ACsHud::Circle(float CX, float CY, float R, const FLinearColor& C, int32 Sides)
{
	if (!Canvas || !Canvas->Canvas) return;
	FCanvasNGonItem It(VP(CX, CY), FVector2D(R * K, R * K), FMath::Max(3, Sides), GWhiteTexture, C);
	It.BlendMode = SE_BLEND_Translucent;
	Canvas->Canvas->DrawItem(It);
}

void ACsHud::Line(float X1, float Y1, float X2, float Y2, const FLinearColor& C, float Thick)
{
	if (!Canvas || !Canvas->Canvas) return;
	FCanvasLineItem It(VP(X1, Y1), VP(X2, Y2));
	It.SetColor(C);
	It.LineThickness = FMath::Max(1.f, Thick * K);
	It.BlendMode = SE_BLEND_Translucent;
	Canvas->Canvas->DrawItem(It);
}

void ACsHud::Arc(float CX, float CY, float R, float A0, float A1, const FLinearColor& C, float Thick, int32 Segs)
{
	FVector2D Prev(VP(CX + FMath::Cos(A0) * R, CY + FMath::Sin(A0) * R));
	for (int32 i = 1; i <= Segs; ++i)
	{
		const float A = A0 + (A1 - A0) * (float)i / Segs;
		const FVector2D Cur(VP(CX + FMath::Cos(A) * R, CY + FMath::Sin(A) * R));
		FCanvasLineItem It(Prev, Cur);
		It.SetColor(C);
		It.LineThickness = FMath::Max(1.f, Thick * K);
		It.BlendMode = SE_BLEND_Translucent;
		Canvas->Canvas->DrawItem(It);
		Prev = Cur;
	}
}

void ACsHud::Tri(const FVector2D& A, const FVector2D& B, const FVector2D& C, const FLinearColor& Col)
{
	if (!Canvas || !Canvas->Canvas) return;
	FCanvasTriangleItem It(VP(A.X, A.Y), VP(B.X, B.Y), VP(C.X, C.Y), GWhiteTexture);
	It.SetColor(Col);
	It.BlendMode = SE_BLEND_Translucent;
	Canvas->Canvas->DrawItem(It);
}

float ACsHud::Keycap(float X, float Y, const FString& Str, float Px, const FLinearColor& Accent)
{
	const float TW = TextW(Str, Px, true) / FMath::Max(0.001f, K);
	const float W = FMath::Max(30.f, TW + 18.f);
	Grad(X, Y, W, 28.f, FLinearColor(0.16f, 0.18f, 0.22f, 0.92f), FLinearColor(0.06f, 0.07f, 0.09f, 0.92f));
	Frame(X, Y, W, 28.f, FLinearColor(1, 1, 1, 0.18f), 1.f);
	Rect(X, Y, W, 2.f, FLinearColor(1, 1, 1, 0.10f));
	TextC(X, Y, W, 28.f, Str, Px, Accent, true);
	return W;
}

void ACsHud::Button(const FString& Id, float X, float Y, float W, float H, const FString& Label, const FString& IconName, const FLinearColor& Accent, bool bEnabled)
{
	const bool bHover = bEnabled && MouseV.X >= X && MouseV.X <= X + W && MouseV.Y >= Y && MouseV.Y <= Y + H;
	FLinearColor Top(0.10f, 0.12f, 0.15f, 0.86f), Bot(0.03f, 0.04f, 0.052f, 0.80f);
	if (bHover)
	{
		Top = FLinearColor(Accent.R * 0.38f, Accent.G * 0.38f, Accent.B * 0.38f, 0.92f);
		Bot = FLinearColor(Accent.R * 0.12f, Accent.G * 0.12f, Accent.B * 0.12f, 0.88f);
	}
	Grad(X, Y, W, H, Top, Bot);
	Frame(X, Y, W, H, FLinearColor(Accent.R, Accent.G, Accent.B, bHover ? 0.92f : 0.42f), bHover ? 1.6f : 1.f);
	Rect(X, Y, 4.f, H, Accent);
	const FLinearColor IconCol = bEnabled ? Accent : FLinearColor(0.5f, 0.54f, 0.58f, 0.6f);
	Icon(IconName, X + 26.f, Y + (H - 32.f) * 0.5f, 32.f, 32.f, IconCol);
	Text(X + 76.f, Y + (H + 28.f * 0.72f) * 0.5f - 2.f, Label, 28.f, bEnabled ? CsCol::Text : CsCol::Dim, true);
	if (GM)
	{
		FButton B;
		B.Id = Id; B.Pos = FVector2D(X, Y); B.Size = FVector2D(W, H); B.bEnabled = bEnabled;
		GM->Buttons.Add(B);
	}
}

void ACsHud::SBtn(const FString& Id, float X, float Y, float W, float H, const FString& Label, const FLinearColor& Accent, bool bActive, bool bEnabled)
{
	const bool bHover = bEnabled && MouseV.X >= X && MouseV.X <= X + W && MouseV.Y >= Y && MouseV.Y <= Y + H;
	FLinearColor Top(0.10f, 0.12f, 0.15f, 0.90f), Bot(0.03f, 0.04f, 0.052f, 0.86f);
	if (bActive)
	{
		Top = FLinearColor(Accent.R * 0.34f, Accent.G * 0.34f, Accent.B * 0.34f, 0.95f);
		Bot = FLinearColor(Accent.R * 0.10f, Accent.G * 0.10f, Accent.B * 0.10f, 0.90f);
	}
	else if (bHover)
	{
		Top = FLinearColor(Accent.R * 0.24f, Accent.G * 0.24f, Accent.B * 0.24f, 0.92f);
		Bot = FLinearColor(Accent.R * 0.08f, Accent.G * 0.08f, Accent.B * 0.08f, 0.88f);
	}
	Grad(X, Y, W, H, Top, Bot);
	Frame(X, Y, W, H, FLinearColor(Accent.R, Accent.G, Accent.B, bActive ? 0.92f : (bHover ? 0.70f : 0.38f)), (bActive || bHover) ? 1.6f : 1.f);
	TextC(X, Y, W, H, Label, 20.f, bEnabled ? CsCol::Text : CsCol::Dim, true);
	if (bEnabled && GM)
	{
		FButton B;
		B.Id = Id; B.Pos = FVector2D(X, Y); B.Size = FVector2D(W, H); B.bEnabled = true;
		GM->Buttons.Add(B);
	}
}

// ============================================================================
// Main entry
// ============================================================================

void ACsHud::DrawHUD()
{
	Super::DrawHUD();
	if (!Canvas) return;
	GM = GetWorld() ? Cast<ACsGameMode>(GetWorld()->GetAuthGameMode()) : nullptr;
	if (!GM) return;

	if (!FontRegular) FontRegular = LoadObject<UFont>(nullptr, TEXT("/Engine/EngineFonts/Roboto.Roboto"));
	if (!FontMono) FontMono = LoadObject<UFont>(nullptr, TEXT("/Engine/EngineFonts/DroidSansMono.DroidSansMono"));

	const float SW = Canvas->SizeX, SH = Canvas->SizeY;
	K = FMath::Min(SW / 1600.f, SH / 900.f);
	OffX = (SW - 1600.f * K) * 0.5f;
	OffY = (SH - 900.f * K) * 0.5f;

	// Virtual mouse position.
	MouseV = FVector2D(-1000.f, -1000.f);
	if (APlayerController* PC = GetOwningPlayerController())
	{
		float MX = 0.f, MY = 0.f;
		if (PC->GetMousePosition(MX, MY))
		{
			MouseV = FVector2D((MX - OffX) / K, (MY - OffY) / K);
		}
	}

	GM->Buttons.Reset();
	const FString St = GM->StateName();

	if (St == TEXT("menu") || !GM->Player)
	{
		if (GM->bSettingsVisible) DrawSettings();
		else DrawStart();
		return;
	}

	DrawWorldOverlay();
	DrawGameHud(St);
	DrawFeed();
	DrawBanner();
	if (GM->bDeathVisible && !GM->bBuyVisible && !GM->bPauseVisible && !GM->bEndVisible) DrawDeathStrip();
	if (GM->bBuyVisible) DrawBuy();
	if (GM->bScoreVisible) DrawScoreboard();
	if (GM->bSettingsVisible) DrawSettings();
	else if (GM->bPauseVisible) DrawPause();
	if (GM->bEndVisible) DrawEnd();
	if (GM->bStartVisible && !GM->bSettingsVisible) DrawStart();
}

void ACsHud::DrawWorldOverlay()
{
	FActor* P = GM->Player;
	const FString St = GM->StateName();
	// Soft vignette (edge bands).
	const FLinearColor V(0.01f, 0.015f, 0.03f, 0.40f);
	for (int32 i = 0; i < 6; ++i)
	{
		const float T = 1.f - (float)i / 6.f;
		const float A = 0.40f * T * T;
		const FLinearColor C(0.01f, 0.015f, 0.03f, A);
		Rect(0, i * 14.f, 1600.f, 14.f, C);
		Rect(0, 900.f - (i + 1) * 14.f, 1600.f, 14.f, C);
		Rect(i * 22.f, 0, 22.f, 900.f, C);
		Rect(1600.f - (i + 1) * 22.f, 0, 22.f, 900.f, C);
	}
	float LowHp = 0.f;
	if (P && P->bAlive && P->Health <= 35)
	{
		LowHp = (0.16f + 0.10f * FMath::Sin(GetWorld()->GetTimeSeconds() * 6.f)) * (1.f - (float)P->Health / 40.f);
	}
	const float RedA = FMath::Clamp(GM->HurtFlash / 0.45f, 0.f, 1.f) * 0.62f + LowHp;
	if (RedA > 0.005f && St != TEXT("menu"))
	{
		const float RA = FMath::Clamp(RedA, 0.f, 0.85f);
		for (int32 i = 0; i < 8; ++i)
		{
			const float T = 1.f - (float)i / 8.f;
			const float A = RA * T * T;
			const FLinearColor C(0.95f, 0.06f, 0.04f, A);
			Rect(0, i * 16.f, 1600.f, 16.f, C);
			Rect(0, 900.f - (i + 1) * 16.f, 1600.f, 16.f, C);
			Rect(i * 26.f, 0, 26.f, 900.f, C);
			Rect(1600.f - (i + 1) * 26.f, 0, 26.f, 900.f, C);
		}
	}
	// Flashbang whiteout.
	if (GM->FlashAlpha > 0.01f)
	{
		Rect(0, 0, 1600.f, 900.f, FLinearColor(1.f, 1.f, 1.f, FMath::Clamp(GM->FlashAlpha, 0.f, 1.f)));
	}
}

// ============================================================================
// Start / main menu
// ============================================================================

void ACsHud::DrawStart()
{
	Grad(0, 0, 1600, 900, FLinearColor(0.012f, 0.020f, 0.032f, 0.88f), FLinearColor(0.006f, 0.010f, 0.018f, 0.62f));
	// Diagonal light band on the left.
	Tri(FVector2D(0, 0), FVector2D(760, 0), FVector2D(420, 900), FLinearColor(0.10f, 0.14f, 0.20f, 0.30f));
	Tri(FVector2D(0, 0), FVector2D(420, 900), FVector2D(0, 900), FLinearColor(0.05f, 0.07f, 0.10f, 0.16f));
	Rect(156, 138, 6, 292, CsCol::Amber);
	Rect(170, 138, 2, 292, FLinearColor(1, 1, 1, 0.16f));
	Text(198, 268, TEXT("CS MINI"), 146, CsCol::Text, true, false, 12.f, FLinearColor(0, 0, 0, 0.42f));
	Text(204, 322, TEXT("TACTICAL 5V5"), 32, CsCol::Amber, true);
	Text(204, 360, FString::Printf(TEXT("FIRST TO %d ROUNDS   ·   %s"), CsConst::WIN_ROUNDS, *GM->MapName.ToUpper()), 19, CsCol::Dim);
	Rect(202, 392, 500, 1, FLinearColor(1, 1, 1, 0.14f));
	Button(TEXT("play_ct"), 202, 438, 470, 80, TEXT("PLAY AS CT"), TEXT("shield"), CsCol::CT);
	Button(TEXT("play_t"), 202, 538, 470, 80, TEXT("PLAY AS T"), TEXT("crosshair"), CsCol::T);
	Button(TEXT("quit"), 202, 656, 230, 62, TEXT("QUIT"), TEXT("power"), CsCol::Red);
	Button(TEXT("settings"), 450, 656, 300, 62, TEXT("SETTINGS"), TEXT("gear"), CsCol::Amber);

	// Controls card (bottom-right).
	const float PX = 1600.f - 556.f, PY = 900.f - 536.f;
	Glass(PX, PY, 500, 500, CsCol::Amber, 0.95f);
	Icon(TEXT("crosshair"), PX + 26, PY + 22, 28, 28, CsCol::Amber);
	Text(PX + 66, PY + 46, TEXT("FIELD MANUAL"), 22, CsCol::Text, true);
	Rect(PX + 26, PY + 66, 448, 1, FLinearColor(1, 1, 1, 0.10f));
	const TCHAR* Rows[12][2] = {
		{TEXT("W A S D"), TEXT("Move")},
		{TEXT("MOUSE"), TEXT("Aim  ·  Fire")},
		{TEXT("B"), TEXT("Buy menu")},
		{TEXT("R"), TEXT("Reload")},
		{TEXT("1 2 3"), TEXT("Primary  ·  Pistol  ·  Knife")},
		{TEXT("Q"), TEXT("Last weapon")},
		{TEXT("G"), TEXT("Throw grenade")},
		{TEXT("E"), TEXT("Plant / defuse bomb")},
		{TEXT("SPACE"), TEXT("Jump")},
		{TEXT("SHIFT  CTRL"), TEXT("Walk  ·  Crouch")},
		{TEXT("TAB"), TEXT("Scoreboard")},
		{TEXT("ESC"), TEXT("Pause")},
	};
	float Y = PY + 82.f;
	for (int32 i = 0; i < 12; ++i)
	{
		const float KW = Keycap(PX + 26, Y, Rows[i][0], 13, CsCol::Amber);
		Text(PX + 26 + KW + 16, Y + 20, Rows[i][1], 17, CsCol::Dim);
		Y += 32.f;
	}
}

// ============================================================================
// In-game HUD
// ============================================================================

void ACsHud::DrawGameHud(const FString& St)
{
	FActor* P = GM->Player;
	int32 CtAlive = 0, TAlive = 0;
	for (FActor* A : GM->Actors)
	{
		if (A && A->bAlive) { if (A->Team == 0) CtAlive++; else TAlive++; }
	}
	DrawTopBar(St, CtAlive, TAlive);
	DrawRadar(36, 36, 250, 250, *P);
	DrawVitals(*P);
	DrawWeaponPanel(*P);
	DrawHint(*P, St);
	DrawAim(*P, St);
}

void ACsHud::DrawTopBar(const FString& St, int32 CtAlive, int32 TAlive)
{
	const float W = 580.f, H = 78.f;
	const float X = (1600.f - W) * 0.5f, Y = 20.f;
	Glass(X, Y, W, H);
	Rect(X, Y, 4.f, H, CsCol::CT);
	Icon(TEXT("shield"), X + 18, Y + 24, 26, 26, CsCol::CT);
	Text(X + 52, Y + 42, TEXT("CT"), 20, CsCol::CT, true);
	for (int32 i = 0; i < CtAlive; ++i) Circle(X + 56.f + i * 12.f, Y + 57.f, 3.2f, CsCol::CT, 12);
	TextR(X + 112, Y + 8, 62, 58, FString::FromInt(GM->ScoreCT), 40, CsCol::Text, true);
	Rect(X + W - 4.f, Y, 4.f, H, CsCol::T);
	Icon(TEXT("crosshair"), X + W - 44, Y + 24, 26, 26, CsCol::T);
	TextR(X + W - 84, Y + 22, 30, 24, TEXT("T"), 20, CsCol::T, true);
	for (int32 i = 0; i < TAlive; ++i) Circle(X + W - 58.f - i * 12.f, Y + 57.f, 3.2f, CsCol::T, 12);
	Text(X + W - 174, Y + 44, FString::FromInt(GM->ScoreT), 40, CsCol::Text, true);
	const float Mid = X + W * 0.5f;
	if (GM->bBombPlanted)
	{
		const int32 Secs = FMath::Max(0, FMath::CeilToInt(GM->BombTimer));
		const float Pulse = 0.72f + 0.28f * FMath::Sin(GetWorld()->GetTimeSeconds() * 10.f);
		const FLinearColor BCol(CsCol::Red.R, CsCol::Red.G, CsCol::Red.B, Pulse);
		Icon(TEXT("c4"), Mid - 84, Y + 20, 30, 30, BCol);
		TextC(Mid - 48, Y + 9, 118, 44, FString::Printf(TEXT("%d:%02d"), Secs / 60, Secs % 60), 38, BCol, true, true);
		TextC(Mid - 110, Y + 50, 220, 20, TEXT("BOMB PLANTED"), 13, FLinearColor(CsCol::Red.R, CsCol::Red.G, CsCol::Red.B, 0.9f), true);
	}
	else
	{
		int32 Secs = 0;
		FLinearColor TCol = CsCol::Text;
		if (St == TEXT("buy")) { Secs = FMath::CeilToInt(GM->BuyTimer); TCol = CsCol::Amber; }
		else if (St == TEXT("live")) { Secs = FMath::CeilToInt(GM->RoundTimer); if (Secs <= 15) TCol = CsCol::Red; }
		else if (St == TEXT("round_end") || St == TEXT("end")) { Secs = 0; TCol = CsCol::Dim; }
		else Secs = FMath::CeilToInt(GM->RoundTimer);
		Secs = FMath::Max(0, Secs);
		TextC(Mid - 90, Y + 8, 180, 44, FString::Printf(TEXT("%d:%02d"), Secs / 60, Secs % 60), 40, TCol, true, true);
		FString Phase = TEXT("BUY");
		if (St == TEXT("live")) Phase = TEXT("LIVE");
		else if (St == TEXT("round_end")) Phase = TEXT("ROUND OVER");
		else if (St == TEXT("end")) Phase = TEXT("MATCH OVER");
		TextC(Mid - 120, Y + 50, 240, 20, FString::Printf(TEXT("ROUND %d  ·  %s"), GM->RoundNo, *Phase), 13, CsCol::Dim, true);
	}
}

void ACsHud::DrawRadar(float X, float Y, float W, float H, const FActor& P)
{
	Glass(X, Y, W, H);
	Rect(X, Y, W, 3.f, FLinearColor(CsCol::CT.R, CsCol::CT.G, CsCol::CT.B, 0.70f));
	const float Pad = 12.f;
	const float Inner = FMath::Min(W, H) - Pad * 2.f;
	const float OX = X + W * 0.5f, OY = Y + H * 0.5f;
	const float ScalePx = Inner / (CsCol::CT.R * 0.f + CsConst::GRID_W * CsConst::CELL);
	const float CellPx = CsConst::CELL * ScalePx;
	const float Half = CellPx * 0.5f;
	const float TLX = OX - Inner * 0.5f, TLY = OY - Inner * 0.5f;
	Rect(TLX - 2, TLY - 2, Inner + 4, Inner + 4, FLinearColor(0.015f, 0.022f, 0.032f, 0.50f));
	for (int32 j = 0; j < CsConst::GRID_H && j < GM->Layout.Num(); ++j)
	{
		for (int32 i = 0; i < CsConst::GRID_W && i < GM->Layout[j].Len(); ++i)
		{
			if (GM->Layout[j][i] == TEXT('#'))
			{
				const FVector WV = CellToWorld(i, j);
				const float PX = OX + WV.X * ScalePx - Half;
				const float PY = OY + WV.Z * ScalePx - Half;
				Rect(PX + 0.6f, PY + 0.6f, CellPx - 1.2f, CellPx - 1.2f, FLinearColor(0.50f, 0.56f, 0.64f, 0.38f));
			}
		}
	}
	// Bombsites.
	const FVector Sites[2] = { GM->SiteA, GM->SiteB };
	const TCHAR* SiteNames[2] = { TEXT("A"), TEXT("B") };
	for (int32 s = 0; s < 2; ++s)
	{
		const float PX = OX + Sites[s].X * ScalePx, PY = OY + Sites[s].Z * ScalePx;
		Circle(PX, PY, CellPx * 0.62f, FLinearColor(1.0f, 0.56f, 0.28f, 0.18f), 20);
		Arc(PX, PY, CellPx * 0.62f, 0.f, 2.f * PI, FLinearColor(1.0f, 0.68f, 0.38f, 0.75f), 1.6f, 20);
		TextC(PX - 14, PY - 14, 28, 28, SiteNames[s], 15, FLinearColor(1, 0.9f, 0.78f), true);
	}
	if (GM->bBombPlanted || GM->bBombDropped)
	{
		const float PX = OX + GM->BombPosition.X * ScalePx, PY = OY + GM->BombPosition.Z * ScalePx;
		const bool bBlink = FMath::Fmod(GM->BombTimer, 0.7f) < 0.38f;
		Circle(PX, PY, bBlink ? 9.f : 6.5f, FLinearColor(1.0f, 0.30f, 0.15f, 0.22f), 16);
		Circle(PX, PY, 4.5f, bBlink ? FLinearColor(1.0f, 0.82f, 0.25f) : FLinearColor(1.0f, 0.25f, 0.12f), 14);
	}
	// View cone + actors.
	const float PPX = OX + P.Pos.X * ScalePx, PPY = OY + P.Pos.Z * ScalePx;
	const FVector2D PDir(-FMath::Sin(P.Yaw), -FMath::Cos(P.Yaw));
	if (P.bAlive)
	{
		const float Ang0 = FMath::Atan2(PDir.Y, PDir.X);
		for (int32 k = 0; k < 8; ++k)
		{
			const float A0 = Ang0 - 0.5f + 1.0f * k / 8.f;
			const float A1 = Ang0 - 0.5f + 1.0f * (k + 1) / 8.f;
			Tri(FVector2D(PPX, PPY), FVector2D(PPX + FMath::Cos(A0) * 48.f, PPY + FMath::Sin(A0) * 48.f), FVector2D(PPX + FMath::Cos(A1) * 48.f, PPY + FMath::Sin(A1) * 48.f), FLinearColor(0.45f, 1.0f, 0.55f, 0.12f));
		}
	}
	for (FActor* A : GM->Actors)
	{
		if (!A || !A->bAlive || A == &P) continue;
		const bool bEnemy = A->Team != P.Team;
		if (bEnemy)
		{
			const bool bLos = GM->LineOfSight(P.Pos + FVector(0, 1.5f, 0), A->Pos + FVector(0, 1.5f, 0));
			if (!bLos && FVector::Dist(A->Pos, P.Pos) > 11.f) continue;
		}
		const float APX = OX + A->Pos.X * ScalePx, APY = OY + A->Pos.Z * ScalePx;
		FLinearColor Col = bEnemy ? FLinearColor(1.0f, 0.30f, 0.24f) : (A->Team == 0 ? FLinearColor(0.38f, 0.72f, 1.0f) : FLinearColor(1.0f, 0.66f, 0.32f));
		Circle(APX, APY, 5.5f, FLinearColor(0, 0, 0, 0.55f), 14);
		Circle(APX, APY, 4.0f, Col, 14);
		if (GM->BombCarrier == A) Arc(APX, APY, 7.5f, 0.f, 2.f * PI, FLinearColor(1.0f, 0.85f, 0.3f), 1.6f, 16);
	}
	if (P.bAlive)
	{
		const FVector2D Side(-PDir.Y, PDir.X);
		const FVector2D Tip = FVector2D(PPX, PPY) + PDir * 9.f;
		const FVector2D L = FVector2D(PPX, PPY) - PDir * 5.f + Side * 5.f;
		const FVector2D R = FVector2D(PPX, PPY) - PDir * 5.f - Side * 5.f;
		const FVector2D Off = PDir * 1.5f + Side * 1.5f;
		Tri(Tip + Off, L + Off, R + Off, FLinearColor(0, 0, 0, 0.55f));
		Tri(Tip, L, R, FLinearColor(0.55f, 1.0f, 0.62f));
	}
}

void ACsHud::DrawVitals(const FActor& P)
{
	const float X = 36.f, Y = 900.f - 36.f - 110.f, W = 450.f, H = 110.f;
	Glass(X, Y, W, H);
	FLinearColor HpCol = CsCol::Green;
	if (P.Health <= 30) HpCol = CsCol::Red;
	else if (P.Health <= 60) HpCol = CsCol::Amber;
	Icon(TEXT("cross"), X + 18, Y + 17, 34, 34, HpCol);
	Text(X + 64, Y + 60, FString::FromInt(P.Health), 54, HpCol, true);
	Rect(X + 18, Y + 85, 128, 4, FLinearColor(1, 1, 1, 0.12f));
	Rect(X + 18, Y + 85, 128.f * FMath::Clamp((float)P.Health / 100.f, 0.f, 1.f), 4, HpCol);
	Rect(X + 160, Y + 18, 1, H - 36, FLinearColor(1, 1, 1, 0.09f));
	Rect(X + 298, Y + 18, 1, H - 36, FLinearColor(1, 1, 1, 0.09f));
	const FLinearColor ArmCol = P.Armor > 0 ? CsCol::CT : FLinearColor(0.48f, 0.52f, 0.58f, 0.7f);
	Icon(P.bHelmet ? TEXT("helmet") : TEXT("shield"), X + 178, Y + 20, 30, 30, ArmCol);
	Text(X + 216, Y + 56, FString::FromInt(P.Armor), 42, P.Armor > 0 ? CsCol::Text : CsCol::Dim, true);
	Text(X + 316, Y + 58, TEXT("$"), 40, CsCol::Money, true);
	TextR(X + 342, Y + 22, 92, 40, FString::FromInt(P.Money), 32, CsCol::Money, true);
}

void ACsHud::DrawWeaponPanel(const FActor& P)
{
	const float W = 480.f, H = 168.f;
	const float X = 1600.f - 36.f - W, Y = 900.f - 34.f - H;
	Glass(X, Y, W, H);
	Rect(X, Y, W, 3, FLinearColor(CsCol::Amber.R, CsCol::Amber.G, CsCol::Amber.B, 0.75f));
	const FWeaponDef& D = WDef(P.Current);
	const bool bKnife = D.Name == TEXT("Knife");
	Icon(P.Current, X + 24, Y + 16, 176, 70, FLinearColor(1, 1, 1, 0.92f));
	Text(X + 20, Y + 103, D.Name.ToUpper(), 13, CsCol::Dim, true);
	if (bKnife)
	{
		TextR(X + 300, Y + 8, 150, 64, TEXT("∞"), 58, CsCol::Amber, true);
	}
	else
	{
		const FAmmo Am = GM->GetAmmo(P);
		FLinearColor MagCol = CsCol::Text;
		if (P.ReloadTimer > 0.f) MagCol = CsCol::Amber;
		else if (Am.Mag == 0) MagCol = CsCol::Red;
		Icon(TEXT("ammo"), X + 236, Y + 26, 22, 22, FLinearColor(1, 1, 1, 0.34f));
		TextR(X + 268, Y + 6, 94, 64, FString::FromInt(Am.Mag), 60, MagCol, true);
		Text(X + 370, Y + 58, TEXT("/"), 30, FLinearColor(0.6f, 0.65f, 0.72f, 0.75f));
		TextR(X + 392, Y + 24, 72, 42, FString::FromInt(Am.Reserve), 30, CsCol::Dim, true);
	}
	Rect(X + 16, Y + 108, W - 32, 1, FLinearColor(1, 1, 1, 0.09f));
	const float ChipW = 104.f, Gap = 6.f;
	for (int32 i = 0; i < 4; ++i)
	{
		const float CX = X + 18.f + i * (ChipW + Gap), CY = Y + 117.f;
		FString Key = TEXT("1"), Wid = P.Primary, IconKey;
		bool bGrenade = false;
		if (i == 1) { Key = TEXT("2"); Wid = P.Secondary; }
		else if (i == 2) { Key = TEXT("3"); Wid = TEXT("knife"); }
		else if (i == 3) { Key = TEXT("G"); Wid = TEXT(""); bGrenade = true; }
		bool bOwned = true, bActive = false;
		if (bGrenade) { bOwned = P.Grenades > 0; IconKey = TEXT("grenade"); }
		else if (Wid.IsEmpty()) bOwned = false;
		else { IconKey = Wid; bActive = P.Current == Wid; }
		if (bActive)
		{
			Grad(CX, CY, ChipW, 38, FLinearColor(1.0f, 0.80f, 0.42f, 0.22f), FLinearColor(1.0f, 0.80f, 0.42f, 0.06f));
			Frame(CX, CY, ChipW, 38, FLinearColor(1.0f, 0.80f, 0.42f, 0.75f), 1.2f);
		}
		else
		{
			Grad(CX, CY, ChipW, 38, FLinearColor(0.10f, 0.12f, 0.15f, bOwned ? 0.50f : 0.26f), FLinearColor(0.03f, 0.04f, 0.05f, bOwned ? 0.36f : 0.16f));
			Frame(CX, CY, ChipW, 38, FLinearColor(1, 1, 1, bOwned ? 0.10f : 0.05f), 1.f);
		}
		Text(CX + 8, CY + 15, Key, 12, bActive ? CsCol::Amber : FLinearColor(0.70f, 0.74f, 0.80f, 0.8f), true);
		const FLinearColor ICol = bActive ? FLinearColor(1, 1, 1, 0.95f) : (bOwned ? FLinearColor(1, 1, 1, 0.55f) : FLinearColor(1, 1, 1, 0.22f));
		if (!IconKey.IsEmpty())
		{
			if (bGrenade)
			{
				Icon(IconKey, CX + 26, CY + 5, 28, 28, ICol);
				TextR(CX + 78, CY + 6, 20, 26, FString::FromInt(P.Grenades), 14, P.Grenades > 0 ? CsCol::Text : FLinearColor(1, 1, 1, 0.28f), true);
			}
			else
			{
				Icon(IconKey, CX + 23, CY + 5, 56, 28, ICol);
			}
		}
	}
	if (GM->BombCarrier == &P)
	{
		const float BX = X + W - 112.f, BY = Y - 38.f;
		Grad(BX, BY, 112, 30, FLinearColor(1.0f, 0.36f, 0.20f, 0.90f), FLinearColor(1.0f, 0.24f, 0.14f, 0.80f));
		Frame(BX, BY, 112, 30, FLinearColor(1, 1, 1, 0.22f), 1.f);
		Icon(TEXT("c4"), BX + 9, BY + 4, 22, 22, FLinearColor(1, 1, 1, 0.95f));
		Text(BX + 40, BY + 21, TEXT("C4"), 16, FLinearColor(0.10f, 0.04f, 0.02f), true);
	}
}

void ACsHud::DrawHint(const FActor& P, const FString& St)
{
	if (!P.bAlive) return;
	const FString Action = GM->GetInteractAction(P);
	FString Key, Hint;
	FLinearColor HCol = CsCol::Amber;
	if (Action == TEXT("plant")) { Key = TEXT("E"); Hint = TEXT("HOLD TO PLANT"); HCol = CsCol::T; }
	else if (Action == TEXT("defuse")) { Key = TEXT("E"); Hint = TEXT("HOLD TO DEFUSE"); HCol = CsCol::CT; }
	else if (GM->CanBuy(P)) { Key = TEXT("B"); Hint = FString::Printf(TEXT("BUY  %ds"), FMath::CeilToInt(GM->BuyTimeLeft())); }
	else return;
	const float TW = TextW(Hint, 18, true) / FMath::Max(0.001f, K);
	const float Total = 40.f + 12.f + TW + 28.f;
	const float X = 800.f - Total * 0.5f, Y = 900.f - 88.f;
	Glass(X, Y, Total, 42, HCol, 0.9f);
	const float KW = Keycap(X + 12, Y + 7, Key, 15, HCol);
	Text(X + 12 + KW + 12, Y + 27, Hint, 18, CsCol::Text, true);
}

// ============================================================================
// Crosshair / scope / hitmarker
// ============================================================================

void ACsHud::DrawAim(const FActor& P, const FString& St)
{
	if (!P.bAlive || !(St == TEXT("buy") || St == TEXT("live"))) return;
	const float CX = 800.f, CY = 450.f;
	const FWeaponDef& D = WDef(P.Current);
	const bool bScoped = P.bScoped && D.bScope;
	if (bScoped) DrawScope(CX, CY);
	else DrawCrosshair(CX, CY, P);
	if (GM->HitmarkerTimer > 0.f) DrawHitmarker(CX, CY);
	for (const FDamageDir& Hit : GM->DamageDirs)
	{
		const FVector Local = Hit.From - P.Pos;
		const float Ang = FMath::Atan2(Local.X, -Local.Z) - PI * 0.5f;
		const float Alpha = FMath::Clamp(Hit.Ttl, 0.f, 1.f) * 0.85f;
		Arc(CX, CY, 110.f, Ang - 0.32f, Ang + 0.32f, FLinearColor(CsCol::Red.R, CsCol::Red.G, CsCol::Red.B, Alpha), 9.f, 20);
	}
	if (P.ActionProgress > 0.f) DrawProgress(CX, CY, P.ActionProgress, P.ActionLabel);
	if (D.Name != TEXT("Knife"))
	{
		const FAmmo Am = GM->GetAmmo(P);
		if (P.ReloadTimer > 0.f && D.Reload > 0.f)
		{
			const float RP = FMath::Clamp(1.f - P.ReloadTimer / D.Reload, 0.f, 1.f);
			const float RW = 132.f;
			const float BX = CX - RW * 0.5f, BY = CY + 48.f;
			Rect(BX - 2, BY - 2, RW + 4, 8, FLinearColor(0, 0, 0, 0.55f));
			Rect(BX, BY, RW, 4, FLinearColor(1, 1, 1, 0.14f));
			Rect(BX, BY, RW * RP, 4, CsCol::Amber);
			DrawCenterText(CX, CY + 74.f, TEXT("RELOADING"), FLinearColor(1, 0.92f, 0.75f), 13);
		}
		else if (Am.Reserve <= 0 && Am.Mag <= 0)
		{
			DrawCenterText(CX, CY + 58.f, TEXT("OUT OF AMMO"), CsCol::Red, 15);
		}
	}
}

void ACsHud::DrawCrosshair(float CX, float CY, const FActor& P)
{
	const float Gap = 4.f + GM->CurrentSpread(P, false) * 420.f + P.RecoilKick * 6.f;
	const float Arm = 8.f;
	const FLinearColor Shadow(0, 0, 0, 0.72f);
	FLinearColor Col(0.42f, 1.0f, 0.52f, 0.96f);
	if (P.ReloadTimer > 0.f) Col = FLinearColor(1, 1, 1, 0.48f);
	const FVector2D Segs[4][2] = {
		{FVector2D(-Gap - Arm, 0), FVector2D(-Gap, 0)},
		{FVector2D(Gap, 0), FVector2D(Gap + Arm, 0)},
		{FVector2D(0, -Gap - Arm), FVector2D(0, -Gap)},
		{FVector2D(0, Gap), FVector2D(0, Gap + Arm)},
	};
	for (int32 i = 0; i < 4; ++i) Line(CX + Segs[i][0].X, CY + Segs[i][0].Y, CX + Segs[i][1].X, CY + Segs[i][1].Y, Shadow, 5.f);
	for (int32 i = 0; i < 4; ++i) Line(CX + Segs[i][0].X, CY + Segs[i][0].Y, CX + Segs[i][1].X, CY + Segs[i][1].Y, Col, 2.2f);
	Circle(CX, CY, 2.8f, Shadow, 12);
	Circle(CX, CY, 1.5f, Col, 12);
}

void ACsHud::DrawHitmarker(float CX, float CY)
{
	const float Total = GM->bHitmarkerKill ? 0.34f : 0.17f;
	const float T = FMath::Clamp(GM->HitmarkerTimer / Total, 0.f, 1.f);
	const float Grow = 1.f + (1.f - T) * 0.6f;
	const float Inner = 6.f * Grow;
	const float Outer = 15.f * Grow * (GM->bHitmarkerKill ? 1.25f : 1.f);
	FLinearColor Col;
	if (GM->bHitmarkerKill) Col = FLinearColor(1.0f, 0.25f, 0.20f, T);
	else if (GM->bHitmarkerHead) Col = FLinearColor(1.0f, 0.85f, 0.40f, T);
	else Col = FLinearColor(1.0f, 1.0f, 1.0f, T);
	const FVector2D Dirs[4] = { {1,1},{-1,1},{1,-1},{-1,-1} };
	for (int32 i = 0; i < 4; ++i) Line(CX + Dirs[i].X * Inner, CY + Dirs[i].Y * Inner, CX + Dirs[i].X * Outer, CY + Dirs[i].Y * Outer, FLinearColor(0, 0, 0, 0.6f * T), 4.5f);
	for (int32 i = 0; i < 4; ++i) Line(CX + Dirs[i].X * Inner, CY + Dirs[i].Y * Inner, CX + Dirs[i].X * Outer, CY + Dirs[i].Y * Outer, Col, 2.4f);
	if (GM->bHitmarkerKill) Arc(CX, CY, 22.f + (1.f - T) * 8.f, 0.f, 2.f * PI, FLinearColor(1.0f, 0.25f, 0.20f, T * 0.55f), 2.f, 32);
}

void ACsHud::DrawScope(float CX, float CY)
{
	const float R = FMath::Min(1600.f, 900.f) * 0.44f;
	const FLinearColor Black(0.01f, 0.012f, 0.015f, 1.f);
	Rect(0, 0, 1600, CY - R, Black);
	Rect(0, CY + R, 1600, 900 - (CY + R), Black);
	Rect(0, CY - R, CX - R, R * 2.f, Black);
	Rect(CX + R, CY - R, 1600 - (CX + R), R * 2.f, Black);
	// Soft circular cut-out: draw black ring segments between R*0.86 and R*1.02.
	const int32 Segs = 96;
	for (int32 i = 0; i < Segs; ++i)
	{
		const float A0 = 2.f * PI * i / Segs, A1 = 2.f * PI * (i + 1) / Segs;
		const float AM = (A0 + A1) * 0.5f;
		// Approximate the square-minus-circle corner with a quad fan from R*0.84 to R*1.05.
		const FVector2D P0(CX + FMath::Cos(A0) * R * 0.86f, CY + FMath::Sin(A0) * R * 0.86f);
		const FVector2D P1(CX + FMath::Cos(A1) * R * 0.86f, CY + FMath::Sin(A1) * R * 0.86f);
		const FVector2D Q0(CX + FMath::Cos(A0) * R * 1.08f, CY + FMath::Sin(A0) * R * 1.08f);
		const FVector2D Q1(CX + FMath::Cos(A1) * R * 1.08f, CY + FMath::Sin(A1) * R * 1.08f);
		Tri(P0, P1, Q1, Black);
		Tri(P0, Q1, Q0, Black);
		(void)AM;
	}
	Arc(CX, CY, R - 6.f, 0.f, 2.f * PI, FLinearColor(0, 0, 0, 0.34f), 14.f, 128);
	Arc(CX, CY, R * 0.94f, 0.f, 2.f * PI, FLinearColor(0, 0, 0, 0.20f), 24.f, 128);
	Arc(CX, CY, R * 0.90f, 0.f, 2.f * PI, FLinearColor(0.72f, 0.80f, 0.86f, 0.50f), 3.f, 128);
	Arc(CX, CY, R * 0.86f, 0.f, 2.f * PI, FLinearColor(0.55f, 0.68f, 0.78f, 0.14f), 2.f, 128);
	const FLinearColor LineC(0.02f, 0.02f, 0.025f, 0.94f);
	const float Gap = 7.f;
	const float RR = R * 0.90f;
	Line(CX - RR + 8, CY, CX - Gap, CY, LineC, 2.2f);
	Line(CX + Gap, CY, CX + RR - 8, CY, LineC, 2.2f);
	Line(CX, CY - RR + 8, CX, CY - Gap, LineC, 2.2f);
	Line(CX, CY + Gap, CX, CY + RR - 8, LineC, 2.2f);
	Line(CX - RR + 8, CY, CX - RR * 0.58f, CY, LineC, 6.f);
	Line(CX + RR * 0.58f, CY, CX + RR - 8, CY, LineC, 6.f);
	Line(CX, CY - RR + 8, CX, CY - RR * 0.58f, LineC, 6.f);
	Line(CX, CY + RR * 0.58f, CX, CY + RR - 8, LineC, 6.f);
	for (int32 i = 1; i < 5; ++i)
	{
		const float Off = RR * 0.58f * (float)i / 4.f + Gap;
		const float Tick = (i % 2 == 0) ? 8.f : 5.f;
		for (float Sgn : { -1.f, 1.f })
		{
			Line(CX + Sgn * Off, CY - Tick, CX + Sgn * Off, CY + Tick, LineC, 1.8f);
			Line(CX - Tick, CY + Sgn * Off, CX + Tick, CY + Sgn * Off, LineC, 1.8f);
		}
	}
	Circle(CX, CY, 2.6f, FLinearColor(1.0f, 0.25f, 0.18f, 0.95f), 12);
}

void ACsHud::DrawProgress(float CX, float CY, float Progress, const FString& Label)
{
	const float W = 260.f;
	const float BX = CX - W * 0.5f, BY = CY + 58.f;
	Rect(BX - 2, BY - 2, W + 4, 14, FLinearColor(0, 0, 0, 0.62f));
	Rect(BX, BY, W, 10, FLinearColor(1, 1, 1, 0.10f));
	const FLinearColor Col = Label == TEXT("plant") ? FLinearColor(1.0f, 0.72f, 0.22f) : FLinearColor(0.40f, 0.76f, 1.0f);
	Rect(BX, BY, W * FMath::Clamp(Progress, 0.f, 1.f), 10, Col);
	const FString Txt = Label == TEXT("plant")
		? FString::Printf(TEXT("PLANTING  %d%%"), FMath::RoundToInt(Progress * 100.f))
		: FString::Printf(TEXT("DEFUSING  %d%%"), FMath::RoundToInt(Progress * 100.f));
	DrawCenterText(CX, CY + 46.f, Txt, FLinearColor::White, 15);
}

void ACsHud::DrawCenterText(float CX, float YBaseline, const FString& Str, const FLinearColor& C, float Px)
{
	const float TW = TextW(Str, Px, true) / FMath::Max(0.001f, K);
	Text(CX - TW * 0.5f, YBaseline, Str, Px, C, true, false, 5.f, FLinearColor(0, 0, 0, 0.75f));
}

// ============================================================================
// Killfeed / banner / death strip
// ============================================================================

void ACsHud::DrawFeed()
{
	float Y = 36.f;
	for (const FKillfeedItem& It : GM->Killfeed)
	{
		const float Age = 6.f - It.Ttl;
		const float A = FMath::Clamp(It.Ttl / 0.6f, 0.f, 1.f) * FMath::Clamp(Age / 0.12f, 0.f, 1.f);
		if (A <= 0.f) continue;
		const FLinearColor KCol = It.KillerTeam == 0 ? CsCol::CT : (It.KillerTeam == 1 ? CsCol::T : CsCol::Text);
		const FLinearColor VCol = It.VictimTeam == 0 ? CsCol::CT : (It.VictimTeam == 1 ? CsCol::T : CsCol::Text);
		const float W = 440.f;
		const float X = 1600.f - 36.f - W;
		Grad(X, Y, W, 34, FLinearColor(0.06f, 0.07f, 0.09f, 0.74f * A), FLinearColor(0.02f, 0.025f, 0.035f, 0.58f * A));
		Frame(X, Y, W, 34, FLinearColor(1, 1, 1, 0.09f * A), 1.f);
		Rect(X, Y, 3, 34, FLinearColor(KCol.R, KCol.G, KCol.B, 0.85f * A));
		const float KW = TextW(It.Killer, 17, true) / FMath::Max(0.001f, K);
		Text(X + 14, Y + 24, It.Killer, 17, FLinearColor(KCol.R, KCol.G, KCol.B, A), true);
		const float VW = TextW(It.Victim, 17, true) / FMath::Max(0.001f, K);
		TextR(X + W - 14 - VW, Y + 4, VW, 26, It.Victim, 17, FLinearColor(VCol.R, VCol.G, VCol.B, A), true);
		float IX = X + 14 + KW + 14;
		if (It.Weapon == TEXT("C4"))
		{
			Icon(TEXT("c4"), IX + 9, Y + 5, 24, 24, FLinearColor(1, 0.72f, 0.36f, A));
			IX += 36;
		}
		else
		{
			Icon(It.Weapon, IX, Y + 5, 52, 26, FLinearColor(1, 1, 1, 0.95f * A));
			IX += 60;
		}
		if (It.bHeadshot) Icon(TEXT("crosshair"), IX, Y + 7, 21, 21, FLinearColor(1.0f, 0.86f, 0.42f, A));
		Y += 40.f;
	}
}

void ACsHud::DrawBanner()
{
	if (GM->BannerTimer <= 0.f || GM->BannerTitle.IsEmpty() || GM->bStartVisible) return;
	const float T = FMath::Clamp(GM->BannerTimer / FMath::Min(0.35f, GM->BannerDuration), 0.f, 1.f);
	const float A = FMath::Clamp(T, 0.f, 1.f);
	const float W = 760.f, H = 104.f;
	const float X = (1600.f - W) * 0.5f, Y = 148.f;
	const FLinearColor BC = GM->BannerColor;
	Grad(X, Y, W, H, FLinearColor(0.07f, 0.085f, 0.11f, 0.78f * A), FLinearColor(0.02f, 0.025f, 0.035f, 0.56f * A));
	Frame(X, Y, W, H, FLinearColor(BC.R, BC.G, BC.B, 0.45f * A), 1.f);
	Rect(X, Y + H - 3, W, 3, FLinearColor(BC.R, BC.G, BC.B, 0.92f * A));
	TextC(X, Y + 9, W, 48, GM->BannerTitle, 34, FLinearColor(1, 1, 1, A), true);
	TextC(X, Y + 56, W, 32, GM->BannerSub, 17, FLinearColor(0.75f, 0.80f, 0.87f, A));
}

void ACsHud::DrawDeathStrip()
{
	if (!GM->Player || GM->Player->bAlive) return;
	const float W = 560.f;
	const float X = (1600.f - W) * 0.5f, Y = 140.f;
	Grad(X, Y, W, 88, FLinearColor(0.10f, 0.035f, 0.03f, 0.78f), FLinearColor(0.025f, 0.02f, 0.025f, 0.62f));
	Frame(X, Y, W, 88, FLinearColor(CsCol::Red.R, CsCol::Red.G, CsCol::Red.B, 0.5f), 1.f);
	Icon(TEXT("skull"), X + 22, Y + 15, 28, 28, CsCol::Red);
	Text(X + 60, Y + 38, TEXT("YOU ARE DEAD"), 26, CsCol::Red, true);
	if (GM->Spectated)
	{
		const FString SpecTxt = TEXT("SPECTATING  ") + GM->Spectated->DisplayName.ToUpper();
		Text(X + 24, Y + 72, SpecTxt, 17, CsCol::Text, true);
		const float SW = TextW(SpecTxt, 17, true) / FMath::Max(0.001f, K);
		Text(X + 24 + SW + 18, Y + 72, TEXT("A / D OR WHEEL: SWITCH  ·  TAB: SCORE"), 13, CsCol::Dim);
	}
	if (GM->DeathKiller)
	{
		const int32 Dealt = FMath::Min(GM->DeathKiller->DamageDealtToPlayer, 100);
		TextC(X, Y + 88 + 10, W, 26, FString::Printf(TEXT("DAMAGE DEALT TO KILLER  %d / 100"), Dealt), 16, CsCol::Amber, true);
	}
}

// ============================================================================
// Buy menu
// ============================================================================

static const TCHAR* kBuyIds[10] = { TEXT("usp"), TEXT("glock"), TEXT("deagle"), TEXT("kevlar"), TEXT("helmet"), TEXT("mp9"), TEXT("ak47"), TEXT("m4"), TEXT("awp"), TEXT("grenade") };
static const TCHAR* kBuyKeys[10] = { TEXT("1"), TEXT("2"), TEXT("3"), TEXT("8"), TEXT("9"), TEXT("4"), TEXT("5"), TEXT("6"), TEXT("7"), TEXT("0") };

static FString BuyItemName(const FString& Id)
{
	if (Id == TEXT("kevlar")) return TEXT("Kevlar Vest");
	if (Id == TEXT("helmet")) return TEXT("Kevlar + Helmet");
	if (Id == TEXT("grenade")) return TEXT("HE Grenade");
	return WDef(Id).Name;
}

static int32 BuyItemPrice(const FString& Id)
{
	if (Id == TEXT("kevlar")) return 650;
	if (Id == TEXT("helmet")) return 1000;
	if (Id == TEXT("grenade")) return 300;
	return WDef(Id).Price;
}

static void BuyTileRect(int32 i, float& X, float& Y, float& W, float& H)
{
	const int32 Cols = 5;
	W = 316.f; H = 280.f;
	const float GX = 22.f, GY = 26.f;
	const float X0 = (1600.f - (Cols * W + (Cols - 1) * GX)) * 0.5f;
	const float Y0 = 232.f;
	X = X0 + (i % Cols) * (W + GX);
	Y = Y0 + (i / Cols) * (H + GY);
}

void ACsHud::DrawBuy()
{
	Grad(0, 0, 1600, 900, FLinearColor(0.015f, 0.022f, 0.034f, 0.66f), FLinearColor(0.006f, 0.010f, 0.018f, 0.80f));
	Rect(0, 0, 1600, 132, FLinearColor(0.03f, 0.04f, 0.055f, 0.55f));
	Rect(0, 132, 1600, 1, FLinearColor(1, 1, 1, 0.10f));
	Icon(TEXT("ammo"), 126, 46, 42, 42, CsCol::Amber);
	Text(182, 82, TEXT("BUY MENU"), 44, CsCol::Text, true);
	FActor* P = GM->Player;
	TextR(1600.f - 126.f - 384.f, 36, 384, 56, FString::Printf(TEXT("$%d"), P->Money), 48, CsCol::Money, true);
	Icon(TEXT("clock"), 1600.f - 126.f - 384.f, 52, 24, 24, CsCol::Amber);
	Text(1600.f - 126.f - 354.f, 72, FString::Printf(TEXT("BUY TIME  %ds"), FMath::CeilToInt(GM->BuyTimeLeft())), 18, CsCol::Amber, true);
	TextC(0, 102, 1600, 24, TEXT("1–0  QUICK BUY   ·   CLICK A TILE   ·   B / ESC  CLOSE"), 14, CsCol::Dim);
	for (int32 i = 0; i < 10; ++i)
	{
		const FString Id = kBuyIds[i];
		float X, Y, W, H;
		BuyTileRect(i, X, Y, W, H);
		const bool bHover = MouseV.X >= X && MouseV.X <= X + W && MouseV.Y >= Y && MouseV.Y <= Y + H;
		const bool bOwned = GM->IsItemOwned(Id);
		const bool bCan = GM->CanBuyItem(Id);
		const int32 Price = BuyItemPrice(Id);
		const bool bEnough = P->Money >= Price;
		FLinearColor Accent = CsCol::Amber;
		if (bOwned) Accent = CsCol::Green;
		else if (!bCan) Accent = FLinearColor(0.55f, 0.59f, 0.64f);
		if (bHover && bCan)
		{
			Grad(X, Y, W, H, FLinearColor(Accent.R * 0.32f, Accent.G * 0.32f, Accent.B * 0.32f, 0.88f), FLinearColor(0.03f, 0.04f, 0.055f, 0.86f));
			Frame(X, Y, W, H, FLinearColor(Accent.R, Accent.G, Accent.B, 0.95f), 2.f);
			Rect(X, Y, W, 3, Accent);
		}
		else if (bHover && bOwned)
		{
			Grad(X, Y, W, H, FLinearColor(0.12f, 0.24f, 0.16f, 0.72f), FLinearColor(0.03f, 0.06f, 0.04f, 0.66f));
			Frame(X, Y, W, H, FLinearColor(CsCol::Green.R, CsCol::Green.G, CsCol::Green.B, 0.75f), 1.6f);
		}
		else
		{
			const float AT = bOwned ? 0.45f : 0.62f;
			Grad(X, Y, W, H, FLinearColor(0.095f, 0.115f, 0.145f, AT), FLinearColor(0.025f, 0.032f, 0.045f, AT - 0.10f));
			Frame(X, Y, W, H, FLinearColor(1, 1, 1, bEnough ? 0.11f : 0.06f), 1.f);
		}
		// Keycap.
		{
			const float KX = X + 14, KY = Y + 14, KW = 34, KH = 30;
			Grad(KX, KY, KW, KH, FLinearColor(0.22f, 0.25f, 0.30f, 0.95f), FLinearColor(0.09f, 0.11f, 0.14f, 0.95f));
			Frame(KX, KY, KW, KH, FLinearColor(1, 1, 1, 0.22f), 1.f);
			TextC(KX, KY, KW, KH, kBuyKeys[i], 16, (bHover || bOwned) ? Accent : CsCol::Text, true);
		}
		const FLinearColor ICol = (bCan || bOwned) ? FLinearColor(1, 1, 1, 0.95f) : FLinearColor(1, 1, 1, 0.36f);
		const bool bSmall = Id == TEXT("kevlar") || Id == TEXT("helmet") || Id == TEXT("grenade");
		if (bSmall) Icon(Id, X + W * 0.5f - 48, Y + 58, 96, 96, ICol);
		else Icon(Id, X + W * 0.5f - 104, Y + 58, 208, 104, ICol);
		TextC(X, Y + 176, W, 30, BuyItemName(Id).ToUpper(), 19, bEnough ? CsCol::Text : FLinearColor(0.65f, 0.69f, 0.74f), true);
		if (bOwned)
		{
			Icon(TEXT("check"), X + W * 0.5f - 62, Y + 214, 24, 24, CsCol::Green);
			Text(X + W * 0.5f - 32, Y + 233, TEXT("OWNED"), 20, CsCol::Green, true);
		}
		else if (bCan)
		{
			TextC(X, Y + 212, W, 34, FString::Printf(TEXT("$%d"), Price), 26, bEnough ? CsCol::Money : CsCol::Red, true);
		}
		else
		{
			TextC(X, Y + 212, W, 34, TEXT("BUY TIME OVER"), 17, FLinearColor(0.62f, 0.66f, 0.72f), true);
		}
		if (GM)
		{
			FButton B;
			B.Id = TEXT("buy:") + Id; B.Pos = FVector2D(X, Y); B.Size = FVector2D(W, H); B.bEnabled = bCan;
			GM->Buttons.Add(B);
		}
	}
}

// ============================================================================
// Scoreboard / pause / settings / end
// ============================================================================

void ACsHud::DrawScoreboard()
{
	Rect(0, 0, 1600, 900, FLinearColor(0.008f, 0.012f, 0.02f, 0.62f));
	const float PW = 820.f, PH = 700.f;
	const float X = (1600.f - PW) * 0.5f, Y = 120.f;
	Grad(X, Y, PW, PH, FLinearColor(0.07f, 0.085f, 0.11f, 0.90f), FLinearColor(0.025f, 0.032f, 0.045f, 0.84f));
	Frame(X, Y, PW, PH, FLinearColor(1, 1, 1, 0.14f), 1.f);
	Rect(X, Y, PW, 3, CsCol::Amber);
	Icon(TEXT("shield"), X + 26, Y + 20, 28, 28, CsCol::CT);
	Text(X + 62, Y + 44, FString::Printf(TEXT("CT  %d"), GM->ScoreCT), 26, CsCol::CT, true);
	Icon(TEXT("crosshair"), X + PW - 172, Y + 20, 28, 28, CsCol::T);
	Text(X + PW - 134, Y + 44, FString::Printf(TEXT("T  %d"), GM->ScoreT), 26, CsCol::T, true);
	TextC(X, Y + 16, PW, 34, FString::Printf(TEXT("ROUND %d  ·  FIRST TO %d"), GM->RoundNo, CsConst::WIN_ROUNDS), 17, CsCol::Dim, true);
	Rect(X + 22, Y + 62, PW - 44, 1, FLinearColor(1, 1, 1, 0.12f));
	TArray<FActor*> Rows = GM->Actors;
	Rows.Sort([](const FActor& A, const FActor& B)
	{
		if (A.Team != B.Team) return A.Team < B.Team;
		if (A.Kills != B.Kills) return A.Kills > B.Kills;
		return A.Deaths < B.Deaths;
	});
	float RY = Y + 76.f;
	const float ColX[6] = { X + 24, X + 366, X + 430, X + 510, X + 600, X + 740 };
	Text(ColX[0], RY + 16, TEXT("PLAYER"), 13, CsCol::Dim, true);
	Text(ColX[2], RY + 16, TEXT("K"), 13, CsCol::Dim, true);
	Text(ColX[3], RY + 16, TEXT("D"), 13, CsCol::Dim, true);
	Text(ColX[4], RY + 16, TEXT("MONEY"), 13, CsCol::Dim, true);
	Text(ColX[5], RY + 16, TEXT("WEAPON"), 13, CsCol::Dim, true);
	RY += 26.f;
	for (FActor* A : Rows)
	{
		if (!A) continue;
		const float AX = X + 18, AY = RY, AW = PW - 36, AH = 44;
		const FLinearColor TeamCol = A->Team == 0 ? CsCol::CT : CsCol::T;
		if (A == GM->Player)
		{
			Grad(AX, AY, AW, AH, FLinearColor(TeamCol.R, TeamCol.G, TeamCol.B, 0.20f), FLinearColor(TeamCol.R, TeamCol.G, TeamCol.B, 0.05f));
			Frame(AX, AY, AW, AH, FLinearColor(TeamCol.R, TeamCol.G, TeamCol.B, 0.45f), 1.f);
		}
		else
		{
			Grad(AX, AY, AW, AH, FLinearColor(1, 1, 1, 0.035f), FLinearColor(1, 1, 1, 0.012f));
		}
		Rect(AX, AY, 4, AH, TeamCol);
		const FLinearColor NameCol = A->bAlive ? CsCol::Text : FLinearColor(0.56f, 0.60f, 0.66f, 0.65f);
		Icon(A->bAlive ? (A->bHelmet ? TEXT("helmet") : TEXT("shield")) : TEXT("skull"), AX + 14, AY + 10, 24, 24, A->bAlive ? TeamCol : FLinearColor(0.55f, 0.58f, 0.64f, 0.6f));
		Text(AX + 48, AY + 29, A->DisplayName, 19, NameCol, true);
		Text(ColX[2], AY + 29, FString::FromInt(A->Kills), 20, CsCol::Text, true);
		Text(ColX[3], AY + 29, FString::FromInt(A->Deaths), 20, CsCol::Dim, true);
		Text(ColX[4], AY + 29, FString::Printf(TEXT("$%d"), A->Money), 18, A->bAlive ? CsCol::Money : FLinearColor(0.55f, 0.72f, 0.58f, 0.7f), true);
		if (A->bAlive) Icon(A->Current, ColX[5] - 4, AY + 9, 48, 24, FLinearColor(1, 1, 1, 0.9f));
		else Text(ColX[5], AY + 28, TEXT("—"), 18, FLinearColor(1, 1, 1, 0.3f), true);
		RY += 48.f;
	}
}

void ACsHud::DrawSettings()
{
	Rect(0, 0, 1600, 900, FLinearColor(0.008f, 0.012f, 0.02f, 0.72f));
	const float W = 1080.f, H = 760.f;
	const float X0 = (1600.f - W) * 0.5f, Y0 = (900.f - H) * 0.5f;
	Grad(X0, Y0, W, H, FLinearColor(0.07f, 0.085f, 0.112f, 0.96f), FLinearColor(0.022f, 0.03f, 0.042f, 0.94f));
	Frame(X0, Y0, W, H, FLinearColor(1, 1, 1, 0.14f), 1.f);
	Rect(X0, Y0, W, 4, CsCol::Amber);
	Icon(TEXT("gear"), X0 + 34, Y0 + 26, 36, 36, CsCol::Amber);
	Text(X0 + 82, Y0 + 56, TEXT("GRAPHICS & PERFORMANCE"), 36, CsCol::Text, true);
	TextR(X0 + W - 360, Y0 + 32, 326, 30, FString::Printf(TEXT("DESKTOP  ·  PROFILE %s"), *GM->Settings.PresetLabel()), 15, CsCol::Dim, true);
	Rect(X0 + 34, Y0 + 76, W - 68, 1, FLinearColor(1, 1, 1, 0.12f));
	Text(X0 + 38, Y0 + 108, TEXT("QUALITY PRESET"), 15, CsCol::Dim, true);
	const float PW = 312.f, Gap = 16.f;
	const float PX = X0 + (W - (PW * 3.f + Gap * 2.f)) * 0.5f;
	SBtn(TEXT("preset_low"), PX, Y0 + 120, PW, 62, TEXT("LOW  ·  FAST"), CsCol::Green, GM->Settings.Preset == TEXT("low"));
	SBtn(TEXT("preset_medium"), PX + PW + Gap, Y0 + 120, PW, 62, TEXT("MEDIUM  ·  BALANCED"), CsCol::Amber, GM->Settings.Preset == TEXT("medium"));
	SBtn(TEXT("preset_high"), PX + (PW + Gap) * 2.f, Y0 + 120, PW, 62, TEXT("HIGH  ·  FIDELITY"), CsCol::T, GM->Settings.Preset == TEXT("high"));
	Rect(X0 + 34, Y0 + 200, W - 68, 1, FLinearColor(1, 1, 1, 0.10f));

	const float ColW = 470.f, LX = X0 + 40.f, RX = X0 + W - 40.f - ColW, CtrlW = 180.f, RowH = 64.f, Step = 80.f;
	float RY = Y0 + 216.f;
	auto Label = [this](float X, float Y, const TCHAR* Title, const TCHAR* Sub)
	{
		Text(X, Y + 26, Title, 22, CsCol::Text, true);
		if (Sub && Sub[0]) Text(X, Y + 49, Sub, 14, CsCol::Dim);
	};
	Label(LX, RY, TEXT("3D RESOLUTION"), TEXT("Internal render scale (lower = faster)"));
	SBtn(TEXT("scale_down"), LX + ColW - 180, RY + 6, 52, 52, TEXT("-"), CsCol::Amber, false, GM->Settings.RenderScale > 0.51f);
	TextC(LX + ColW - 124, RY + 6, 68, 52, FString::Printf(TEXT("%d%%"), FMath::RoundToInt(GM->Settings.RenderScale * 100.f)), 22, CsCol::Amber, true);
	SBtn(TEXT("scale_up"), LX + ColW - 52, RY + 6, 52, 52, TEXT("+"), CsCol::Amber, false, GM->Settings.RenderScale < 0.99f);
	RY += Step;
	Label(LX, RY, TEXT("SHADOWS"), TEXT("Sun shadows (main GPU cost)"));
	SBtn(TEXT("toggle_shadows"), LX + ColW - CtrlW, RY + 6, CtrlW, 52, GM->Settings.bShadows ? TEXT("ON") : TEXT("OFF"), GM->Settings.bShadows ? CsCol::Green : FLinearColor(0.55f, 0.60f, 0.66f), GM->Settings.bShadows);
	RY += Step;
	Label(LX, RY, TEXT("ANTI-ALIASING"), TEXT("MSAA 3D"));
	SBtn(TEXT("cycle_msaa"), LX + ColW - CtrlW, RY + 6, CtrlW, 52, GM->Settings.MsaaLabel(), CsCol::T, GM->Settings.Msaa > 0);
	RY += Step;
	Label(LX, RY, TEXT("FPS LIMIT"), TEXT("Caps GPU load and heat"));
	SBtn(TEXT("cycle_fps"), LX + ColW - CtrlW, RY + 6, CtrlW, 52, GM->Settings.FpsLabel(), CsCol::Amber, GM->Settings.FpsLimit > 0);

	RY = Y0 + 216.f;
	Label(RX, RY, TEXT("ATMOSPHERIC FOG"), TEXT("Distance haze"));
	SBtn(TEXT("toggle_fog"), RX + ColW - CtrlW, RY + 6, CtrlW, 52, GM->Settings.bFog ? TEXT("ON") : TEXT("OFF"), GM->Settings.bFog ? CsCol::Green : FLinearColor(0.55f, 0.60f, 0.66f), GM->Settings.bFog);
	RY += Step;
	Label(RX, RY, TEXT("COMBAT EFFECTS"), TEXT("Particles, flashes, bullet decals"));
	SBtn(TEXT("toggle_effects"), RX + ColW - CtrlW, RY + 6, CtrlW, 52, GM->Settings.bEffects ? TEXT("ON") : TEXT("OFF"), GM->Settings.bEffects ? CsCol::Green : FLinearColor(0.55f, 0.60f, 0.66f), GM->Settings.bEffects);
	RY += Step;
	Label(RX, RY, TEXT("TEXTURE FILTERING"), TEXT("Anisotropic filtering"));
	SBtn(TEXT("toggle_aniso"), RX + ColW - CtrlW, RY + 6, CtrlW, 52, GM->Settings.bAniso ? TEXT("ON") : TEXT("OFF"), GM->Settings.bAniso ? CsCol::Green : FLinearColor(0.55f, 0.60f, 0.66f), GM->Settings.bAniso);
	RY += Step;
	Text(RX, RY + 20, TEXT("TIP"), 14, CsCol::Amber, true);
	Text(RX, RY + 42, TEXT("Lower 3D resolution and turn OFF shadows first if the game feels slow."), 14, CsCol::Dim);

	const float FY = Y0 + H - 98.f, BW = 300.f, BGap = 16.f;
	const float BX = X0 + (W - (BW * 3.f + BGap * 2.f)) * 0.5f;
	SBtn(TEXT("settings_back"), BX, FY, BW, 64, TEXT("BACK"), CsCol::Amber, true);
	SBtn(TEXT("settings_defaults"), BX + BW + BGap, FY, BW, 64, TEXT("RECOMMENDED"), CsCol::Green);
	SBtn(TEXT("toggle_fullscreen"), BX + (BW + BGap) * 2.f, FY, BW, 64, TEXT("FULLSCREEN"), CsCol::T);
}

void ACsHud::DrawPause()
{
	Rect(0, 0, 1600, 900, FLinearColor(0.008f, 0.012f, 0.02f, 0.66f));
	const float W = 520.f, H = 488.f;
	const float X = (1600.f - W) * 0.5f, Y = (900.f - H) * 0.5f;
	Grad(X, Y, W, H, FLinearColor(0.07f, 0.085f, 0.11f, 0.92f), FLinearColor(0.025f, 0.032f, 0.045f, 0.88f));
	Frame(X, Y, W, H, FLinearColor(1, 1, 1, 0.14f), 1.f);
	Rect(X, Y, W, 3, CsCol::Amber);
	TextC(X, Y + 24, W, 44, TEXT("PAUSED"), 34, CsCol::Text, true);
	TextC(X, Y + 70, W, 24, FString::Printf(TEXT("CT %d  —  %d  T"), GM->ScoreCT, GM->ScoreT), 16, CsCol::Dim, true);
	Button(TEXT("resume"), X + 40, Y + 118, W - 80, 68, TEXT("RESUME"), TEXT("play"), CsCol::Green);
	Button(TEXT("settings"), X + 40, Y + 198, W - 80, 68, TEXT("SETTINGS"), TEXT("gear"), CsCol::Amber);
	Button(TEXT("restart"), X + 40, Y + 278, W - 80, 68, TEXT("RESTART"), TEXT("restart"), CsCol::Amber);
	Button(TEXT("menu"), X + 40, Y + 358, W - 80, 68, TEXT("MAIN MENU"), TEXT("home"), CsCol::T);
}

void ACsHud::DrawEnd()
{
	Rect(0, 0, 1600, 900, FLinearColor(0.008f, 0.012f, 0.02f, 0.70f));
	const bool bWin = GM->EndWinner == (GM->Player ? GM->Player->Team : 0);
	const FLinearColor Col = bWin ? CsCol::Green : CsCol::Red;
	const float W = 660.f, H = 470.f;
	const float X = (1600.f - W) * 0.5f, Y = (900.f - H) * 0.5f;
	Grad(X, Y, W, H, FLinearColor(0.075f, 0.09f, 0.115f, 0.94f), FLinearColor(0.022f, 0.03f, 0.042f, 0.90f));
	Frame(X, Y, W, H, FLinearColor(Col.R, Col.G, Col.B, 0.55f), 1.4f);
	Rect(X, Y, W, 4, Col);
	Icon(bWin ? TEXT("star") : TEXT("skull"), X + W * 0.5f - 26, Y + 28, 52, 52, Col);
	TextC(X, Y + 90, W, 54, bWin ? TEXT("VICTORY") : TEXT("DEFEAT"), 48, Col, true);
	TextC(X, Y + 150, W, 34, FString::Printf(TEXT("CT %d  —  %d  T"), GM->ScoreCT, GM->ScoreT), 26, CsCol::Text, true);
	TextC(X, Y + 190, W, 26, TEXT("MATCH COMPLETE"), 15, CsCol::Dim, true);
	Button(TEXT("again"), X + 34, Y + 256, W - 68, 74, TEXT("PLAY AGAIN"), TEXT("restart"), CsCol::Amber);
	Button(TEXT("menu"), X + 34, Y + 350, W - 68, 74, TEXT("MAIN MENU"), TEXT("home"), CsCol::CT);
}
