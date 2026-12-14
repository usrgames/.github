# .github

What every usr.games repository shares.

| Path | What |
|---|---|
| `profile/README.md` | The page GitHub shows at the top of the organization. |
| `.github/workflows/build.yml`, `.github/workflows/publish.yml` | The two halves of the one workflow every repository releases with: the first builds a release, the second signs and publishes it. [RELEASES.md](RELEASES.md) says what they do and how to call them. |
| `.github/workflows/retry.yml` | Reruns a run's failed jobs when GitHub found no runner for one of them. [RELEASES.md](RELEASES.md) says how to call it. |
| `.github/workflows/rerun.yml` | Calls it for this repository's `ci`. |
| `.github/workflows/ci.yml` | Rehearses both halves, and the rule in `retry.yml`, and tests the standard's check and the release scripts, on every pull request here. |
| `STANDARD.md` | What every studio repository has, and what a program and a game add. |
| `standard/check.sh` | Holds a repository to it, by reading its files, from that repository's CI. `STANDARD.md` says how to call it. |
| `standard/test.sh` | Tests the check: each fixture in `testdata/standard` passes, and each rule broken alone fails. |
| `release/new.sh` | Makes a game's two repositories, with their rules, environment and secrets, for an owner of the organization. [RELEASES.md](RELEASES.md#a-new-release-repository) says how. |
| `release/approve.sh` | Approves every release waiting, with one yes. [RELEASES.md](RELEASES.md#what-happens-on-a-tag) says how. |
| `release/test.sh` | Tests both as a dry run, against a stand-in `gh`: each case makes exactly the calls in `testdata/release`. |
| `testdata/hello` | The small program the rehearsal releases. |
| `testdata/retry` | The runs the rehearsal of `retry.yml` reads, saved from GitHub's API. |
| `testdata/standard` | One small repository of each kind that meets the standard: files only, no program. |
| `testdata/release` | The stand-in `gh`, the facts it answers from, and each case's calls and what it prints. |

The picture at the top of the profile page is `site/card.png` of [usr.games](https://github.com/usrgames/usr.games), loaded from its `main` branch. A test draws it there, so it is not copied here.

The profile page's table lists only what a visitor can open: a private repository has no row, and a game's release repository gets one when it is made. When a public repository joins the organization, or changes what it holds, its row changes too.

## License

MIT. See [LICENSE](LICENSE).
