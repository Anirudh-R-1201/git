#!/bin/sh
# Record context messages as commits under refs/cs/, one message per commit.

SUBDIRECTORY_OK=Yes
USAGE='commit <name> --kind <kind> --from <sender> [--path <path>]... [--supersedes <id>] -m <message>
   or: git cs context <revision>...'
# git-sh-setup handles -h before trying to find a repository.
test "$1" != --help-all || set -- -h
. git-sh-setup
cd_to_toplevel

cmd_commit () {
	ref=refs/cs/$1 kind= from= paths= supersedes= message=
	shift
	while test $# -gt 1
	do
		case "$1" in
		--kind) kind=$2 ;;
		--from) from=$2 ;;
		--path) blob=$(git hash-object -- "$2") || exit
			paths="${paths}path: $blob $2
" ;;
		--supersedes) supersedes=$2 ;;
		-m) message=$2 ;;
		*) usage ;;
		esac
		shift 2
	done
	test $# = 0 && test -n "$message" || usage
	git check-ref-format "$ref" || die "invalid name: ${ref#refs/cs/}"
	case "$kind" in
	""|*[!a-z-]*) die "invalid kind: $kind" ;;
	esac
	case "$from" in
	""|*[!A-Za-z0-9._-]*) die "invalid sender: $from" ;;
	esac
	case "$supersedes" in
	*[!0-9a-f]*) die "invalid id: $supersedes" ;;
	esac
	tip=$(git rev-parse -q --verify $ref)
	id=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n') &&
	msg=$(
		printf 'kind: %s\nid: %s\nfrom: %s\n' "$kind" "$id" "$from"
		test -z "$supersedes" || echo "supersedes: $supersedes"
		printf '%s\n%s' "$paths" "$message"
	) &&
	blob=$(printf '%s\n' "$msg" | git hash-object -w --stdin) &&
	tree=$(printf '100644 blob %s\tmessage\n' $blob | git mktree) &&
	commit=$(git commit-tree $tree ${tip:+-p $tip} \
		-m "$kind: $(printf '%s\n' "$message" | sed q)") &&
	git update-ref $ref $commit "$tip" &&
	echo $commit $id
}

cmd_context () {
	revs=$(git rev-list --reverse --date-order "$@") || exit
	test -n "$revs" || return 0
	printf '%s\n' $revs |
	sed 's/.*/&:message &/' |
	git cat-file --batch='%(rest) %(objectsize)' |
	# Each message is <size> bytes of lines plus the newline cat-file adds.
	LC_ALL=C awk '
		left == 0 { n++; head[n] = $0; left = $2 + 1; header = 1; next }
		{
			msg[n] = msg[n] $0 "\n"
			left -= length($0) + 1
			if ($0 == "") header = 0
			else if (header && sub(/^supersedes: /, "")) gone[$0] = 1
			else if (header && sub(/^id: /, "")) id[n] = $0
		}
		END {
			for (i = 1; i <= n; i++)
				if (!(id[i] in gone)) printf "%s\n%s", head[i], msg[i]
		}'
}

case "$1" in
commit) shift; cmd_commit "$@" ;;
context) shift; cmd_context "$@" ;;
*) usage ;;
esac
