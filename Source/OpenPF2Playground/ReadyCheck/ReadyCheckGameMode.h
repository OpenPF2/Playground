// OpenPF2 for UE Game Logic, Copyright 2026, Guy Elsmore-Paddock. All Rights Reserved.
//
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not
// distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.

#pragma once

#include <GameFramework/GameModeBase.h>

#include "ReadyCheckGameMode.generated.h"

/** Starts a minimal readiness session without loading the adventure map or its optional content. */
UCLASS()
class AReadyCheckGameMode : public AGameModeBase
{
	GENERATED_BODY()

public:
	explicit AReadyCheckGameMode();
};
