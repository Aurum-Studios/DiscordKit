<!-- copyright:begin
File: Docs/Reviews/DKIT-14.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-14 · On-demand macOS and Linux benchmarks

## Initial independent review on December 6, 2026

| Record | Value |
| --- | --- |
| Run | `20261207T043708Z`, workspace key `DKIT14` |
| Candidate | `8db030f40e484ae2656ecbba345897038ab33039` |
| Base | `ab2d7e16f97b4fb5599b4f592aa110df84d3bd67` |
| Review workspace | `rev/DKIT14`, verified clean at the rejected candidate |
| Verdict | Blocked |
| Original receipt | Git-common `air-workflow/handoffs/DKIT-14/20261207T043708Z-independent-review-8db030f.md` |

The observational review and its read-only reviewers examined the original
acceptance criteria, complete diff, native callers, artifact and fallback
behavior, settings, run records and check evidence. The review reran 28 timing
CI tests, 29 benchmark runner tests and 36 load wrapper tests, plus whitespace
and pinned checkout checks. The receipt records these findings and the later
hosted qualification boundary. [Approved plan](../Plans/DKIT-14.md) ·
[Run evidence](../Tasks/DKIT-14/20261207T043708Z/EVIDENCE.md)

| ID | Severity and acceptance | Verified finding |
| --- | --- | --- |
| DKIT-14-R1 | P2, AC-04 | SIGTERM during final release receipt verification returned exit 0 and a completed manifest. The job deadline had the same unchecked final-verification window. |
| DKIT-14-R2 | P2, AC-04 | A temporary checkout with untracked Swift source passed verification against the assigned SHA while its release input identity was dirty. |
| DKIT-14-R3 | P2, AC-02 and AC-04 | A Gateway row requesting seed 1 and concurrency 2 accepted structurally valid reports for seed 99 and concurrency 7. The ledger displayed the requested rather than the producer's actual inputs. |
| DKIT-14-R4 | P2, AC-03 and AC-04 | Unconfirmed cleanup bypassed indexing and quarantine. A fixture under a 1 KiB ceiling left 2 KiB of unchecked bytes visible to the TeamCity upload rule. |
| DKIT-14-R5 | P2, AC-03 | Foundation and media counted batches, measured batch latency and reported calls per second. The summary and manifest omitted the distinct count and throughput units. |

The review also flagged toolchain setup outside the runner's deadline and
trailing prose inside the AC-05 evidence row. Hosted settings still matched
the base and no visible timing build established the original macOS failure.
The blocked verdict is specific to the exact candidate above. The run and both
phase refs retain its commit lineage through rework.

## Fresh independent review on December 6, 2026

| Record | Value |
| --- | --- |
| Candidate | `0cefc82679004cf76200358b95603afaee3c1ee2` |
| Base | `ab2d7e16f97b4fb5599b4f592aa110df84d3bd67` |
| Previous checkpoint | `8db030f40e484ae2656ecbba345897038ab33039` |
| Verdict | Blocked on R4 |
| Original receipt | Git-common `air-workflow/handoffs/DKIT-14/20261207T043708Z-independent-review-0cefc82.md` |
| Receipt SHA-256 | `b3062625b7999511b60733fc35c8f363eef820b3d28d38cf863a0140c11d8305` |

Independent review verified R1, R2, R3 and R5. The direct probe, build and
measurement paths withheld unconfirmed cleanup evidence. R4 remained open
because the integration wrapper's nested validator failure lost its cleanup
classification, and a closed first authoring failure masked an unjoined
later child. Both fixtures reproduced publication of the affected row. Python
CI passed 735 tests with eight skipped, the reviewer-rerun timing and wrapper
checks passed, and the exact guide verification reported zero link warnings.
The verdict applies to this candidate. Hosted paired runs and retirement
remain delivery gates.

## Accepted source review

| Record | Value |
| --- | --- |
| Candidate | `4346f963ab89aadae1d7df4f984571a8f488c09d` |
| Base | `ab2d7e16f97b4fb5599b4f592aa110df84d3bd67` |
| Previous checkpoint | `0cefc82679004cf76200358b95603afaee3c1ee2` |
| Verdict | Pass for source review |
| Original receipt | Git-common `air-workflow/handoffs/DKIT-14/20261207T043708Z-independent-review-4346f96.md` |
| Receipt SHA-256 | `a5440d52d113d0cd2e945b90025ad2d82710435ceb1f1dcc89a5b446f771423d` |

Independent replay reproduced the later unjoined observation and the nested
validator's unjoined, missing and malformed receipts on the previous
checkpoint. The accepted candidate withheld the affected rows in all four
cases. Confirmed-closed failures retained bounded diagnostics. R1, R2, R3
and R5 remained covered and no blocking finding was identified. Hosted
defaults, artifact access, the failed-run witness and retirement remain
delivery gates. [Run evidence](../Tasks/DKIT-14/20261207T043708Z/EVIDENCE.md)
