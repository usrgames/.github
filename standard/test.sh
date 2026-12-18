#!/bin/sh
# Tests standard/check.sh. Each fixture in testdata/standard, a small repository of one kind that
# meets the standard, must pass. Then each rule is broken alone, in a copy in a temporary folder,
# and the check must fail with a line that names it.
#
#   sh standard/test.sh
#
# SH is the shell the check runs under, sh by default: SH=dash sh standard/test.sh.

cd "$(dirname "$0")/.." || exit 2
SH=${SH:-sh}
work=$(mktemp -d "${TMPDIR:-/tmp}/standard.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
trap 'exit 2' INT TERM

ran=0
failed=0

# copy KIND: a fresh copy of KIND's fixture, at $repo.
copy() {
	repo=$work/$1
	rm -rf "$repo"
	cp -R "testdata/standard/$1" "$repo"
}

# run ARGS...: the check, its output in $out and its exit status in $status.
run() {
	out=$("$SH" standard/check.sh "$@" 2>&1)
	status=$?
	ran=$((ran + 1))
}

# report CASE: a case that did not go as it should.
report() {
	echo "FAIL: $1"
	echo "  exit $status, and it printed:"
	printf '%s\n' "$out" | sed 's/^/    /'
	failed=$((failed + 1))
}

# edit FILE HOW [ARG]: changes FILE in $repo. HOW is rm; sed, with its script; or put, with the
# one line of a new file.
edit() {
	f=$repo/$1
	case $2 in
	rm) rm "$f" ;;
	sed) sed "$3" "$f" >"$f.new" && mv "$f.new" "$f" ;;
	put) printf '%s\n' "$3" >"$f" ;;
	esac
}

# kinded KIND TEXT: TEXT with each % standing for KIND, which is also the fixture's name.
kinded() {
	printf '%s' "$2" | sed "s/%/$1/g"
}

# breaks KINDS FILE WANT HOW [ARG]: on the fixture of each of KINDS, the edit makes the check exit
# 1 with a line holding WANT.
breaks() {
	for k in $1; do
		copy "$k"
		edit "$(kinded "$k" "$2")" "$4" "$(kinded "$k" "${5-}")"
		want=$(kinded "$k" "$3")
		run "$k" "$k" "$repo"
		{ [ "$status" -eq 1 ] && printf '%s\n' "$out" | grep -qF -- "$want"; } ||
			report "$k: $2 $4 ${5-}: wanted \"$want\""
	done
}

# keeps KINDS FILE HOW [ARG]: on the fixture of each of KINDS, the check still passes after the edit.
keeps() {
	for k in $1; do
		copy "$k"
		edit "$(kinded "$k" "$2")" "$3" "$(kinded "$k" "${4-}")"
		run "$k" "$k" "$repo"
		{ [ "$status" -eq 0 ] && [ -z "$out" ]; } || report "$k: $2 $3 ${4-}: wanted a pass"
	done
}

# asked ARGS...: asked wrongly, the check exits 2.
asked() {
	run "$@"
	[ "$status" -eq 2 ] || report "asked with \"$*\": wanted exit 2"
}

ALL="service site program game"
PROGRAMS="program game"
CI=.github/workflows/ci.yml
RERUN=.github/workflows/rerun.yml
REL=.github/workflows/release.yml
PAGE=man/game.6

# The fixtures as they are.
for k in $ALL; do
	copy "$k"
	run "$k" "$k" "$repo"
	{ [ "$status" -eq 0 ] && [ -z "$out" ]; } || report "$k: the fixture as it is: wanted a pass"
done

asked
asked game
asked library x
asked game game "$work/nowhere"
asked game game . more

# Every repository.

breaks "$ALL" LICENSE "LICENSE: missing" rm

breaks "$ALL" README.md "README.md: missing" rm
breaks "$ALL" README.md 'README.md: the first line is not "# %"' sed '1s/.*/# another/'
breaks "$ALL" README.md 'README.md: the first line is not "# %"' sed '1y/abcdefghijklmnopqrstuvwxyz/ABCDEFGHIJKLMNOPQRSTUVWXYZ/'
breaks "$ALL" README.md 'README.md: no line "## Working on it"' sed '/^## Working on it$/d'
breaks "$ALL" README.md 'README.md: no line "## License"' sed 's/^## License$/## Licence/'

breaks "$ALL" .gitignore ".gitignore: missing" rm
breaks "$ALL" .gitignore '.gitignore: no line ".DS_Store"' sed '/^\.DS_Store$/d'
breaks "$ALL" .gitignore '.gitignore: no line ".DS_Store"' sed 's/^\.DS_Store$/# .DS_Store/'
breaks "$ALL" .gitignore '.gitignore: no line "*.test"' sed '/^\*\.test$/d'
breaks "$ALL" .gitignore '.gitignore: no line "*.out"' sed '/^\*\.out$/d'
breaks "$ALL" .gitignore '.gitignore: no line ".idea/"' sed 's/^\.idea\/$/.idea/'
breaks "$ALL" .gitignore '.gitignore: no line ".vscode/"' sed '/^\.vscode\/$/d'

breaks "$ALL" Makefile "Makefile: missing" rm
for t in check fmtcheck test vet lint; do
	breaks "$ALL" Makefile "Makefile: no target $t" sed "s/^$t:/$t-old:/"
done
for t in fmtcheck test vet; do
	breaks "$ALL" Makefile "Makefile: check does not run $t" sed "/^check:/s/ $t//"
done
breaks "$ALL" Makefile "Makefile: check does not run test" sed '/^check:/s/ test / tests /'
breaks "$ALL" Makefile 'Makefile: no line "RACE ?= -race"' sed 's/^RACE ?= -race$/RACE ?=/'
# shellcheck disable=SC2016 # the $ are make's, not the shell's
breaks "$ALL" Makefile 'Makefile: test does not run "go test $(RACE) $(TESTFLAGS) ./..."' sed 's/ $(TESTFLAGS)//'
breaks "$ALL" Makefile "Makefile: lint does not run honnef.co/go/tools/cmd/staticcheck@2026.2.2" sed 's/@2026\.2\.2/@2025.1.1/'

breaks "$ALL" "$CI" "$CI: missing" rm
breaks "$ALL" "$CI" "$CI: does not run on pull requests" sed '/^  pull_request:$/d'
breaks "$ALL" "$CI" "$CI: does not run on a push to main" sed 's/branches: \[main\]/branches: [next]/'
breaks "$ALL" "$CI" "$CI: does not run on a push to main" sed 's/^  push:$/  workflow_dispatch:/'
breaks "$ALL" "$CI" "$CI: no job check" sed 's/^  check:$/  test:/'
breaks "$ALL" "$CI" "$CI: no job check" sed 's/^  check:$/  test:/; s/^    timeout-minutes: 10$/    check: 10/'
breaks "$ALL" "$CI" "$CI: does not ask for go-version: \"1.27\"" sed 's/go-version: "1.27"/go-version: "1.26"/'
breaks "$ALL" "$CI" "$CI: does not ask for go-version: \"1.27\"" sed 's/go-version: "1.27"/go-version: 1.27/'
breaks "$ALL" "$CI" "$CI: takes Go from go-version-file" sed 's/go-version: "1.27"/go-version-file: go.mod/'
breaks "$ALL" "$CI" "$CI: does not set GOTOOLCHAIN: local" sed '/GOTOOLCHAIN: local/d'
breaks "$ALL" "$CI" "$CI: does not cancel runs in progress on pull requests only" sed 's/cancel-in-progress: .*/cancel-in-progress: true/'
breaks "$ALL" "$CI" "$CI: does not run go mod tidy -diff" sed 's/go mod tidy -diff/go mod tidy/'
breaks "$ALL" "$CI" "$CI: does not run make check" sed '/run: make check$/d'
breaks "$ALL" "$CI" "$CI: does not run make lint" sed '/run: make lint$/d'
breaks "$ALL" "$CI" "$CI: does not run sh .standard/standard/check.sh % %" sed 's/check\.sh % %$/check.sh % another/'

breaks "$ALL" "$CI" "$CI:35: checks out usrgames/.github at main, not a full commit" sed 's/ref: [0-9a-f]*$/ref: main/'
breaks "$ALL" "$CI" "$CI:35: checks out usrgames/.github at v1.0.0, not a full commit" sed 's/ref: [0-9a-f]*$/ref: v1.0.0/'
breaks "$ALL" "$CI" "$CI:35: checks out usrgames/.github at 63f7608, not a full commit" sed 's/ref: \([0-9a-f]\{7\}\)[0-9a-f]*$/ref: \1/'
breaks "$ALL" "$CI" "$CI:35: checks out usrgames/.github at 63F76089AB2A6BA47BFF9F9E02B10D5A7F74AD81, not a full commit" sed 's/ref: [0-9a-f]*$/ref: 63F76089AB2A6BA47BFF9F9E02B10D5A7F74AD81/'
breaks "$ALL" "$CI" "$CI:35: checks out usrgames/.github with no ref, not at a full commit" sed '/ref: [0-9a-f]*$/d'
breaks "$ALL" "$CI" "$CI:35: checks out usrgames/.github at main, not a full commit" sed 's/repository: usrgames/repository: UsrGames/; s/ref: [0-9a-f]*$/ref: main/'
breaks "$ALL" "$CI" "$CI:35: checks out usrgames/.github with no ref, not at a full commit" sed '25s/persist-credentials: false/ref: 63f76089ab2a6ba47bff9f9e02b10d5a7f74ad81/; 36d'
breaks "$ALL" "$CI" "$CI:35: checks out usrgames/.github at main, not a full commit" sed '/the studio.s standard$/d; /check\.sh % %$/d; s/ref: [0-9a-f]*$/ref: main/'
breaks "$ALL" "$CI" "$CI:25: checks out usrgames/.github with no ref, not at a full commit" sed 's/^    timeout-minutes: 10$/    ref: 63f76089ab2a6ba47bff9f9e02b10d5a7f74ad81/; 23,32d; 36d'
breaks "$ALL" "$CI" "$CI: does not check out usrgames/.github" sed '/repository: usrgames\/\.github$/d'
keeps "$ALL" "$CI" sed "s/ref: \([0-9a-f]*\)$/ref: '\1' # the standard/"
keeps "$ALL" "$CI" sed '/repository: usrgames/{h;d;}; /ref: [0-9a-f]*$/G'
keeps "$ALL" "$CI" sed '/repository: usrgames/{p;s/.*/# the pin, below/;G;}'
keeps "$ALL" "$CI" sed '/^  GOTOOLCHAIN: local$/{p;s/GOTOOLCHAIN: local/repository: usrgames\/.github/;}'

breaks "$ALL" "$CI" "uses actions/checkout@v7.0.1, not a full commit" sed 's/checkout@[0-9a-f]* # v7\.0\.1/checkout@v7.0.1/'
breaks "$ALL" "$CI" "uses actions/setup-go@b7ad1da, not a full commit" sed 's/setup-go@\([0-9a-f]\{7\}\)[0-9a-f]*/setup-go@\1/'
breaks "$ALL" "$CI" "uses actions/setup-go@B7AD1DAD31E06C5925EF5D2FC7AD053EF454303E, not a full commit" sed 's/setup-go@[0-9a-f]*/setup-go@B7AD1DAD31E06C5925EF5D2FC7AD053EF454303E/'
breaks "$ALL" "$RERUN" "$RERUN:15: uses usrgames/.github/.github/workflows/retry.yml@main, not a full commit" sed 's/retry\.yml@[0-9a-f]*/retry.yml@main/'
breaks "$ALL" .github/workflows/more.yaml ".github/workflows/more.yaml:1: uses actions/cache@v6, not a full commit" put "      - uses: actions/cache@v6"
breaks "$ALL" .github/workflows/more.yml ".github/workflows/more.yml:1: uses actions/cache, not a full commit" put "  - uses: 'actions/cache'"
keeps "$ALL" .github/workflows/more.yml put '      - uses: "actions/cache@55cc8345863c7cc4c66a329aec7e433d2d1c52a9" # v6.1.0'
keeps "$ALL" "$RERUN" sed 's#usrgames/\.github/\.github/workflows/retry\.yml@[0-9a-f]*#./.github/workflows/retry.yml#'

breaks "$ALL" "$RERUN" "$RERUN: missing" rm

# The site.

breaks site Makefile "Makefile: check does not run shellcheck" sed '/^check:/s/ shellcheck//'

# Every program players install, and so every game.

breaks "$PROGRAMS" NOTICES "NOTICES: missing" rm
breaks "$PROGRAMS" notices_test.go "notices_test.go: missing" rm
breaks "$PROGRAMS" main.go './*.go: none declares var version = "dev"' sed 's/"dev"/"devel"/'
breaks "$PROGRAMS" main.go './*.go: none declares var version = "dev"' rm
breaks "$PROGRAMS" Makefile "Makefile: no target mancheck" sed 's/^mancheck:/manlint:/'
breaks "$PROGRAMS" Makefile "Makefile: check does not run mancheck" sed '/^check:/s/ mancheck//'
breaks "$PROGRAMS" .gitignore '.gitignore: no line "/%"' sed '/^\/%$/d'

breaks "$PROGRAMS" "$REL" "$REL: missing" rm
breaks "$PROGRAMS" "$REL" "$REL: does not call build.yml of usrgames/.github" sed 's#/build\.yml@#/release.yml@#'
breaks "$PROGRAMS" "$REL" "$REL: does not call publish.yml of usrgames/.github" sed 's#/publish\.yml@#/release.yml@#'
breaks "$PROGRAMS" "$REL" "$REL: calls build.yml and publish.yml at more than one commit" sed 's/publish\.yml@[0-9a-f]*/publish.yml@4c0b30bab1c73ab727d2e273a0b2c506479df02a/'
breaks "$PROGRAMS" "$REL" "uses usrgames/.github/.github/workflows/build.yml@main, not a full commit" sed 's/build\.yml@[0-9a-f]*/build.yml@main/'
breaks "$PROGRAMS" "$REL" "$REL: does not run on tags v*" sed 's/tags: \["v\*"\]/tags: ["release-*"]/'
breaks "$PROGRAMS" "$REL" "$REL: does not run on tags v*" sed '/tags: \["v\*"\]/d'
keeps "$PROGRAMS" "$REL" sed "s/tags: \[\"v\*\"\]/tags: ['v*']/"

breaks program man/program.1 "man: no manual page program.1 to program.9" rm

# Every game.

breaks game "$PAGE" "$PAGE: missing" rm
for s in NAME SYNOPSIS DESCRIPTION KEYS ENVIRONMENT "EXIT STATUS" "SEE ALSO"; do
	breaks game "$PAGE" "$PAGE: no section $s" sed "/^\.Sh $s\$/d"
done
breaks game "$PAGE" "$PAGE: section KEYS comes before DESCRIPTION" sed 's/^\.Sh DESCRIPTION$/.Sh SWAP/; s/^\.Sh KEYS$/.Sh DESCRIPTION/; s/^\.Sh SWAP$/.Sh KEYS/'
keeps game "$PAGE" sed 's/^\.Sh /.SH /'
keeps game "$PAGE" sed 's/^\.Sh SEE ALSO$/.SH "SEE ALSO"/'

for t in page recording run; do
	breaks game Makefile "Makefile: no target $t" sed "s/^$t:/$t-old:/"
done
breaks game terminal.go "terminal.go: missing" rm
breaks game page_js.go "page_js.go: missing" rm
breaks game "$REL" "$REL: does not pass media: recording" sed 's/media: recording/media: media/'
breaks game "$REL" "$REL: does not pass media: recording" sed '/media: recording/d'
breaks game .gitignore '.gitignore: no line "/dist"' sed '/^\/dist$/d'
keeps game .gitignore sed 's/^\/dist$/\/dist\//'

# A game made from merryround's template, or a repository of several games, lists itself in
# registered.json, held by registered_test.go beside it. The game fixture has neither, as
# breakshot and rustwake, and passes above.
MANIFEST='{"schema":1,"program":"game","games":[]}'
breaks game registered.json "registered_test.go: missing" put "$MANIFEST"
copy game
edit registered.json put "$MANIFEST"
edit registered_test.go put "package main"
run game game "$repo"
{ [ "$status" -eq 0 ] && [ -z "$out" ]; } || report "game: registered.json with registered_test.go: wanted a pass"

if [ "$failed" -gt 0 ]; then
	echo "$failed of $ran cases failed"
	exit 1
fi
echo "all $ran cases passed"
