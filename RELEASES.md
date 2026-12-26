# Releases

Every usr.games program is released the same way, by one workflow in two halves in this repository: `.github/workflows/build.yml` builds the release, and `.github/workflows/publish.yml` signs and publishes it. A repository calls both when a tag `v*` is pushed. This page says what it does, what a repository adds to use it, how a new release repository is made, what a release holds, how to rehearse, and how a run is rerun when GitHub found no runner for one of its jobs.

## What happens on a tag

| Job | What |
|---|---|
| build | Runs the repository's `make check`, then, where asked, the make target that writes its recording. Builds an archive for macOS and for Linux, on arm64 and amd64, and where asked for Windows on amd64, each holding the program, its `LICENSE`, its `NOTICES` if there is one, and its manual page if one is named. Where asked, builds the program for a web page and renders the manual page to HTML. Writes `manifest.json`. |
| sign | Waits in the repository's `release` environment for a person to approve. Then signs the manifest with the release key, naming its certificate, and checks its own signature. |
| try | On Linux amd64, Linux arm64 and macOS, does what a player's machine does: checks the signature, checks every file against the manifest, unpacks the archive, and runs the program with `--version`. A release with a Windows archive is tried on Windows amd64 too, where Microsoft Defender also scans the program: a detection stops the release, and a scan that could not be made is only said in the log. |
| publish | Only once every try has passed. A tag with a hyphen, such as `v1.0.0-rc.1`, is published as a pre-release. |

build is the first half, `build.yml`. sign, try and publish are the second, `publish.yml`.

**Every release waiting, approved at once:** `release/approve.sh`, run by the reviewer with their own `gh` login, lists each run waiting for them in a `release` environment across the organization's repositories, by name, tag and repository, and asks once. On the answer `yes` it approves them all; any other answer approves nothing.

```sh
sh release/approve.sh
```

The keys, and how to check a release by hand, are in [KEYS.md](https://github.com/usrgames/usr.games/blob/main/KEYS.md) of the site's repository.

## What a release holds

| File | What |
|---|---|
| `NAME_OS_ARCH.tar.gz` | The program for one system: `darwin` or `linux`, `arm64` or `amd64`. With it, its `LICENSE`, its `NOTICES` if there is one, and, where one is named, its manual page as it was written, which `tty1 man` opens. |
| `NAME_windows_amd64.tar.gz` | The same for Windows, where the program is `NAME.exe`. Only where asked. |
| `NAME.wasm.gz`, `wasm_exec.js` | The program for a web page, and the glue from the Go that built it. Only where asked. |
| `NAME.6.html` | The manual page as HTML, for the site. Only where asked. |
| `NAME.gif`, `NAME.png` | The recording the site shows on the game's page: a few seconds that play over and over, and a still of its first frame, for people who ask for less motion and for `tty1`. Only where asked. |
| `ROW.gif`, `ROW.png` | For a program that holds several games, the same for each of its rows, which the site shows on that row's page. Only where asked. |
| `manifest.json` | Every file above, with its size and SHA-256. |
| `manifest.json.sig` | The signature of the manifest. |

### The manifest

```json
{
  "schema": 1,
  "name": "rustwake",
  "version": "v0.1.0",
  "files": [
    {"name": "rustwake.wasm.gz", "size": 987654, "sha256": "..."},
    {"name": "rustwake_darwin_arm64.tar.gz", "size": 1234567, "sha256": "...", "os": "darwin", "arch": "arm64"}
  ]
}
```

- `schema` is 1. A reader refuses a number it does not know.
- `version` is the tag.
- `files` are in name order. An archive also says which `os` and `arch` it runs on; other files do not.
- There is no date in it. The archives are packed with fixed order, dates and owner, so the same tag built twice gives the same manifest.

To trust a release: check the signature of `manifest.json` first, then check every file you use against its size and hash. A file the manifest does not name is not part of the release.

## What a repository adds

One file, `.github/workflows/release.yml`, which calls both halves. tty1's, for example:

```yaml
name: release

on:
  push:
    tags: ["v*"]
  workflow_dispatch:
    inputs:
      rehearsal:
        description: "Try the whole release with keys made for the run. Nothing is published."
        type: boolean
        default: false
      again:
        description: "Run on a tag: sign that release again, under the current certificate."
        type: boolean
        default: false

permissions:
  contents: read

jobs:
  build:
    # Signing a release again builds nothing.
    if: ${{ !inputs.again }}
    uses: usrgames/.github/.github/workflows/build.yml@COMMIT
    with:
      name: tty1
      man: man/tty1.1
      rehearsal: ${{ inputs.rehearsal || false }}

  publish:
    needs: build
    if: ${{ !cancelled() && (needs.build.result == 'success' || inputs.again) }}
    uses: usrgames/.github/.github/workflows/publish.yml@COMMIT
    # Two of the half's jobs ask to write: take, since only a token that may write sees a draft
    # release, and publish, which publishes it. The rest only read.
    permissions:
      contents: write
    with:
      name: tty1
      man: man/tty1.1
      rehearsal: ${{ inputs.rehearsal || false }}
      again: ${{ inputs.again || false }}
    secrets:
      RELEASE_KEY: ${{ secrets.RELEASE_KEY }}
```

`COMMIT` is the full commit of this repository to use, the same in both. The organization accepts nothing less than a full commit. Each half must be called by the repository's own workflow: a call from one shared workflow to another would be looked up in the calling repository.

And the repository needs:

- **`make check`**, which the build runs first. It must leave nothing behind in the checkout: Go records in a program whether it was built from changed sources, and the build stops if it would be.
- **A `version`.** The program's main package declares `var version = "dev"`, and `NAME --version` prints it. The build sets it to the tag.
- **A `LICENSE`** at the root of the module, and a `NOTICES` if it ships other people's code.
- **A `release` environment** that lets only a tag `v*` in, asks for a reviewer, and holds the release key as the secret `RELEASE_KEY`.
- **For a recording, a make target** that writes `NAME.gif` and `NAME.png`, and nothing else, into the folder `MEDIA` names, such as `make recording MEDIA=/some/folder`. The GIF plays over and over and is at most 3,000,000 bytes, since the site's front page loads one for each game. The PNG is its first frame, drawn in finer pixels where the game has them, 1320 by 672 and at most 96 KB, the most `tty1` fetches. Made twice, they must be the same bytes, which a rehearsal checks, and the target must write nothing into the checkout.
- **For a program that holds several games, its rows,** each with a recording of its own beside the program's. The input `rows` names them, and the same target then writes `ROW.gif` and `ROW.png` for each as well, held to the same rules, and still nothing else.

The rest of what a studio repository has, its Makefile and its CI among them, is in [STANDARD.md](STANDARD.md), with the check that holds it.

The inputs:

| Input | Half | What | Default |
|---|---|---|---|
| `name` | both | The program's name: its file in each archive, and the start of each archive's name. | required |
| `package` | build | The Go package that is the program. | `.` |
| `dir` | build | The folder of the Go module, when it is not the repository's root. | `.` |
| `go-version` | build | The Go to build with. | `1.27` |
| `page` | build | Also build for a web page. | `false` |
| `man` | both | A manual page: build puts it in each archive and ships it as HTML too, and publish checks each archive holds it. | none |
| `media` | build | A make target that writes the recording, `NAME.gif` and `NAME.png`, and each row's, into the folder `MEDIA` names. | none |
| `rows` | build | The program's rows, separated by spaces: each gets a recording, `ROW.gif` and `ROW.png`, beside the program's. A row's name is lowercase letters and digits, given once, and not the program's own. Needs `media`. | none |
| `windows` | build | Also build an archive for Windows on amd64. A program turns it on in its own `release.yml`, so moving `COMMIT` alone never adds one. publish has no such input: it tries what the manifest names. | `false` |
| `rehearsal` | both | Sign with keys made for the run, and publish nothing. | `false` |
| `again` | publish | Sign this tag's published release again. The caller skips build. | `false` |

## A program whose source is private

Its source stays in its private repository, and its releases are published from a public one beside it, named for its manual page: `usrgames/NAME.6`. A private repository on GitHub Free has no environment, so nothing there could ask a person before the release key signs, and tty1 and the site download a release without signing in.

| Where | What happens |
|---|---|
| The private repository, on a tag `v*` | build, then hand-over: the unsigned release goes to the release repository as a draft, on a tag of the same name, and that repository's release workflow starts. |
| The release repository | take holds the draft to its manifest, then sign waits for a person, then try, then publish, which publishes the bytes that were tried and deletes the draft. |

The private repository's `.github/workflows/release.yml`:

```yaml
name: release

on:
  push:
    tags: ["v*"]
  workflow_dispatch:
    inputs:
      rehearsal:
        description: "Try the whole release with keys made for the run. Nothing is handed over."
        type: boolean
        default: false

permissions:
  contents: read

jobs:
  build:
    uses: usrgames/.github/.github/workflows/build.yml@COMMIT
    with:
      name: rustwake
      page: true
      man: man/rustwake.6
      media: recording
      to: usrgames/rustwake.6
      rehearsal: ${{ inputs.rehearsal || false }}
    secrets:
      HANDOVER_TOKEN: ${{ secrets.HANDOVER_TOKEN }}

  # Only a rehearsal signs and tries here, with keys made for the run. It costs this repository's
  # minutes, and a macOS minute counts as ten.
  rehearse:
    if: ${{ inputs.rehearsal }}
    needs: build
    uses: usrgames/.github/.github/workflows/publish.yml@COMMIT
    permissions:
      contents: write
    with:
      name: rustwake
      man: man/rustwake.6
      rehearsal: true
```

The release repository's `.github/workflows/release.yml`. The hand-over starts it by that name:

```yaml
name: release

on:
  workflow_dispatch:
    inputs:
      again:
        description: "Run on a tag: sign that release again, under the current certificate."
        type: boolean
        default: false

permissions:
  contents: read

jobs:
  publish:
    uses: usrgames/.github/.github/workflows/publish.yml@COMMIT
    permissions:
      contents: write
    with:
      name: rustwake
      man: man/rustwake.6
      draft: ${{ !inputs.again }}
      again: ${{ inputs.again }}
    secrets:
      RELEASE_KEY: ${{ secrets.RELEASE_KEY }}
```

**Before the private repository turns on `windows`,** the `COMMIT` its release repository calls must be one whose `publish.yml` tries a Windows archive. An older one signs and publishes the archive with no try of it.

The private repository needs what any repository does, above, except the `release` environment and the key. It also needs:

- **The secret `HANDOVER_TOKEN`:** a fine-grained token whose owner is `usrgames`, for the release repositories only, that may read and write their contents and their actions. It ends with the release key's certificate and is made again at each renewal, as `KEYS.md` says, then set again in every game by `release/new.sh --secrets` (below).

The release repository needs:

- **To be public, and to hold none of the source:** its `README.md`, a `LICENSE` that says what a player may do with the program, its `NOTICES`, and the workflow above.
- **A rule on `main` and on tags `v*`.** The owner of the hand-over token makes the tags, so may bypass it.
- **A `release` environment** that lets only a tag `v*` in, asks for a reviewer, and holds the release key as the secret `RELEASE_KEY`.
- **Issues on**, for players.

To hand a version over again, after a take or a try that failed or a release that was not approved: delete its draft release and its tag in the release repository, which is safe since nothing is signed yet, then run the release again in the private repository. A run in the release repository that failed after take can be re-run there as it is.

### A new release repository

A new private program's two repositories are made by `release/new.sh`, with `breakshot` and `breakshot.6` as the model, as merryround's were made by hand on 2026-12-02. An owner of the organization runs it, with their own `gh` login. `NAME` is the program's name, in lowercase letters and digits. It skips what is there already, so it can be run again, and takes several names at once.

```sh
sh release/new.sh NAME...                               # both repositories of each NAME
sh release/new.sh --private NAME...                     # NAME alone, for a rough
sh release/new.sh --public NAME...                      # NAME.6 alone, once a game has its go
sh release/new.sh --secrets                             # every game's two secrets again
sh release/new.sh --check [--private|--public] NAME...  # reads only, and says what is missing
```

For each `NAME`, it makes what is not there yet:

1. **The private repository, `NAME`:** private, with the wiki off, pull requests merged by rebase alone, and a branch deleted once merged; the variable `CI_RUNNER` as `breakshot` has it, which names the company's runner; and the secret `HANDOVER_TOKEN`. A private repository on GitHub Free gets no rule and no environment.
2. **The release repository, `NAME.6`:** public, with the description "The releases of NAME, " and what the owner types the game is, and the home page `https://usr.games/NAME`; issues on, the wiki and projects off.
3. **The release repository's two rules, copied from `breakshot.6`,** once it holds its first commit, since the first would refuse that push. "main": no deletion, no force push, linear history, a pull request merged by rebase or squash, no bypass. "release tags": tags `v*`, no deletion, no update, bypassed by the repository's admins. If the copy is refused, the repository's settings make the same two by hand.
4. **The release repository's `release` environment:** whoever runs the script is its reviewer, and only a tag `v*` is let in. Then the release key, as the environment's secret `RELEASE_KEY`.

Each secret is asked for the first time a repository lacks it, once a run, and pasted at the prompt: the release key whole, down to its `END` line, and the hand-over token. Neither is shown, read from a file or given to a program as an argument, and a paste that is not what was asked for sets nothing.

- **`--secrets`** is for the yearly renewal, once the token is made again as `KEYS.md` says: it asks for both and sets them again in every game, a pair `NAME` and `NAME.6` with neither archived. tty1, which releases from its own repository, keeps the key in its own `release` environment, which this leaves alone.
- **`--check`** changes nothing. It prints a line for each thing missing and exits 1, or says "Nothing is missing." and exits 0.

Two steps are not the script's:

- **Each repository's first commit,** pushed once the script has made the repository. The private repository's is its `LICENSE`, `README.md` and `.gitignore`. The release repository's is its `README.md`, `LICENSE`, `NOTICES`, `.github/workflows/release.yml` and `.github/workflows/rerun.yml`, copied from an existing release repository with the name changed. The script says when one is missing. Run it again after the push, for the release repository's rules.
- **Adding each new `NAME.6` to the hand-over token's repositories,** in the token's settings in the browser. GitHub has no command for it, so `--check` cannot see it, and the script says so at the end of each run. Without it the hand-over fails with HTTP 403, as breakshot's first and merryround's did. Nothing is made in the release repository before the 403, so once the token reaches it, a re-run of the failed job starts clean: `gh run rerun RUN --failed -R usrgames/NAME`.

`release/test.sh` runs both scripts against a stand-in `gh` that records every call, and holds the calls to the lists in `testdata/release`. No test calls GitHub.

### What a closed program still shows

Its source stays private, but a program is not a secret. Anyone with a release can read in it the names of its functions, types and packages, the modules it is built from and their versions, the commit and the time it was built from (`go version -m`), and every string in it. The build for a web page is a download like the others. The builds leave out the paths of the machine that made them and the tables a debugger reads (`-trimpath`, `-s -w`).

## Rehearse

A rehearsal runs everything but the real key and the publishing. It makes a root, a release key and a certificate inside the run, good for an hour, signs with those, and tries the result on every machine a release is tried on. It also builds the release twice and fails if the two differ, and with `windows` once more without it, and fails if any other file differs.

- In this repository, every pull request rehearses both halves on the small program in `testdata/hello`.
- In a repository that calls the workflow: run its release workflow by hand, on any branch, with `rehearsal` ticked.

## Sign a release again

A signature carries the release key's certificate, and the certificate ends after a year. On that day a release stops checking out, though nothing in it changed. So at each renewal, a program's latest release is signed again:

1. Renew the certificate, as `KEYS.md` says, and merge it into the site's repository.
2. In each repository, run the release workflow by hand **on the release's tag**, with `again` ticked, and approve it. For a program whose source is private, that is its release repository's workflow.

The run takes the release as published. Its old signature must have been good on the day it was published, and its manifest must name this program and this tag. It then signs the same manifest under the new certificate, tries the release on every machine again, and only then replaces the signature. A program released since the renewal needs none of this.

## Rerun a job GitHub found no runner for

A job sometimes waits 15 minutes in the queue and is cancelled with no steps, saying "The job was not acquired by Runner of type hosted even after multiple attempts". It is GitHub's macOS runners, short of capacity, and a rerun of the run's failed jobs passes. `.github/workflows/retry.yml` makes that rerun. It reruns a run that ended `failure` when one of its jobs was cancelled that way, the run is the newest of its workflow on its branch, and it has not been rerun twice. Anything else it leaves alone, and either way it says why in the run's summary.

A repository that runs a job on macOS adds `.github/workflows/rerun.yml`, naming each workflow it watches, such as `ci` or `release`:

```yaml
name: rerun

on:
  workflow_run:
    workflows: [release]
    types: [completed]

permissions:
  actions: write
  checks: read

jobs:
  retry:
    if: ${{ github.event.workflow_run.conclusion == 'failure' }}
    uses: usrgames/.github/.github/workflows/retry.yml@COMMIT
```

`actions: write` lets it rerun, and `checks: read` lets it read why a job was cancelled. A release repository adds it when it is made.

- **A rerun of a release does not ask for approval again:** the sign job has passed by the time the macOS try runs, so only the try and the publish run again.
- **A rehearsal's rerun must come within the hour its certificate lasts.** Later, the try ends in "the manifest's signature is refused": run all of its jobs again, `gh run rerun RUN` without `--failed`. A real release is signed under the yearly certificate, so this does not touch it.
- **A real failure in the same run is rerun with it.** That is accepted: if it is real, it fails again.
- **The newest-run rule** is there because every CI here cancels an older run on its branch, so rerunning a run that a newer push has passed would cancel the newer one.
- **A workflow on `workflow_run` runs from the default branch,** so `rerun.yml` takes effect once it is merged, not in its pull request.
