// OpenPF2 for UE Game Logic, Copyright 2026, Guy Elsmore-Paddock. All Rights Reserved.
//
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not
// distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.

#pragma once

#include "Abilities/PF2GameplayAbilityBase.h"

#include "SignalReadyAbility.generated.h"

/**
 * Lets a player signal readiness through a server-authoritative ability.
 *
 * A Blueprint child controls when to commit and end the activation. A successful commit marks
 * the owning participant ready for everyone in the session.
 */
UCLASS(Abstract, Blueprintable)
class USignalReadyAbility : public UPF2GameplayAbilityBase
{
	GENERATED_BODY()

public:
	explicit USignalReadyAbility();

protected:
	// =================================================================================================================
	// Protected Methods - UGameplayAbility Overrides
	// =================================================================================================================
	virtual void CommitExecute(
		FGameplayAbilitySpecHandle            Handle,
		const FGameplayAbilityActorInfo*      ActorInfo,
		FGameplayAbilityActivationInfo        ActivationInfo
	) override;
};
