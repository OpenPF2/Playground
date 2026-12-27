// OpenPF2 for UE Game Logic, Copyright 2026, Guy Elsmore-Paddock. All Rights Reserved.
//
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not
// distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include "ReadyCheckCharacter.h"

#include <AbilitySystemComponent.h>
#include <TimerManager.h>

#include <GameFramework/CharacterMovementComponent.h>
#include <GameFramework/PlayerState.h>

#include <Net/UnrealNetwork.h>

#include "OpenPF2Playground/OpenPF2Playground.h"
#include "SignalReadyAbility.h"
#include "SignalReadyGrantComponent.h"

AReadyCheckCharacter::AReadyCheckCharacter()
{
	// The character can run on the empty engine Entry map without a floor or movement input.
	this->SetActorEnableCollision(false);
	this->GetCharacterMovement()->GravityScale = 0.0f;

	this->ReadyGrant = this->CreateDefaultSubobject<USignalReadyGrantComponent>(TEXT("ReadyGrant"));
}

void AReadyCheckCharacter::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);

	DOREPLIFETIME(AReadyCheckCharacter, bReady);
}

void AReadyCheckCharacter::SignalReady()
{
	if (!this->HasAuthority() || (this->GetPlayerState() == nullptr))
	{
		return;
	}

	this->bReady = true;
	UE_LOG(LogPf2Playground, Display, TEXT("ReadyCheck Commit Player=%d"), this->GetPlayerState()->GetPlayerId());

	if (this->IsLocallyControlled())
	{
		this->OnRep_Ready();
	}
}

void AReadyCheckCharacter::PawnClientRestart()
{
	Super::PawnClientRestart();

	if (this->IsLocallyControlled() && !this->bRequested)
	{
		constexpr float GrantPollSeconds = 0.1f;
		this->GetWorldTimerManager().SetTimer(
			this->GrantTimer,
			this,
			&AReadyCheckCharacter::RequestReady,
			GrantPollSeconds,
			true
		);
	}
}

#if !UE_BUILD_SHIPPING
void AReadyCheckCharacter::PossessedBy(AController* NewController)
{
	Super::PossessedBy(NewController);

	this->VerifyReadyGrant(TEXT("ServerGrant"));
}

void AReadyCheckCharacter::VerifyReadyGrant(const TCHAR* Observation)
{
	if (!FParse::Param(FCommandLine::Get(), TEXT("VerifyReadyGrant")))
	{
		return;
	}

	const auto ReadHandle = [this]()
	{
		FGameplayAbilitySpecHandle Result;
		for (const FGameplayAbilitySpec& Spec : this->GetAbilitySystemComponent()->GetActivatableAbilities())
		{
			if (Spec.Ability && Spec.Ability->IsA<USignalReadyAbility>())
			{
				if (Result.IsValid() || !Spec.Handle.IsValid() || (Spec.SourceObject.Get() != this->ReadyGrant.Get()))
				{
					return FGameplayAbilitySpecHandle();
				}
				Result = Spec.Handle;
			}
		}
		return Result;
	};

	const FGameplayAbilitySpecHandle Initial = ReadHandle();
	this->InitializeOrRefreshAbilities();
	this->InitializeOrRefreshAbilities();

	if (!Initial.IsValid() || (ReadHandle() != Initial) || (this->GetPlayerState() == nullptr))
	{
		UE_LOG(LogPf2Playground, Error, TEXT("ReadyCheck InvalidGrant %s"), Observation);
		return;
	}

	UE_LOG(LogPf2Playground, Display, TEXT("ReadyCheck %s Player=%d"), Observation, this->GetPlayerState()->GetPlayerId());
}
#endif

void AReadyCheckCharacter::RequestReady()
{
	UAbilitySystemComponent* Asc = this->GetAbilitySystemComponent();

	if (!this->IsLocallyControlled() || (this->GetPlayerState() == nullptr) || (Asc->GetAvatarActor() != this))
	{
		return;
	}

	const FGameplayAbilitySpec* Spec = Asc->FindAbilitySpecFromClass(this->ReadyGrant->Ability);
	if ((Spec == nullptr) || !Spec->SourceObject.IsValid())
	{
		return;
	}

	const FGameplayAbilitySpecHandle Handle = Spec->Handle;
	this->GetWorldTimerManager().ClearTimer(this->GrantTimer);
	this->bRequested = true;
#if !UE_BUILD_SHIPPING
	this->VerifyReadyGrant(TEXT("OwnerGrant"));
#endif
	UE_LOG(LogPf2Playground, Display, TEXT("ReadyCheck Request Player=%d"), this->GetPlayerState()->GetPlayerId());

	if (!Asc->TryActivateAbility(Handle))
	{
		UE_LOG(LogPf2Playground, Error, TEXT("Could not request the readiness ability."));
	}
}

void AReadyCheckCharacter::OnRep_Ready()
{
	if (this->bReady && this->IsLocallyControlled() && (this->GetPlayerState() != nullptr))
	{
		UE_LOG(LogPf2Playground, Display, TEXT("ReadyCheck Received Player=%d"), this->GetPlayerState()->GetPlayerId());
	}
}
