#!/bin/sh
# Tests release/new.sh and release/approve.sh as a dry run. Each case runs one against the stand-in
# gh in testdata/release/bin, which answers from a file of facts and records every call, and holds
# the calls and what was printed to testdata/release/CASE.calls and CASE.out. Nothing here calls
# GitHub.
#
#   sh release/test.sh
#
# SH is the shell the scripts run under, sh by default: SH=dash sh release/test.sh. UPDATE=1 writes
# what each case did as its golden lists, to be read line by line before they are committed.

cd "$(dirname "$0")/.." || exit 2
SH=${SH:-sh}
work=$(mktemp -d "${TMPDIR:-/tmp}/release.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
trap 'exit 2' INT TERM
PATH=$PWD/testdata/release/bin:$PATH
STUB_LOG=$work/calls
export PATH STUB_LOG STUB_FACTS

# Made up for the test: what the owner pastes. Neither is a secret.
key='-----BEGIN OPENSSH PRIVATE KEY-----
not-a-real-key
-----END OPENSSH PRIVATE KEY-----'
token=github_pat_not-a-real-token

ran=0
failed=0

# report CASE WHAT: a case that did not go as it should.
report() {
	echo "FAIL: $1: $2"
	failed=$((failed + 1))
}

# run FACTS INPUT SCRIPT ARGS...: SCRIPT with ARGS, given INPUT, against testdata/release/FACTS.facts;
# its calls in $STUB_LOG, what it printed in $work/out, and its exit status in $status.
run() {
	STUB_FACTS=testdata/release/$1.facts
	input=$2
	script=$3
	shift 3
	: >"$STUB_LOG"
	printf '%s' "$input" | "$SH" "release/$script" "$@" >"$work/out" 2>&1
	status=$?
	ran=$((ran + 1))
}

# golden CASE STATUS FACTS INPUT SCRIPT ARGS...: the run exits STATUS, makes exactly the calls in
# testdata/release/CASE.calls, prints exactly CASE.out, and shows no secret: neither is printed,
# and the calls hold them only as what gh was given on its standard input.
golden() {
	c=$1 want=$2
	shift 2
	run "$@"
	if [ -n "${UPDATE-}" ]; then
		cp "$STUB_LOG" "testdata/release/$c.calls"
		cp "$work/out" "testdata/release/$c.out"
	fi
	[ "$status" -eq "$want" ] || report "$c" "exit $status, wanted $want"
	diff -u "testdata/release/$c.calls" "$STUB_LOG" || report "$c" "the calls differ from $c.calls"
	diff -u "testdata/release/$c.out" "$work/out" || report "$c" "what it printed differs from $c.out"
	! grep -q not-a-real "$work/out" || report "$c" "it printed a secret"
	! grep -v '^< ' "$STUB_LOG" | grep -q not-a-real || report "$c" "a secret is in a call's arguments"
}

# reads_only CASE: the last run changed nothing.
reads_only() {
	! grep -Eq '^gh (repo create|repo edit|variable set|secret set|api -X)' "$STUB_LOG" ||
		report "$1" "it changed something"
}

# sets_no_secret CASE: the last run set no secret.
sets_no_secret() {
	! grep -q '^gh secret set' "$STUB_LOG" || report "$1" "it set a secret"
}

# refused ARGS...: asked wrongly, new.sh exits 2 and calls nothing.
refused() {
	run empty '' new.sh "$@"
	{ [ "$status" -eq 2 ] && [ ! -s "$STUB_LOG" ]; } || report "new.sh $*" "exit $status, wanted 2 and no call"
}

newpair="$token
a game for the test
$key
another game for the test
"

# Both halves of two new games: the token and the key are asked once, a description for each.
golden new 0 empty "$newpair" new.sh howfar putt
# The private half alone, for a rough.
golden private 0 empty "$token
" new.sh --private glint
# The public half of a game whose private half is made, its first commit pushed, and a release
# environment there with no reviewer, as GitHub makes one by itself.
golden public 0 public "$key
" new.sh --public howfar
# Run again on two games that are whole: it reads, and changes nothing.
golden again 0 full '' new.sh howfar putt
reads_only again
# --check reads only, and says what is missing.
golden check 1 check '' new.sh --check howfar glint
reads_only check
golden check-clean 0 full '' new.sh --check --public howfar putt
reads_only check-clean
# --secrets: every pair, neither archived, gets both again.
golden secrets 0 secrets "$key
$token
" new.sh --secrets
# A paste that is not what was asked for sets nothing.
golden wrong-token 1 empty 'not a token
' new.sh --private glint
sets_no_secret wrong-token
golden wrong-key 1 public "$token
" new.sh --public howfar
sets_no_secret wrong-key
# A name that is a public repository's is no game's source.
golden public-name 1 empty '' new.sh --private tty1
reads_only public-name

refused
refused --check
refused --private
refused --secrets howfar
refused --check --secrets
refused --private --public howfar
refused Howfar
refused how-far
refused 'how far'

golden approve-yes 0 approve 'yes
' approve.sh
golden approve-no 1 approve 'no
' approve.sh
reads_only approve-no
golden approve-none 0 none '' approve.sh
reads_only approve-none
run empty '' approve.sh now
{ [ "$status" -eq 2 ] && [ ! -s "$STUB_LOG" ]; } || report "approve.sh now" "exit $status, wanted 2 and no call"

if [ "$failed" -gt 0 ]; then
	echo "$failed of $ran cases failed"
	exit 1
fi
echo "all $ran cases passed"
