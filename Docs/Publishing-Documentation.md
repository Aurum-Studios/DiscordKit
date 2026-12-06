<!-- copyright:begin
File: Docs/Publishing-Documentation.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Build and publish DiscordKit documentation

Public project guides are available in the GitHub repository. YouTrack hosts
the curated guides for the DiscordKit Team, and TeamCity builds and retains the
DocC archive. Offline certification runs both documentation checks.

| Output | Source | Delivery |
| --- | --- | --- |
| [DiscordKit Knowledge Base](https://issues.aurum-studios.com/articles/DKIT-A-1/DiscordKit-Overview) | [Curated Markdown inventory](../.air/youtrack/project-guides.json) | DiscordKit project articles for the DiscordKit Team |
| Public project guides | [GitHub documentation directory](../Docs/) | Browse the Markdown for the selected branch or release tag |
| GitHub releases | [Release tooling](ReleaseTooling.md) | Find versioned source archives, checksums, and provenance on the [Releases page](https://github.com/Aurum-Studios/DiscordKit/releases) |
| DocC documentation | Package symbol graphs and the [DocC catalog](../Sources/DiscordKit/DiscordKit.docc) | [Download and reconstruct](CI.md#documentation) the archive from the macOS documentation job |

## Validate the publication candidate

1. Review the content, source inventory and intended DiscordKit Team audience.
   Link supporting Git evidence at the relevant revision and check that the
   intended readers can open it. Commit the reviewed changes.
2. Run **Offline certification** for that revision. Its repository verification
   pipeline includes **Subtask — YouTrack Documentation**, which renders the
   committed guides without YouTrack credentials. Check the validation artifact
   for the candidate SHA, source and manifest digests, source and page counts,
   zero working-copy inputs and zero unresolved link diagnostics. For a local
   check, use the [offline validation command](YouTrack/Knowledge-Base.md#verify-the-project-and-preview).
3. Preview the same candidate before publishing it in an authorized YouTrack
   session. Review planned article edits, audience, navigation and links. After
   publication, read back the article identities, links and effective access
   and record the published revision. Follow the
   [Knowledge Base operations guide](YouTrack/Knowledge-Base.md).

## Maintain the project library

The YouTrack library contains Overview, Guides, Engineering Reference and
Project History. Place new guides under their subject section and link across
sections where readers need context. Review source changes for synced articles
and reconcile manual edits before another sync. Independently maintained
articles can be edited through an authorized YouTrack session. Check the
intended audience before importing content or linking to a restricted issue.

The [task publication runner](YouTrack/Knowledge-Base.md#publish-an-approved-task)
publishes an approved task under Project History and links its article back to
the issue. Update the same article at authorized checkpoints. Keep the issue's
status and approval in YouTrack and retain the committed
[task records](Tasks/README.md) as evidence. After publication, check the links,
effective access and recorded source revision.

## Preview the generated reference

Use the pinned Swift and DocC toolchain to build the reference, including the
runtime, macro and DSL extension modules. TeamCity retains the DocC archive
and certification records its source commit and SHA-256 digest. Reconstruct
and verify the [archive parts](CI.md#documentation) before opening the archive
in Xcode. Preview the exact candidate's landing page, module navigation,
tutorials and representative deep links using the
[DocC build guide](../Sources/DiscordKit/DiscordKit.docc/BuildingDocumentation.md).

The build helper also produces a local static preview. A hosted handbook or
reference site would need a reviewed destination, reader audience and release
process. For an authorized hosted publication, package the reviewed output with
its revision and digests, then verify the serving version, navigation, deep
links and reader access at the exact destination. Keep that read-back with the
publication evidence.
