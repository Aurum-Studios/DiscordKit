<!-- copyright:begin
File: Docs/Changelog-Draft.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Changelog draft

## Unreleased

- Reject percent-encoded control bytes in NIO HTTP and WebSocket hosts
  before opening a connection.
- Decode Discord-generated audio link previews in REST messages and Gateway
  message events. `MessageEmbed.audio` exposes optional metadata, including
  URL strings, content type, and `mediaDescription`. Handle `.audio` in
  exhaustive switches on `MessageEmbedType`. [Audio preview behavior and compatibility](Parity/changes/2026-12-06-audio-link-previews.md)
- Adopt Aurum Studios' Air and YouTrack project conventions from Blank.
- Define TeamCity certification for Linux x64 and macOS ARM64, with independent
  build and test jobs, a manual GitHub Release deployment and a retained DocC
  artifact. [Migration and setup](TeamCitySetup.md)
