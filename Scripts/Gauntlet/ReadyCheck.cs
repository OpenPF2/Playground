// OpenPF2 for UE Game Logic, Copyright 2026, Guy Elsmore-Paddock. All Rights Reserved.
//
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not
// distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.

using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;
using Gauntlet;

namespace OpenPF2
{
	/// <summary>Connect the deferred player directly to the local server after its socket opens.</summary>
	public class ReadyCheckConfig : UnrealTestConfiguration
	{
		public override void ApplyToConfig(
			UnrealAppConfig AppConfig,
			UnrealSessionRole ConfigRole,
			IEnumerable<UnrealSessionRole> OtherRoles
		)
		{
			base.ApplyToConfig(AppConfig, ConfigRole, OtherRoles);
			AppConfig.CommandLineParams.GameMap = ConfigRole.MapOverride;
		}
	}

	/// <summary>
	/// Each owning player must request readiness once, cause one authority commit and see its own result.
	/// A listen host contributes both authority and local-player observations from one process.
	/// </summary>
	public class ReadyCheck : UnrealTestNode<ReadyCheckConfig>
	{
		private readonly bool Listen;
		private bool Verified;
		private DateTime? CompleteSince;

		public ReadyCheck(UnrealTestContext Context) : base(Context)
		{
			Listen = Globals.Params.ParseParam("ReadyListen");
		}

		public override ReadyCheckConfig GetConfiguration()
		{
			var Config = base.GetConfiguration();
			var Players = Config.RequireRoles(UnrealTargetRole.Client, Listen ? 2 : 1).ToArray();
			var Server = Listen ? Players.First() : Config.RequireRole(UnrealTargetRole.Server);
			var Remote = Players.Last();
			int Port = Globals.Params.ParseValue("ReadyPort", 17871);

			Config.MaxDuration = 180;
			Server.MapOverride = "/Engine/Maps/Entry?game=/Script/OpenPF2Playground.ReadyCheckGameMode" +
				(Listen ? "?listen" : "");
			const string Headless = " -NullRHI -nosound -unattended -VerifyReadyGrant -ExecCmds=\"t.MaxFPS 60\"";
			Server.CommandLine += $" -MULTIHOME=127.0.0.1 -port={Port}" + Headless;
			Remote.DeferredLaunch = true;
			Remote.MapOverride = $"127.0.0.1:{Port}";
			Remote.CommandLine += Headless;
			return Config;
		}

		public override void TickTest(UnrealSessionInstance Session)
		{
			var Apps = Session.RunningRoles.Select(Role => Role.AppInstance).ToArray();
			if (Apps.Any(App => App.HasExited))
			{
				Fail("A participant exited before verification.");
				return;
			}

			if (Session.DeferredRoles.Any())
			{
				if (Apps.Single().StdOut.Contains("listening on port") &&
					!Session.LaunchDeferredRole(Session.DeferredRoles.Single().Role))
				{
					Fail("Could not start the remote player.");
				}
				return;
			}

			if (Apps.Length != 2)
			{
				Fail("Expected a server and a remote player.");
				return;
			}

			var Authority = Listen ? Apps.SingleOrDefault(App => App.StdOut.Contains("listening on port")) :
				Session.ServerApp;
			if (Authority == null)
			{
				Fail("Missing authority process.");
				return;
			}

			var Commits = Ids(Authority.StdOut, "Commit");
			var ServerGrants = Ids(Authority.StdOut, "ServerGrant");
			var Owners = new HashSet<string>();
			bool Complete = true;
			foreach (var App in Apps)
			{
				var Requests = Ids(App.StdOut, "Request");
				var Results = Ids(App.StdOut, "Received");
				var OwnerGrants = Ids(App.StdOut, "OwnerGrant");
				if (App.StdOut.Contains("ReadyCheck InvalidGrant"))
				{
					Fail("Missing, duplicated, replaced or incorrectly sourced grant.");
					return;
				}
				if (App == Authority && !Listen)
				{
					if (Requests.Length + Results.Length + OwnerGrants.Length != 0)
					{
						Fail("Dedicated server reported a local player.");
						return;
					}
					continue;
				}

				if ((App != Authority && Ids(App.StdOut, "Commit").Length + Ids(App.StdOut, "ServerGrant").Length != 0) ||
					Requests.Length > 1 || Results.Length > 1 || OwnerGrants.Length > 1)
				{
					Fail("Duplicate owner event or client-side commit.");
					return;
				}

				if (Requests.Length == 0 || Results.Length == 0 || OwnerGrants.Length == 0)
				{
					Complete = false;
					continue;
				}
				if (Requests[0] != Results[0] || Requests[0] != OwnerGrants[0] || !Owners.Add(Requests[0]))
				{
					Fail("Readiness result was routed to the wrong player.");
					return;
				}
			}

			int ExpectedPlayers = Listen ? 2 : 1;
			if (Commits.Length > ExpectedPlayers || Commits.Distinct().Count() != Commits.Length ||
				ServerGrants.Length > ExpectedPlayers || ServerGrants.Distinct().Count() != ServerGrants.Length)
			{
				Fail("Unexpected or duplicate server grant or commit.");
				return;
			}

			if (Complete && Owners.SetEquals(Commits) && Owners.SetEquals(ServerGrants))
			{
				// Allow delayed duplicates to reach the logs before ending the session.
				CompleteSince ??= DateTime.UtcNow;
				if ((DateTime.UtcNow - CompleteSince.Value).TotalSeconds >= 2)
				{
					Log.Info("Verified readiness for players {0}", string.Join(", ", Owners));
					Verified = true;
					MarkTestComplete();
				}
			}
		}

		protected override TestResult GetUnrealTestResult()
		{
			return Verified ? base.GetUnrealTestResult() : TestResult.Failed;
		}

		private static string[] Ids(string Output, string Event)
		{
			return Regex.Matches(Output, $@"ReadyCheck {Event} Player=(\d+)")
				.Select(Match => Match.Groups[1].Value).ToArray();
		}

		private void Fail(string Reason)
		{
			Log.Info("Readiness verification failed. {0}", Reason);
			MarkTestComplete();
		}
	}
}
