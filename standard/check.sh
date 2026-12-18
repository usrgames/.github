#!/bin/sh
# Holds a usr.games repository to STANDARD.md, by reading its files. It builds and runs nothing.
#
#   sh standard/check.sh KIND NAME [DIR]
#
# KIND is service, site, program or game; NAME is the repository's name; DIR is the repository,
# the current folder by default. It prints one line for each rule broken, naming the file and the
# rule, and exits 1; or prints nothing and exits 0. Asked wrongly, it says how and exits 2.
#
# It checks only what a line of a file shows. The rest of STANDARD.md is held by review: whether
# the repository is public or private, what a make target writes when it runs, the -version flag,
# the variables a game reads, a game's release repository, and its row in the site's games.json.

usage() {
	echo "usage: sh check.sh service|site|program|game NAME [DIR]" >&2
	exit 2
}
[ $# -eq 2 ] || [ $# -eq 3 ] || usage
kind=$1
name=$2
case $kind in service | site | program | game) ;; *) usage ;; esac
cd "${3:-.}" || exit 2

broken=0

# fail FILE RULE: a rule broken.
fail() {
	echo "$1: $2"
	broken=1
}

# A missing file is one line, from has. The other rules skip a file that is not there.

# has FILE: the file is there.
has() {
	[ -f "$1" ] || fail "$1" "missing"
}

# line FILE TEXT: FILE has a line that is TEXT exactly.
line() {
	[ ! -f "$1" ] || grep -qxF -- "$2" "$1" || fail "$1" "no line \"$2\""
}

# names FILE TEXT RULE: FILE holds TEXT somewhere.
names() {
	[ ! -f "$1" ] || grep -qF -- "$2" "$1" || fail "$1" "$3"
}

# finds FILE PATTERN RULE: a line of FILE matches the extended regular expression PATTERN.
finds() {
	[ ! -f "$1" ] || grep -qE -- "$2" "$1" || fail "$1" "$3"
}

# target T: the Makefile has a target T.
target() {
	[ ! -f Makefile ] || grep -qE "^$1:" Makefile || fail Makefile "no target $1"
}

# checks T: make check runs T, as one of its prerequisites.
checks() {
	[ ! -f Makefile ] || sed -n 's/^check:\(.*\)/ \1 /p' Makefile | tr '\t' ' ' | grep -qF " $1 " ||
		fail Makefile "check does not run $1"
}

# Every repository.

has LICENSE

has README.md
[ ! -f README.md ] || [ "$(head -n 1 README.md)" = "# $name" ] ||
	fail README.md "the first line is not \"# $name\""
line README.md "## Working on it"
line README.md "## License"

has .gitignore
for l in .DS_Store '*.test' '*.out' .idea/ .vscode/; do
	line .gitignore "$l"
done

has Makefile
for t in check fmtcheck test vet lint; do
	target "$t"
done
for t in fmtcheck test vet; do
	checks "$t"
done
line Makefile 'RACE ?= -race'
# shellcheck disable=SC2016 # the $ are make's, not the shell's
names Makefile 'go test $(RACE) $(TESTFLAGS) ./...' 'test does not run "go test $(RACE) $(TESTFLAGS) ./..."'
names Makefile honnef.co/go/tools/cmd/staticcheck@2026.2.2 "lint does not run honnef.co/go/tools/cmd/staticcheck@2026.2.2"

ci=.github/workflows/ci.yml
has "$ci"
finds "$ci" '^[[:space:]]+pull_request:' "does not run on pull requests"
if [ -f "$ci" ] && ! { grep -qE '^[[:space:]]+push:' "$ci" &&
	grep -qE 'branches:[[:space:]]*\[[[:space:]]*main[[:space:]]*\]' "$ci"; }; then
	fail "$ci" "does not run on a push to main"
fi
finds "$ci" '^  check:' "no job check"
names "$ci" 'go-version: "1.27"' 'does not ask for go-version: "1.27"'
[ ! -f "$ci" ] || ! grep -qF go-version-file "$ci" ||
	fail "$ci" 'takes Go from go-version-file, not go-version: "1.27"'
names "$ci" "GOTOOLCHAIN: local" "does not set GOTOOLCHAIN: local"
names "$ci" "cancel-in-progress: \${{ github.event_name == 'pull_request' }}" \
	"does not cancel runs in progress on pull requests only"
names "$ci" "go mod tidy -diff" "does not run go mod tidy -diff"
names "$ci" "make check" "does not run make check"
names "$ci" "make lint" "does not run make lint"
names "$ci" "standard/check.sh $kind $name" "does not run sh .standard/standard/check.sh $kind $name"

# The standard checked out at a full commit: at a branch or a tag, a change here would reach the
# repository before it moved its pin.
if [ -f "$ci" ]; then
	bad=$(awk -v q="'" -v f="$ci" '
		# value LINE: what follows the key, without quotes or a comment.
		function value(s) {
			sub(/^[^:]*:[ \t]*/, "", s)
			sub(/[ \t]+#.*$/, "", s)
			gsub(/"/, "", s)
			gsub(q, "", s)
			sub(/[ \t]+$/, "", s)
			return s
		}
		# ended: a step ended, which may have checked out the standard.
		function ended() {
			if (at && ref == "")
				printf "%s:%d: checks out usrgames/.github with no ref, not at a full commit\n", f, at
			else if (at && (length(ref) != 40 || ref ~ /[^0-9a-f]/))
				printf "%s:%d: checks out usrgames/.github at %s, not a full commit\n", f, at, ref
			at = 0
			ref = ""
		}
		BEGIN { dash = -1 }
		/^[ \t]*(#.*)?$/ { next }
		{
			# A step is a list item and the lines indented under its dash.
			match($0, /^[ \t]*/)
			if (dash >= 0 && RLENGTH <= dash) {
				ended()
				dash = -1
			}
			if (dash < 0 && $0 ~ /^[ \t]*-([ \t]|$)/) dash = RLENGTH
		}
		dash >= 0 && /^[ \t]*(-[ \t]+)?repository:/ && tolower(value($0)) == "usrgames/.github" {
			at = FNR
			n++
		}
		dash >= 0 && /^[ \t]*(-[ \t]+)?ref:/ { ref = value($0) }
		END {
			ended()
			if (!n) printf "%s: does not check out usrgames/.github\n", f
		}' "$ci")
	[ -z "$bad" ] || {
		echo "$bad"
		broken=1
	}
fi

# Every action and every shared workflow, in every workflow file, at a full commit.
for f in .github/workflows/*.yml .github/workflows/*.yaml; do
	[ -f "$f" ] || continue
	bad=$(awk -v q="'" '
		/^[ \t]*(-[ \t]+)?uses:/ {
			v = $0
			sub(/^[ \t]*(-[ \t]+)?uses:[ \t]*/, "", v)
			sub(/[ \t]+#.*$/, "", v)
			gsub(/"/, "", v)
			gsub(q, "", v)
			sub(/[ \t]+$/, "", v)
			if (v ~ /^\.\//) next
			n = split(v, part, "@")
			if (n < 2 || length(part[n]) != 40 || part[n] ~ /[^0-9a-f]/)
				printf "%s:%d: uses %s, not a full commit\n", FILENAME, FNR, v
		}' "$f")
	[ -z "$bad" ] || {
		echo "$bad"
		broken=1
	}
done

has .github/workflows/rerun.yml

# The site.

[ "$kind" != site ] || checks shellcheck

# Every program players install, and so every game.

case $kind in program | game)
	has NOTICES
	has notices_test.go
	grep -q '^var version = "dev"' ./*.go 2>/dev/null || fail "./*.go" 'none declares var version = "dev"'
	target mancheck
	checks mancheck
	line .gitignore "/$name"

	rel=.github/workflows/release.yml
	has "$rel"
	names "$rel" usrgames/.github/.github/workflows/build.yml@ "does not call build.yml of usrgames/.github"
	names "$rel" usrgames/.github/.github/workflows/publish.yml@ "does not call publish.yml of usrgames/.github"
	[ ! -f "$rel" ] || [ -z "$(sed -nE 's#.*usrgames/\.github/\.github/workflows/(build|publish)\.yml@([0-9a-f]+).*#\2#p' "$rel" | sort -u | sed -n 2p)" ] ||
		fail "$rel" "calls build.yml and publish.yml at more than one commit"
	finds "$rel" "tags:[[:space:]]*\[[[:space:]]*[\"']?v\*[\"']?[[:space:]]*\]" "does not run on tags v*"
	;;
esac

case $kind in program)
	page=
	for p in man/"$name".[1-9]; do
		[ ! -f "$p" ] || page=$p
	done
	[ -n "$page" ] || fail man "no manual page $name.1 to $name.9"
	;;
esac

# Every game.

case $kind in game)
	page=man/$name.6
	has "$page"
	if [ -f "$page" ]; then
		last=0
		prev=
		for s in NAME SYNOPSIS DESCRIPTION KEYS ENVIRONMENT "EXIT STATUS" "SEE ALSO"; do
			n=$(grep -nE "^\.(Sh|SH)[[:space:]]+\"?$s\"?[[:space:]]*$" "$page" | sed -n '1s/:.*//p')
			if [ -z "$n" ]; then
				fail "$page" "no section $s"
			elif [ "$n" -lt "$last" ]; then
				fail "$page" "section $s comes before $prev"
			else
				last=$n
				prev=$s
			fi
		done
	fi
	for t in page recording run; do
		target "$t"
	done
	has terminal.go
	has page_js.go
	finds "$rel" '^[[:space:]]*media:[[:space:]]*recording([[:space:]]|$)' "does not pass media: recording"
	[ ! -f .gitignore ] || grep -qxE '/dist/?' .gitignore || fail .gitignore 'no line "/dist"'

	# A game made from merryround's template, or a repository of several games, lists itself in
	# registered.json, and its own Go test, registered_test.go beside it, holds what the list says.
	# This reads only that the test is there.
	[ ! -f registered.json ] || has registered_test.go
	;;
esac

exit "$broken"
