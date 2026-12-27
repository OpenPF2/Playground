// OpenPF2 for UE Game Logic, Copyright 2026, Guy Elsmore-Paddock. All Rights Reserved.
//
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not
// distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.

#pragma once

#include "PF2CharacterBase.h"

#include "ReadyCheckCharacter.generated.h"

class USignalReadyGrantComponent;

/** A sample participant who signals readiness once the owning player receives the ability grant. */
UCLASS()
class AReadyCheckCharacter : public APF2CharacterBase
{
	GENERATED_BODY()

private:
	/** Grant source shared by the server and the owner's local replica. */
	UPROPERTY(VisibleAnywhere, Category="Ready Check")
	TObjectPtr<USignalReadyGrantComponent> ReadyGrant;

	/** Public readiness state committed by the server. */
	UPROPERTY(ReplicatedUsing=OnRep_Ready)
	bool bReady = false;

	/** Polls for possession and the replicated ability, which may arrive in either order. */
	FTimerHandle GrantTimer;

	/** Repeated client restarts must not send a second request for this pawn. */
	bool bRequested = false;

public:
	explicit AReadyCheckCharacter();

	// =================================================================================================================
	// Public Methods - AActor Overrides
	// =================================================================================================================
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	/** Records a successful readiness commit on authority. */
	void SignalReady();

	// =================================================================================================================
	// Public Methods - APawn Overrides
	// =================================================================================================================
	virtual void PawnClientRestart() override;

#if !UE_BUILD_SHIPPING
	virtual void PossessedBy(AController* NewController) override;
#endif

private:
#if !UE_BUILD_SHIPPING
	/** In Gauntlet, check that refreshing preserves exactly one usable grant from the local component. */
	void VerifyReadyGrant(const TCHAR* Observation);
#endif

	/** Requests the ability through the local player's ability system once its spec is available. */
	void RequestReady();

	/** Reports the readiness result seen by the owning player, including a local listen host. */
	UFUNCTION()
	void OnRep_Ready();
};
