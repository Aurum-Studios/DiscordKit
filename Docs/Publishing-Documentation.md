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
articles can be edited through the authorized YouTrack article connector.
Follow the [service connection policy](Service-Connections.md) for setup and
recovery. Check the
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

For a local cold checkout or source export, run
`python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2` from the
repository root. This prepares root, macro and extension test modules before
fresh graph emission; it does not require prior `.build` output or publish a site.
The hosted archive instead consumes verified same-chain documentation inputs.

## Publish the handbook and generated reference

The build helper also produces a local static preview. For a separately
authorized hosted handbook or generated reference, use the exact
`docs.<approved-product-domain>` host. Document its routes and approved reader audience.
Review that audience separately from the YouTrack Knowledge Base and retain
each destination's access rules.

Build with the pinned documentation toolchain and package only the reviewed
rendered files. Seal the archive with its source revision and an inventory of
paths, byte counts and digests. For a project with an application Worker, keep the archive separate so the
same staged application artifact can advance to production. Preview the exact documentation archive in CI or locally. Check the
handbook and reference navigation, deep links, assets, missing pages and
applicable response headers. Keep the documentation archive, host and access
configuration out of the staging Worker deployment.

Publish the documentation archive through an approved static host or, for a
project with an application Worker, its production Worker with a production-only
asset source. On the production Worker, match the exact documentation
host and approved routes and apply their access policy before resolving assets.
Keep the documentation assets inaccessible from sibling hosts, paths and
application fallbacks according to the approved route inventory.

During authorized publication, verify the live host and exact serving version.
Open the handbook, generated reference and representative deep links with the
intended reader access. For restricted content, also confirm signed-out denial
and apply the same checks to restricted assets. Verify sibling host and fallback
isolation. Record the target, source revision, archive digest, serving version
and observations in the publication evidence. Link that evidence from the
[Worker release record](Cloudflare-Deployment.md#verify-delivery-and-recover)
when publishing with an application release.
