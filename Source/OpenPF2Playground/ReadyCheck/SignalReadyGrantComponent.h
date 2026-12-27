// OpenPF2 for UE Game Logic, Copyright 2026, Guy Elsmore-Paddock. All Rights Reserved.
//
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not
// distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.

#pragma once

#include "Actors/Components/PF2AbilityGrantComponent.h"

#include "SignalReadyGrantComponent.generated.h"

/** Adds the Playground readiness ability to a PF2 character on first possession. */
UCLASS()
class USignalReadyGrantComponent : public UPF2AbilityGrantComponent
{
	GENERATED_BODY()

public:
	explicit USignalReadyGrantComponent();
};
