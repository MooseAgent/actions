# Actions: guide for agents

Shared GitHub Actions of BTreeMap projects. README.md = what each does, how project uses it. This file = why, and how to change it.

Every project takes `@main`: merge here changes CI of all of them at once.

## Principles

Rules below follow from these. Case without rule: derive it.

1. What ships = what was checked. Same bytes go from build to test to registry; nothing is built again on the way.
2. Code runs, or token writes, never both in one job. Build scripts, tests and dependencies are strangers' code: assume that one turns bad, ask what it can reach.
3. State lives in one place. Releases page says what is released, commit says its version. Everything else is computed from these, again each time, whole.
4. Speed may cost machine time, never evidence. Check that is skipped, cached or narrowed must still be able to fail for every reason it failed before.
5. Project knows only names in README.md. Behind them all may change.

## Rights

- Top level `permissions: {}`. Job gets the one right it needs. `create`, `publish`, `update` = write; everything else read.
- Job with write token: `$/setup-scripts`, official `actions/*`, tools of runner. No checkout of project except `print-version` (reads two files, runs nothing).
- Values from project reach shell through `env`, never `${{ }}` inside `run`.
- No `pull_request_target`: gives rights of `main` to code of anyone.
- Official `actions/*` and `Swatinem/rust-cache` = major version tag. Any other third party = no, or pinned by commit hash, read-only job.

## Version and tags

- Version = pure function of commit (`print-version`). Never counted, never typed.
- Git tag first, release last. GitHub refuses (403) to let token tag older commit once `main` has other workflow files; tag that exists already is fine.
- Release = commit point. Before it, run may be repeated and overwrite. After it, image, tag and files of this version never change.
- `update-container-image-tags` reads whole Releases page, never the event. Two runs in any order end the same. Tag only moves to full release it covers; `latest` = newest commit.
- Release of token starts no workflow: `publish` calls `update` itself.

## Caches

Two questions per cache. Who could have written it: trust. Does it fit: speed.

- Trust: `main` above every pull request, pull requests unrelated to each other. Cache has level of least trusted job that could have written it. Job restores only its own level or higher. So nothing from pull request reaches an image. GitHub enforces this per branch; names enforce nothing.
- Fit: platform and flags. Cargo compares compiler, flags, features and version of every crate, compiles what differs: wrong cache = slow, never wrong result. (Not compared: C compiler of base image. C code from older one stays until key changes.) So one name per kind of build, and job starts from newest cache of its kind.
- Kinds: `container-image-release`, `container-image-check` (no link-time optimization), `tests`. Written on `main` only. Pull request saves nothing: gains little, pushes caches of `main` out of the 10 GB.
- `build-rust-dependency-cache` compiles everything from source for each new key: old versions do not pile up. Beside the checks, never among them: nothing waits for it.
- Accepted exception: on `main`, test jobs run more code than release (crates only tests use), and GitHub has no rights per name, so they could write release cache. Keep it small: `cache-mode: none` at top level, `read` where job restores, `write` only where it saves, never in job that runs npm packages. Literal value: GitHub takes no expression there.
- Crate or action turned out malicious: delete all caches of project (`gh cache delete --all`), then merge fix. Else next release starts from what it left.
- Dependencies come out of Docker mount. `docker build --no-cache` empties it: export runs without that flag.

## Names

- `<verb>-<object>`, lower case, hyphens. Verbs: `setup`, `verify`, `build` (read), `create`, `publish`, `update` (write). Object = full standard term: `container-image`, not `image`; name of language when it works for one only.
- Script = same rule, verb may be `print`, `export`, `push`. File, workflow name and command match.
- Job and step names, descriptions, messages = for people: sentence case, standard terms, no more words than needed. Children of one group have one shape.
- `$/` for everything in this repository: same commit as running workflow, no checkout.

## Commands

```bash
python3 tests/container_image_tags_test.py   # rule for image tags, every order of changes
tests/publish.sh                             # commit to image tags, local registry; needs Docker, skopeo, jq
grep -lrE '^#!/usr/bin/env bash' setup-scripts tests | xargs shellcheck
```

Local tests cannot show what GitHub allows. Change to rights, events or `uses`: run it in a fork first.

## Commits

Work in MooseAgent/actions, reaches BTreeMap/actions by PR.

Imperative, capitalized subject, 70 characters max. Body wrapped at 72, says why. Small commits. End every commit with:

```text
Co-authored-by: Joe Fang <25814618+MinecraftFuns@users.noreply.github.com>
Co-Authored-By: Claude <noreply@anthropic.com>
```

No tool, session or tracking links in commit messages.
