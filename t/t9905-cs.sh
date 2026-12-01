#!/bin/sh

test_description='git cs context messages'

. ./test-lib.sh

test_expect_success 'commit records one message on a new ref' '
	test_commit code &&
	git cs commit runs/r1/alpha --kind finding --from alpha -m "Use WAL mode" >out &&
	read commit id <out &&
	test "$(git rev-parse refs/cs/runs/r1/alpha)" = $commit &&
	git ls-tree --name-only $commit >names &&
	echo message >expect &&
	test_cmp expect names &&
	printf "kind: finding\nid: %s\nfrom: alpha\n\nUse WAL mode\n" $id >expect &&
	git cat-file blob $commit:message >actual &&
	test_cmp expect actual &&
	echo $id | grep "^[0-9a-f]\{32\}\$" &&
	git log -1 --format=%s $commit >actual &&
	echo "finding: Use WAL mode" >expect &&
	test_cmp expect actual &&
	test "$(git rev-parse HEAD)" = "$(git rev-parse code)"
'

test_expect_success 'commit appends, recording path blobs from the top of the tree' '
	first=$(git rev-parse refs/cs/runs/r1/alpha) &&
	mkdir sub &&
	echo spaced >"a b.t" &&
	(
		cd sub &&
		git cs commit runs/r1/alpha --kind decision --from alpha \
			--path code.t --path "a b.t" --supersedes abc123 \
			-m "$(printf "Keep WAL\n\nbody")"
	) >out &&
	read commit id <out &&
	test "$(git rev-parse $commit^)" = $first &&
	blob=$(git hash-object code.t) &&
	{
		echo "kind: decision" &&
		echo "id: $id" &&
		echo "from: alpha" &&
		echo "supersedes: abc123" &&
		echo "path: $blob code.t" &&
		echo "path: $(git hash-object "a b.t") a b.t" &&
		echo &&
		printf "Keep WAL\n\nbody\n"
	} >expect &&
	git cat-file blob $commit:message >actual &&
	test_cmp expect actual
'

test_expect_success 'commit refuses invalid input without moving the ref' '
	tip=$(git rev-parse refs/cs/runs/r1/alpha) &&
	test_must_fail git cs commit runs/r1/alpha --kind Bad --from a -m x &&
	test_must_fail git cs commit runs/r1/alpha --kind k --from "a b" -m x &&
	test_must_fail git cs commit runs/r1/alpha --kind k --from a --supersedes xyz -m x &&
	test_must_fail git cs commit "bad..name" --kind k --from a -m x &&
	test_must_fail git cs commit runs/r1/alpha --kind k --from a --path missing -m x &&
	test_must_fail git cs commit runs/r1/alpha --kind k --from a &&
	test "$(git rev-parse refs/cs/runs/r1/alpha)" = $tip
'

print_records () {
	for c
	do
		echo "$c $(git cat-file -s $c:message)" &&
		git cat-file blob $c:message &&
		echo || return 1
	done
}

test_expect_success 'context prints the messages of several refs oldest first' '
	a1=$(git rev-parse refs/cs/runs/r1/alpha^) &&
	a2=$(git rev-parse refs/cs/runs/r1/alpha) &&
	test_tick &&
	git cs commit runs/r1/beta --kind finding --from beta -m "First" >out &&
	read b1 id <out &&
	test_tick &&
	git cs commit runs/r1/beta --kind failure --from beta -m "Second" >out &&
	read b2 id <out &&
	print_records $a1 $a2 $b1 $b2 >expect &&
	git cs context --glob="refs/cs/runs/*" >actual &&
	test_cmp expect actual &&
	print_records $b1 >expect &&
	git cs context refs/cs/runs/r1/beta~1 >actual &&
	test_cmp expect actual
'

test_expect_success 'context leaves out superseded messages' '
	a1=$(git rev-parse refs/cs/runs/r1/alpha^) &&
	a2=$(git rev-parse refs/cs/runs/r1/alpha) &&
	old=$(git cat-file blob $a1:message | sed -n "s/^id: //p") &&
	test_tick &&
	git cs commit runs/r1/beta --kind decision --from beta \
		--supersedes $old -m "supersedes: not a header here" >out &&
	read b3 id <out &&
	git cs context refs/cs/runs/r1/alpha refs/cs/runs/r1/beta >actual &&
	print_records $a2 $(git rev-list --reverse refs/cs/runs/r1/beta) >expect &&
	test_cmp expect actual &&
	print_records $a1 $a2 >expect &&
	git cs context refs/cs/runs/r1/alpha >actual &&
	test_cmp expect actual
'

test_expect_success 'a superseded correction does not bring back what it corrected' '
	git cs commit chain --kind decision --from a -m A >out &&
	read ca ida <out &&
	git cs commit chain --kind decision --from a --supersedes $ida -m B >out &&
	read cb idb <out &&
	git cs commit chain --kind decision --from a --supersedes $idb -m C >out &&
	read cc idc <out &&
	print_records $cc >expect &&
	git cs context refs/cs/chain >actual &&
	test_cmp expect actual
'

test_expect_success 'context prints nothing for no checkpoints and fails on a bad revision' '
	git cs context --glob="refs/cs/none/*" >actual &&
	test_must_be_empty actual &&
	test_must_fail git cs context refs/cs/missing
'

test_done
