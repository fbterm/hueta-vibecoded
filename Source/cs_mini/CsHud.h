#pragma once

#include "CoreMinimal.h"
#include "GameFramework/HUD.h"
#include "CsHud.generated.h"

class ACsGameMode;
class UTexture2D;
class UFont;
struct FSlateFontInfo;

UCLASS()
class CS_MINI_API ACsHud : public AHUD
{
	GENERATED_BODY()

public:
	ACsHud();
	virtual void DrawHUD() override;

private:
	UPROPERTY() TObjectPtr<ACsGameMode> GM;
	UPROPERTY() TObjectPtr<UFont> FontRegular;
	UPROPERTY() TObjectPtr<UFont> FontMono;
	UPROPERTY() TMap<FString, TObjectPtr<UTexture2D>> IconCache;

	float K = 1.f;
	float OffX = 0.f;
	float OffY = 0.f;
	FVector2D MouseV = FVector2D::ZeroVector;

	// ---- primitives (virtual 1600x900 coordinates) ----
	FSlateFontInfo MakeFont(float Px, bool bBold, bool bMono) const;
	FVector2D VP(float X, float Y) const { return FVector2D(OffX + X * K, OffY + Y * K); }
	float VS(float V) const { return V * K; }
	void Rect(float X, float Y, float W, float H, const FLinearColor& C);
	void Grad(float X, float Y, float W, float H, const FLinearColor& Top, const FLinearColor& Bot);
	void Frame(float X, float Y, float W, float H, const FLinearColor& C, float Thick = 1.f);
	void Glass(float X, float Y, float W, float H, const FLinearColor& Accent = FLinearColor(0, 0, 0, 0), float Strength = 1.f);
	void Text(float X, float YBaseline, const FString& Str, float Px, const FLinearColor& C, bool bBold = false, bool bMono = false, float Outline = 0.f, const FLinearColor& OutlineCol = FLinearColor(0, 0, 0, 0.65f));
	void TextC(float X, float Y, float W, float H, const FString& Str, float Px, const FLinearColor& C, bool bBold = false, bool bMono = false, float Outline = 0.f);
	void TextR(float X, float Y, float W, float H, const FString& Str, float Px, const FLinearColor& C, bool bBold = false, bool bMono = false, float Outline = 0.f);
	float TextW(const FString& Str, float Px, bool bBold = false, bool bMono = false) const;
	void Icon(const FString& Name, float X, float Y, float W, float H, const FLinearColor& C = FLinearColor::White);
	void Circle(float CX, float CY, float R, const FLinearColor& C, int32 Sides = 24);
	void Line(float X1, float Y1, float X2, float Y2, const FLinearColor& C, float Thick = 1.f);
	void Arc(float CX, float CY, float R, float A0, float A1, const FLinearColor& C, float Thick, int32 Segs = 24);
	void Tri(const FVector2D& A, const FVector2D& B, const FVector2D& C, const FLinearColor& Col);
	float Keycap(float X, float Y, const FString& Str, float Px, const FLinearColor& Accent);
	void Button(const FString& Id, float X, float Y, float W, float H, const FString& Label, const FString& IconName, const FLinearColor& Accent, bool bEnabled = true);
	void SBtn(const FString& Id, float X, float Y, float W, float H, const FString& Label, const FLinearColor& Accent, bool bActive = false, bool bEnabled = true);

	// ---- screens ----
	void DrawWorldOverlay();
	void DrawStart();
	void DrawGameHud(const FString& St);
	void DrawTopBar(const FString& St, int32 CtAlive, int32 TAlive);
	void DrawRadar(float X, float Y, float W, float H, const struct FActor& P);
	void DrawVitals(const struct FActor& P);
	void DrawWeaponPanel(const struct FActor& P);
	void DrawHint(const struct FActor& P, const FString& St);
	void DrawAim(const struct FActor& P, const FString& St);
	void DrawCrosshair(float CX, float CY, const struct FActor& P);
	void DrawHitmarker(float CX, float CY);
	void DrawScope(float CX, float CY);
	void DrawProgress(float CX, float CY, float Progress, const FString& Label);
	void DrawCenterText(float CX, float YBaseline, const FString& Str, const FLinearColor& C, float Px);
	void DrawFeed();
	void DrawBanner();
	void DrawDeathStrip();
	void DrawBuy();
	void DrawScoreboard();
	void DrawSettings();
	void DrawPause();
	void DrawEnd();
};
