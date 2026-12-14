#!/bin/sh
# Approves every release waiting in a release environment of usrgames, with one yes. Run by their
# reviewer, an owner of the organization, with their own gh login. It lists each run waiting, by
# name, tag and repository, asks once, and approves nothing unless the answer is yes.
#
#   sh release/approve.sh
#
# It exits 0 once all are approved or when none waits, and 1 on any other answer.

set -eu
org=usrgames
[ $# -eq 0 ] || {
	echo "usage: sh approve.sh" >&2
	exit 2
}

# A line for each run waiting: its repository, run, environment and tag.
waiting=''
repos=$(gh repo list "$org" --no-archived --limit 1000 --json name --jq '.[].name')
for r in $repos; do
	runs=$(gh api "repos/$org/$r/actions/runs?status=waiting" --jq '.workflow_runs[] | "\(.id) \(.head_branch)"')
	while read -r id tag; do
		[ -n "$id" ] || continue
		env=$(gh api "repos/$org/$r/actions/runs/$id/pending_deployments" \
			--jq '.[] | select(.environment.name == "release" and .current_user_can_approve) | .environment.id')
		[ -z "$env" ] || waiting="$waiting$r $id $env $tag
"
	done <<EOF
$runs
EOF
done

if [ -z "$waiting" ]; then
	echo "Nothing is waiting."
	exit 0
fi
echo "Waiting in a release environment:"
printf '%s' "$waiting" | while read -r r id env tag; do
	printf '  %-12s %-10s %s\n' "${r%.6}" "$tag" "$org/$r"
done
printf 'Approve all %s? Type yes to approve them: ' "$(printf '%s' "$waiting" | grep -c .)"
IFS= read -r answer || :
if [ "$answer" != yes ]; then
	echo "Nothing was approved."
	exit 1
fi
printf '%s' "$waiting" | while read -r r id env tag; do
	gh api -X POST "repos/$org/$r/actions/runs/$id/pending_deployments" \
		-F "environment_ids[]=$env" -f state=approved -f comment= >/dev/null
	echo "Approved ${r%.6} $tag."
done
