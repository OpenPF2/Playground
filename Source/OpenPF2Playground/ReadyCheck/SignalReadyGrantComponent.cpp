// OpenPF2 for UE Game Logic, Copyright 2026, Guy Elsmore-Paddock. All Rights Reserved.
//
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not
// distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include "SignalReadyGrantComponent.h"

#include <UObject/ConstructorHelpers.h>

#include "SignalReadyAbility.h"

USignalReadyGrantComponent::USignalReadyGrantComponent()
{
	this->SourceId = TEXT("Playground.ReadyCheck");

	static ConstructorHelpers::FClassFinder<USignalReadyAbility> ReadyAbility(
		TEXT("/Game/OpenPF2Playground/ReadyCheck/GA_SignalReady")
	);
	if (ReadyAbility.Succeeded())
	{
		this->Ability = ReadyAbility.Class;
	}
}
