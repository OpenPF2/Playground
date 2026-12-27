// OpenPF2 for UE Game Logic, Copyright 2026, Guy Elsmore-Paddock. All Rights Reserved.
//
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not
// distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include "ReadyCheckCharacter.h"

#include <AbilitySystemComponent.h>
#include <TimerManager.h>

#include <GameFramework/CharacterMovementComponent.h>
#include <GameFramework/PlayerState.h>
#include <UObject/ConstructorHelpers.h>

#include <Net/UnrealNetwork.h>

#include "OpenPF2Playground/OpenPF2Playground.h"
#include "SignalReadyAbility.h"

AReadyCheckCharacter::AReadyCheckCharacter()
{
	// The character can run on the empty engine Entry map without a floor or movement input.
	this->SetActorEnableCollision(false);
	this->GetCharacterMovement()->GravityScale = 0.0f;

	static ConstructorHelpers::FClassFinder<USignalReadyAbility> Ability(
		TEXT("/Game/OpenPF2Playground/ReadyCheck/GA_SignalReady")
	);
	if (Ability.Succeeded())
	{
		this->AdditionalGameplayAbilities.Add(Ability.Class);
	}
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

void AReadyCheckCharacter::RequestReady()
{
	UAbilitySystemComponent* Asc = this->GetAbilitySystemComponent();

	if (!this->IsLocallyControlled() || (this->GetPlayerState() == nullptr) || (Asc->GetAvatarActor() != this))
	{
		return;
	}

	for (const FGameplayAbilitySpec& Spec : Asc->GetActivatableAbilities())
	{
		if ((Spec.Ability != nullptr) && Spec.Ability->IsA<USignalReadyAbility>())
		{
			this->GetWorldTimerManager().ClearTimer(this->GrantTimer);
			this->bRequested = true;
			UE_LOG(LogPf2Playground, Display, TEXT("ReadyCheck Request Player=%d"), this->GetPlayerState()->GetPlayerId());

			if (!Asc->TryActivateAbility(Spec.Handle))
			{
				UE_LOG(LogPf2Playground, Error, TEXT("Could not request the readiness ability."));
			}
			return;
		}
	}
}

void AReadyCheckCharacter::OnRep_Ready()
{
	if (this->bReady && this->IsLocallyControlled() && (this->GetPlayerState() != nullptr))
	{
		UE_LOG(LogPf2Playground, Display, TEXT("ReadyCheck Received Player=%d"), this->GetPlayerState()->GetPlayerId());
	}
}
