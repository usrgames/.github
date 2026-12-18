# The standard

What every usr.games repository has, so that each one is worked on, checked and released the same way. `standard/check.sh` holds a repository to it, from that repository's own CI, by reading its files. Each section of rules ends with what the check cannot read, which review holds.

It covers arcade, tty1, rustwake, breakshot and the site, and each repository the studio adds. It leaves out glonk, a library with rules of its own, and the texts of the licences, which stay as they are until a lawyer has read them. Each game has a repository of its own, which follows this file. A small game's is made from the template in merryround, the home of the shell the small games share, and the shell is copied into it; merryround's own program plays only the template.

Each repository is one kind:

| Kind | Repositories | Rules |
|---|---|---|
| `service` | arcade | Every repository |
| `site` | usr.games | Every repository, and `shellcheck` in `check` |
| `program` | tty1 | Every repository, and every program |
| `game` | breakshot, merryround, rustwake, and each game made from merryround's template | Every repository, every program, and every game |

## Every repository

- **`LICENSE`** at the root.
- **`README.md`**, whose first line is `# NAME`, the repository's name in lowercase, with a `## Working on it` section, for whoever works on it, and a `## License` section.
- **`.gitignore`**, with these lines, and what the repository builds: `/NAME` for a program, `/dist` for a game.

```
.DS_Store
*.test
*.out
.idea/
.vscode/
```

### The Makefile

`make check` is what CI runs, and what a release runs before it builds. It runs `fmtcheck`, `test` and `vet`, then the repository's own: `mancheck` where there is a manual page, `shellcheck` for the site. Trimmed from breakshot's:

```make
check: fmtcheck test vet
	@echo "All checks passed!"

fmtcheck:
	@test -z "$$(gofmt -l .)" || { echo "not formatted:"; gofmt -l .; exit 1; }

# The race detector needs cgo; run `make test RACE=` where there is no C compiler.
RACE ?= -race
TESTFLAGS ?=
test:
	go test $(RACE) $(TESTFLAGS) ./...

vet:
	go vet ./...

STATICCHECK ?= honnef.co/go/tools/cmd/staticcheck@2026.2.2
lint:
	go run $(STATICCHECK) ./...
```

- **`lint` runs staticcheck 2026.2.2**, pinned so that a new release of it cannot turn CI red by itself. It is not part of `check` because it needs the network the first time. A new pin changes this file and the check first, then each repository.
- **`vet` may do more**, as tty1's vets the 32-bit build too.

### CI

`.github/workflows/ci.yml`:

- **Runs on a push to `main` and on pull requests.**
- **The job that must pass before a merge is named `check`.** Its steps run `go mod tidy -diff`, `make check`, `make lint` and the standard's check (below).
- **Go `"1.27"`**, as `go-version: "1.27"`, never `go-version-file`, with `GOTOOLCHAIN: local`, so that CI never downloads a Go it did not ask for. The quotes keep YAML from reading a number: `1.30` would be Go 1.3.
- **A private repository runs on `${{ vars.CI_RUNNER || 'ubuntu-latest' }}`**: the company's runner when the variable names it, GitHub's when it does not. A public one runs on `ubuntu-latest`.
- **Every action is pinned to a full commit, with its version in a comment**, as `actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1`. The organization accepts nothing less. A workflow of this repository is called at a full commit too, and one of the repository's own by its `./` path.
- **A newer push cancels an older run on a pull request, never on `main`**, so that every push to `main` is checked to the end:

```yaml
concurrency:
  group: ci-${{ github.ref }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
```

**`.github/workflows/rerun.yml`** calls `retry.yml` of this repository for the workflows it names, as tty1's does, so that a run GitHub found no runner for is rerun without a person. [RELEASES.md](RELEASES.md#rerun-a-job-github-found-no-runner-for) has the file.

**A slow suite** may run a pull request's tests with `-short` and without the race detector, as long as the pull request also runs `make racecheck`, the race detector on the code that runs at once, and every push to `main` runs everything under it. breakshot does, by setting what `test` reads:

```yaml
env:
  TESTFLAGS: ${{ github.event_name == 'pull_request' && '-short' || '' }}
  RACE: ${{ github.event_name != 'pull_request' && '-race' || '' }}
```

The check cannot read whether a repository is private, so not which runner it should be on, nor whether an action's comment names its version.

## Every program players install

tty1 and the games, on top of the above:

- **`var version = "dev"`** in the main package, in a `.go` file at the root, and a `-version` flag that prints it. The release sets it to the tag, and tries the program with `--version`, which Go's flags take as the same.
- **`.github/workflows/release.yml`**, which calls `build.yml` and `publish.yml` of this repository, both at one commit, on tags `v*`. [RELEASES.md](RELEASES.md#what-a-repository-adds) has the file, for a public program and for one whose source is private.
- **`NOTICES`**, the licence of every module the program is built from, which every archive ships, and **`notices_test.go`**, which fails when the build gains a module `NOTICES` does not name.
- **A manual page under `man/`**, and `mancheck`, run by `check`, which fails on any warning from `mandoc -T lint -W warning`. Where mandoc is missing it says so and passes; CI installs it, so there the page is always checked.

The check cannot read the `-version` flag.

## Every game

breakshot, rustwake and each game made from merryround's template, on top of a program's:

- **Its manual page is `man/NAME.6`**, with the sections NAME, SYNOPSIS, DESCRIPTION, KEYS, ENVIRONMENT, EXIT STATUS and SEE ALSO in that order, in mdoc (`.Sh`) or in man (`.SH`). Others may come between, as breakshot's RULES does. Its ENVIRONMENT names every variable the game reads.
- **`make page`** writes `dist/NAME.wasm.gz` and `dist/wasm_exec.js`, as the release does for `page: true`, with the version stamped (`-X main.version=$(VERSION)`), and fails over 20 MB gzipped.
- **`make recording`** writes `NAME.gif` and `NAME.png`, and each row's where `release.yml` names rows (below), and nothing else, into the folder `$(MEDIA)` names, as [RELEASES.md](RELEASES.md#what-a-repository-adds) says, and `release.yml` passes it as `media: recording`. `make media`, where a game has it, makes the README's pictures.
- **`make run`** plays the game.
- **`terminal.go` and `page_js.go`**, where the game starts in a terminal and in a page.
- **A release repository, `usrgames/NAME.6`**, public, holding `LICENSE`, the game's `NOTICES`, a README with Install, Report a fault and License sections, and `release.yml` and `rerun.yml`. [RELEASES.md](RELEASES.md#a-program-whose-source-is-private) says what else it needs.
- **A row in the site's `games.json`.**

merryround meets these too, except a release repository and a row on the site: its program plays only the template, and it makes no more releases.

**A game made from merryround's template lists itself in `registered.json`**, as merryround lists the template: at its root, written by its `make manifest` and held by its `registered_test.go`, so that every other list is made from this one. Every game there has sealed rules, recorded runs and a how-to.

**A repository may hold several games,** though none does now. The manual page, the recording, the page build and the release repository are then the repository's, one of each, and `NAME` is the repository's name. `registered.json` lists every game, so that adding a game is an edit in that one repository, and every row has a recording too, `ROW.gif` and `ROW.png`, which `release.yml` asks for with `rows:`, as [RELEASES.md](RELEASES.md#what-a-repository-adds) says.

The check cannot read what a target makes when it runs, which variables a game reads, the release repository, or the site's row. Of `registered.json` it reads only that `registered_test.go` is beside it: what the list holds is that test's, in `make check`.

## Left free on purpose

These differ from one repository to the next, and that is fine. Do not make them the same:

- the frame rate;
- flags beyond `-version`;
- how a recording is made, by a command or by a test;
- caching in CI;
- the `go` line in `go.mod`, which CI does not read;
- skipping the tests for a change to docs alone;
- a trigger to run CI by hand;
- sections of the manual page beyond the seven.

## Running the check

The last steps of the `check` job in `ci.yml`, after `make check`, since `gofmt -l .` would read the folder they check this repository out into:

```yaml
      # The studio's standard: STANDARD.md of usrgames/.github, at the commit this repository meets.
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          repository: usrgames/.github
          ref: COMMIT
          path: .standard
          persist-credentials: false
      - name: the studio's standard
        run: sh .standard/standard/check.sh KIND NAME
```

`COMMIT` is the full commit of this repository that the repository meets, `KIND` its kind, and `NAME` its name, as `sh .standard/standard/check.sh game breakshot`. The check looks for that line in `ci.yml`, so it must name the repository's own kind and name.

**`ref:` is a full commit, never a branch, a tag or a short hash,** and the check fails a `ci.yml` that checks this repository out without one: at `main`, a change here would reach every repository at once, unreviewed by it.

It prints a line for each rule broken, naming the file and the rule, and fails; or it prints nothing and passes. It reads files only, builds and runs nothing, and runs under any POSIX `sh`. By hand, in the repository to check, with a clone of this one beside it:

```sh
sh ../.github/standard/check.sh game breakshot
```

A repository is held to the standard as it was at its `COMMIT`, and moves the pin when it is brought into line with a newer one. A change to this file changes `standard/check.sh` and its test, `standard/test.sh`, in the same commit.
