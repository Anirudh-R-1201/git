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

test_done
