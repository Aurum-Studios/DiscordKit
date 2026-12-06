<!-- copyright:begin
File: Docs/Service-Connections.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Connect to project services with MCP

Use this guide when setting up a project or performing authorized hosted work
in YouTrack, TeamCity, Cloudflare or GitHub. Use each service’s Model Context
Protocol (MCP) connector for discovery, administrative work and verification
when it exposes the required operation. Verify the intended account or instance,
project or repository, and operation before a hosted write.

## Recover an unavailable connection

1. Discover the connector and the required tools in the current session. Check
   whether the connector is enabled and reachable, whether its service endpoint
   and account are correct, and whether authorization covers the target and
   operation. Diagnose missing tools, expired sign-in, network failures and
   permission errors using the connector’s setup and diagnostics. Keep tokens
   and other credentials out of prompts, repositories and receipts.
2. Pause the affected service work while the connection is unavailable. Restore
   it through its supported configuration or authentication flow and run a
   harmless MCP read against the exact target before resuming. Keep independent
   local work moving where its inputs are already verified. Report a concrete
   blocker if restoration requires access or configuration outside the task.
3. Keep service dashboards and browser automation out of recovery and service
   operations. An MCP sign-in flow may open a browser for authentication only.
   A connected service that lacks a required capability is a distinct blocker.
   Check for a supported MCP capability and record the gap if it remains.

Git fetch and push use the project’s approved Git remote. Versioned TeamCity
jobs use their configured build, test and delivery tooling. The documented
[empty-project YouTrack setup](YouTrack/Automatic-Setup.md) uses a scoped REST
helper for schema administration after MCP discovery. These are established
execution paths. A failed MCP connection still pauses the dependent service
step. Browser testing of the deployed project and its Authentik sign-in remains
part of [staging qualification](Cloudflare-Deployment.md) where applicable.
