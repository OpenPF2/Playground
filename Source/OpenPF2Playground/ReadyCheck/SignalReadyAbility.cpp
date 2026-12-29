// OpenPF2 for UE Game Logic, Copyright 2026, Guy Elsmore-Paddock. All Rights Reserved.
//
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not
// distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include "SignalReadyAbility.h"

#include "ReadyCheckCharacter.h"

USignalReadyAbility::USignalReadyAbility()
{
	this->InstancingPolicy  = EGameplayAbilityInstancingPolicy::InstancedPerActor;
	this->NetExecutionPolicy = EGameplayAbilityNetExecutionPolicy::ServerOnly;
}

void USignalReadyAbility::CommitExecute(
	const FGameplayAbilitySpecHandle      Handle,
	const FGameplayAbilityActorInfo*      ActorInfo,
	const FGameplayAbilityActivationInfo  ActivationInfo
)
{
	Super::CommitExecute(Handle, ActorInfo, ActivationInfo);

	if (AReadyCheckCharacter* Character = Cast<AReadyCheckCharacter>(ActorInfo->AvatarActor.Get()))
	{
		Character->SignalReady();
	}
}
