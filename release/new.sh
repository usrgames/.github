#!/bin/sh
# Makes a game's two repositories in usrgames, as RELEASES.md's "A new release repository" says:
# NAME, private, which holds its source, and NAME.6, public, which its releases are published
# from. Run by an owner of the organization, with their own gh login. It skips what is there
# already, so it can be run again, and takes several names at once.
#
#   sh release/new.sh NAME...                               both repositories of each NAME
#   sh release/new.sh --private NAME...                     NAME alone, for a rough
#   sh release/new.sh --public NAME...                      NAME.6 alone, once a game has its go
#   sh release/new.sh --secrets                             every game's two secrets again
#   sh release/new.sh --check [--private|--public] NAME...  reads only, and says what is missing
#
# Each secret is pasted when asked, once a run, and never shown. --check changes nothing and exits
# 1 when something is missing. Asked wrongly, it exits 2.

set -eu
org=usrgames
# The pair a new one copies: its private repository's runner, and its release repository's two
# rules, main and release tags, by their numbers in `gh api repos/usrgames/breakshot.6/rulesets`.
model=breakshot
rule_main=28108341
rule_tags=28108342

usage() {
	echo "usage: sh new.sh [--private|--public] NAME... | --secrets | --check [--private|--public] NAME..." >&2
	exit 2
}

die() {
	echo "new.sh: $1" >&2
	exit 1
}

check=
secrets=
half=both
case ${1-} in
--check) check=1 && shift ;;
--secrets) secrets=1 && shift && [ $# -eq 0 ] || usage ;;
esac
if [ -z "$secrets" ]; then
	case ${1-} in
	--private) half=private && shift ;;
	--public) half=public && shift ;;
	esac
	[ $# -gt 0 ] || usage
	for n; do
		# Spelled out, since a range such as a-z takes capitals too in some locales.
		case $n in '' | *[!abcdefghijklmnopqrstuvwxyz0123456789]*) usage ;; esac
	done
fi

# A secret is pasted with the terminal's echo off: put it back however the run ends.
trap 'if [ -t 0 ]; then stty echo; fi' EXIT
trap 'exit 130' INT TERM

# Every repository of the organization, a line each: its name, PUBLIC or PRIVATE, whether it is
# archived, whether it is empty, then the settings the two halves want.
repos=$(gh repo list "$org" --limit 1000 \
	--json name,visibility,isArchived,isEmpty,hasWikiEnabled,hasProjectsEnabled,hasIssuesEnabled,mergeCommitAllowed,squashMergeAllowed,rebaseMergeAllowed,deleteBranchOnMerge \
	--jq '.[] | "\(.name) \(.visibility) \(.isArchived) \(.isEmpty) \(.hasWikiEnabled) \(.hasProjectsEnabled) \(.hasIssuesEnabled) \(.mergeCommitAllowed) \(.squashMergeAllowed) \(.rebaseMergeAllowed) \(.deleteBranchOnMerge)"')

# look NAME: NAME's line of the listing, in $vis, empty when NAME is not made, $empty and the
# settings. A repository made in this run is not in it, so it reads as made empty with none set.
look() {
	vis='' empty=true wiki='' projects='' issues='' merge='' squash='' rebase='' delete=''
	line=$(printf '%s\n' "$repos" | awk -v n="$1" '$1 == n')
	[ -z "$line" ] || read -r _ vis _ empty wiki projects issues merge squash rebase delete <<EOF
$line
EOF
}

# holds LIST WORD: LIST, a line each, holds WORD.
holds() {
	printf '%s\n' "$1" | grep -qxF -- "$2"
}

missing=0
# want WHAT: WHAT is not there yet. --check says so and returns 0, so that the `|| ACTION` after
# it is skipped; otherwise it says it is making it and returns 1, so that ACTION makes it.
want() {
	missing=1
	if [ -n "$check" ]; then
		echo "missing: $1"
		return 0
	fi
	echo "making: $1"
	return 1
}

# left WHAT: WHAT is not there, and is not this script's to make.
left() {
	missing=1
	if [ -n "$check" ]; then echo "missing: $1"; else echo "yours to do: $1"; fi
}

# answer PROMPT: the owner's first line that is not blank, in $reply, so a return pressed after a
# paste is not taken for the next answer.
answer() {
	printf '%s' "$1" >&2
	reply=''
	while IFS= read -r reply && [ -z "$reply" ]; do :; done
}

# ask WHAT: the owner pastes WHAT, which is not shown, into $reply. A key runs to its END line.
ask() {
	if [ -t 0 ]; then stty -echo; fi
	answer "Paste $1, then press return: "
	case $reply in
	-----BEGIN*)
		while IFS= read -r line; do
			reply="$reply
$line"
			case $line in -----END*) break ;; esac
		done
		;;
	esac
	if [ -t 0 ]; then stty echo; fi
	echo >&2
}

key=''
token=''
# release_key: the release key, asked once a run. It ends with a newline, as a key file does.
release_key() {
	[ -z "$key" ] || return 0
	ask "the release key, RELEASE_KEY"
	case $reply in
	"-----BEGIN OPENSSH PRIVATE KEY-----"*"-----END OPENSSH PRIVATE KEY-----") ;;
	*) die "that is not the release key, so nothing was set with it" ;;
	esac
	key="$reply
"
}

# handover_token: the hand-over token, asked once a run.
handover_token() {
	[ -z "$token" ] || return 0
	ask "the hand-over token, HANDOVER_TOKEN"
	case $reply in
	github_pat_*) token=$reply ;;
	*) die "that is not a fine-grained token, so nothing was set with it" ;;
	esac
}

# put SECRET VALUE ARGS...: gh secret set SECRET ARGS, given VALUE on its standard input. printf is
# built into the shell, so VALUE is in no program's arguments.
put() {
	sname=$1 svalue=$2
	shift 2
	printf '%s' "$svalue" | gh secret set "$sname" "$@" >/dev/null
}

runner=''
# private NAME: the repository of NAME's source.
private() {
	r=$org/$1
	look "$1"
	case $vis in
	PRIVATE) ;;
	'')
		want "$r, private" || gh repo create "$r" --private >/dev/null
		if [ -n "$check" ]; then return 0; fi
		;;
	*) die "$r is $vis, so it is not a game's source" ;;
	esac
	[ "$wiki $merge $squash $rebase $delete" = "false false false true true" ] ||
		want "$r: wiki off, merging by rebase alone, a branch deleted once merged" ||
		gh repo edit "$r" --enable-wiki=false --enable-merge-commit=false --enable-squash-merge=false \
			--enable-rebase-merge --delete-branch-on-merge >/dev/null
	v=$(gh variable list -R "$r" --json name --jq '.[].name')
	holds "$v" CI_RUNNER || want "$r: the variable CI_RUNNER, as $model has it" || {
		[ -n "$runner" ] || runner=$(gh variable get CI_RUNNER -R "$org/$model")
		[ -n "$runner" ] || die "$org/$model has no CI_RUNNER to copy"
		gh variable set CI_RUNNER --body "$runner" -R "$r" >/dev/null
	}
	s=$(gh secret list -R "$r" --json name --jq '.[].name')
	holds "$s" HANDOVER_TOKEN || want "$r: the secret HANDOVER_TOKEN" || {
		handover_token
		put HANDOVER_TOKEN "$token" -R "$r"
	}
	[ "$empty" = false ] || left "$r: its first commit"
}

me=''
sixes=''
# envq: true for a release environment with a reviewer and a rule on what may enter, false for one
# without, and nothing when there is none.
envq='.environments[] | select(.name == "release") | any(.protection_rules[]?; .type == "required_reviewers" and (.reviewers | length) > 0) and .deployment_branch_policy.custom_branch_policies == true'
# public NAME: the repository NAME's releases are published from, NAME.6.
public() {
	r=$org/$1.6
	look "$1.6"
	case $vis in
	PUBLIC) ;;
	'')
		want "$r, public" || {
			answer "Describe $1 for $r, after \"The releases of $1, \": "
			[ -n "$reply" ] || die "$r needs a description"
			gh repo create "$r" --public --description "The releases of $1, $reply" \
				--homepage "https://usr.games/$1" >/dev/null
		}
		if [ -n "$check" ]; then return 0; fi
		;;
	*) die "$r is $vis, so it is not a release repository" ;;
	esac
	sixes="$sixes $r"
	[ "$wiki $projects $issues" = "false false true" ] ||
		want "$r: issues on, wiki and projects off" ||
		gh repo edit "$r" --enable-issues --enable-wiki=false --enable-projects=false >/dev/null
	# The rule on main refuses a push that is not a pull request, the first commit's too.
	if [ "$empty" = false ]; then
		rules=$(gh api "repos/$r/rulesets" --jq '.[].name')
		holds "$rules" main || want "$r: the rule main, as $model.6 has it" || rule "$rule_main" "$r"
		holds "$rules" "release tags" || want "$r: the rule release tags, as $model.6 has it" ||
			rule "$rule_tags" "$r"
	else
		left "$r: its first commit, then this again for its two rules"
	fi
	env=$(gh api "repos/$r/environments" --jq "$envq")
	if [ -z "$env" ] && [ -n "$check" ]; then
		want "$r: the release environment"
		want "$r: the release environment's tag rule v*"
		want "$r: the release environment's secret RELEASE_KEY"
		return 0
	fi
	[ "$env" = true ] || want "$r: the release environment, with you as its reviewer" || {
		[ -n "$me" ] || me=$(gh api user --jq .id)
		printf '{"reviewers": [{"type": "User", "id": %s}], "deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}\n' "$me" |
			gh api -X PUT "repos/$r/environments/release" --input - >/dev/null
	}
	p=$(gh api "repos/$r/environments/release/deployment-branch-policies" \
		--jq '.branch_policies[] | select(.type == "tag") | .name')
	holds "$p" 'v*' || want "$r: the release environment's tag rule v*" ||
		gh api -X POST "repos/$r/environments/release/deployment-branch-policies" \
			-f 'name=v*' -f type=tag >/dev/null
	k=$(gh secret list --env release -R "$r" --json name --jq '.[].name')
	holds "$k" RELEASE_KEY || want "$r: the release environment's secret RELEASE_KEY" || {
		release_key
		put RELEASE_KEY "$key" --env release -R "$r"
	}
}

# rule NUMBER REPO: a copy of the model's rule NUMBER in REPO.
rule() {
	gh api "repos/$org/$model.6/rulesets/$1" --jq '{name, target, enforcement, conditions, rules, bypass_actors}' |
		gh api -X POST "repos/$2/rulesets" --input - >/dev/null
}

# At the yearly renewal: the release key in every game's release repository, and the hand-over
# token in its private one. A game is a pair NAME and NAME.6, neither archived.
if [ -n "$secrets" ]; then
	games=$(printf '%s\n' "$repos" | awk '$3 == "false" { made[$1] = 1 }
		END { for (r in made) if (r ~ /\.6$/ && (substr(r, 1, length(r) - 2) in made)) print substr(r, 1, length(r) - 2) }' | sort)
	[ -n "$games" ] || die "no game has both its repositories"
	release_key
	handover_token
	for n in $games; do
		echo "setting: $org/$n.6's RELEASE_KEY and $org/$n's HANDOVER_TOKEN"
		put RELEASE_KEY "$key" --env release -R "$org/$n.6"
		put HANDOVER_TOKEN "$token" -R "$org/$n"
	done
	exit 0
fi

for n; do
	[ "$half" = public ] || private "$n"
	[ "$half" = private ] || public "$n"
done

if [ -n "$check" ]; then
	[ "$missing" = 1 ] || echo "Nothing is missing."
	exit "$missing"
fi
if [ -n "$sixes" ]; then
	echo
	echo "One step is yours, in the browser, since GitHub has no command for it: add these to the"
	echo "hand-over token's repositories, if they are not there yet. Until then a game's hand-over"
	echo "fails with HTTP 403."
	for r in $sixes; do echo "  $r"; done
fi
