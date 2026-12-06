<!-- copyright:begin
File: Docs/Qualify/README.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Staging Worker qualification

This section applies to work with a deployed application Worker. DiscordKit
qualifies library, package and release behavior through its
[release evidence](../Release/README.md) and task runs.

Keep one `Docs/Qualify/<KEY>.md` per issue for verified observations from the
deployed staging Worker, for example `Docs/Qualify/DKIT-5.md`. Add the key and
title to this index when committing the record. Link the [plan](../Plans/README.md),
[independent review](../Reviews/README.md) and run state where available.

Give each attempt its own heading. Record the date, operator, source commit,
TeamCity run and artifact IDs, archive digest and size, staging target and
provider deployment/version IDs. List acceptance criteria, procedures, dated
observations for each applicable staging identity, gaps, and the verdict. Link
the named TeamCity approval and qualification receipt for the same deployment.
Keep credentials and private data out of the record and preserve earlier attempts
when a different deployment is checked. A pending, failed or blocked check
stays visible with its reason. Follow the
[Worker delivery guide](../Cloudflare-Deployment.md) for deployed identity
checks, promotion and separate production receipts.

For native clients, exercise feasible staging journeys on a simulator or
emulator with the staging-configured app against the verified deployment. Record
the client build ID or digest, simulator model and runtime, staging endpoint,
identity used and observed outcome. For local interactive iOS checks, follow the
[shared simulator procedure](../Cloudflare-Deployment.md#use-the-shared-ios-staging-simulators)
and include each verified device name and UDID and the app's staging bundle ID.
Keep required unverified staging checks pending and record the reason, including
a missing or incompatible simulator. For hardware-only behavior, record the
simulator limitation and the planned production check. Reserve physical-device
installations for the production-configured app and record them with authorized
production acceptance.
See [native staging qualification in TeamCity](../Continuous-Integration.md#qualify-native-clients-on-staging).
