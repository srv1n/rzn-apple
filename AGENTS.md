# rzn-apple — agent bootstrap

Swift CLI over Apple's on-device Foundation Models and NaturalLanguage embeddings. Usage: `README.md`;
design notes: `docs/` (sidecar protocol, retrieval, evaluation, providers).

Voice: direct and opinionated; say plainly when something is flawed; diagrams or tables when they
make a design clearer; no filler openers.

## Builds
- `make build` (`scripts/build.sh`), `make test` (`swift test`), `make smoke` (build, then the CLI
  smoke script). LLM commands need Apple Intelligence enabled on a macOS 26 Apple Silicon Mac.
- `make release BUMP=patch|minor|major` tags and pushes to `origin`: Sarav's OK first;
  `RZN_RELEASE_DRY_RUN=1` previews it.

## Read before you act
| Before | Read |
|---|---|
| Changing the sidecar protocol | `docs/sidecar-protocol.md` |
| Shipping a feature or learning a usage number | update `DOSSIER.md` this session |

<!-- tusker:epic-index:begin -->
## Tusker

Before answering how or why, run `tusker docs find <2-4 keywords>` and read the hit before grepping code.

Use the `tusker` skill for tracked work. Project knowledge lives in `docs/system/`: map `docs/system/INDEX.md`, search `tusker docs find <terms>` (a weak hit prints the docs tree).

- Pick work with `tusker list --next`; read the whole ticket with `tusker show <TASK-ID>`, never through `head` or `tail`: its header counts the rows and checks, and it ends with `end of ticket` or a `+N lines` footer (neither means it was cut; rerun it).
- Run `tusker start <TASK-ID> --by agent:<you>` when you begin (status views show it as running). Implement it yourself and commit, then run `tusker done <TASK-ID> --by agent:<you>`. Run the checks yourself first; `done` reruns nothing, records them as passing at your HEAD, lists every acceptance row with its proof (an UNPROVEN row is not done) and closes the task (or sends it to review when a requirement has no proof). Never launch a daemon or a nested worker.
- Handing a task to a subagent: pass the task ID and have it run `tusker show <TASK-ID>` itself and read all of it; never paraphrase the ticket. A report is not the ticket: compare it with the rows `tusker show` prints before you accept the work.
- A person is needed only for credentials, OAuth or account access, payment, or a destructive external action: add a gate with `tusker new gate --blocks <TASK-ID>` and continue other work.
- Do not read `.tusker/events`, `_generated`, `attempts`, `evidence`, `Attachments`, raw logs, or full task files unless the task requires it.
- Put noisy logs in `.tusker/scratch/<TASK-ID>/`; `tusker gc` reclaims a task's scratch 7 days after it closes.
- Record concise Tusker/product friction with `tusker feedback add`; skip routine progress reports.
<!-- tusker:epic-index:end -->
