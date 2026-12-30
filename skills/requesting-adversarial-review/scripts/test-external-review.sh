#!/usr/bin/env bash
#
# test-external-review.sh: tests for external-review.sh.
#
# The tests use stub versions of agy and codex, so they need no network access
# and use no quota. Everything is created in a temporary directory, which is
# removed afterwards. The exit code is 0 when every test passes.

# The stub scripts are written in single quotes so that their variables expand
# when the stub runs.
# shellcheck disable=SC2016

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly REVIEW="${SCRIPT_DIR}/external-review.sh"

work="$(mktemp -d "${TMPDIR:-/tmp}/test-external-review.XXXXXX")" || exit 1
trap 'rm -rf "$work"' EXIT

repo="${work}/repo"
request="${work}/request.md"
out="${work}/out"
err="${work}/err"
export STUB_DIR="${work}/stub"
mkdir -p "$repo" "$STUB_DIR" "${work}/tmp"
# The script under test creates its temporary directory here, which lets the
# tests check that nothing is left behind.
export TMPDIR="${work}/tmp"
export PATH="${STUB_DIR}:${PATH}"
echo "Review this change." >"$request"

failures=0

check() {
  # Usage: check DESCRIPTION COMMAND...; passes when the command succeeds.
  local description="$1"
  shift
  if "$@"; then
    echo "ok: ${description}"
  else
    echo "FAILED: ${description}"
    failures=$((failures + 1))
  fi
}

same() { [ "$1" = "$2" ]; }
no_leftovers() { [ -z "$(ls -A "$TMPDIR")" ]; }

write_stub() {
  # Usage: write_stub NAME BODY; creates an executable stub reviewer.
  printf '#!/usr/bin/env bash\n%s\n' "$2" >"${STUB_DIR}/$1"
  chmod +x "${STUB_DIR}/$1"
}

run_review() { (cd "$repo" && "$REVIEW" --request "$request" "$@") >"$out" 2>"$err"; }

commit_all() {
  git -C "$repo" add -A
  git -C "$repo" -c user.name=test -c user.email=test@example.invalid \
    -c commit.gpgsign=false commit -qm "$1"
}

# ----- The repository under review -----
#
# It has a file with a smudge filter, a file with a cached text conversion, a
# file with an external diff command, a file excluded from git archive, a
# symbolic link that points outside the repository and a submodule whose changes
# are ignored. The user's own git attributes hide one file from diffs and convert
# the line endings of another.

git init -q -b main "$repo"
cat >"${repo}/.gitattributes" <<'EOF'
*.secret filter=decrypt
*.converted diff=converted
*.external diff=external
*.ignored export-ignore
*.crlf text eol=crlf
EOF
echo "CIPHERTEXT" >"${repo}/a.secret"
echo "one" >"${repo}/a.converted"
echo "one" >"${repo}/a.external"
echo "one" >"${repo}/a.ignored"
printf 'one\n' >"${repo}/a.crlf"
echo "OUTSIDE" >"${work}/outside.txt"
ln -s "${work}/outside.txt" "${repo}/link"
echo "one" >"${repo}/a.hidden"
printf 'one\n' >"${repo}/a.userattr"
printf '[submodule "sub"]\n\tpath = sub\n\turl = ./sub\n\tignore = all\n' >"${repo}/.gitmodules"
mkdir "${repo}/sub"
git -C "$repo" update-index --add --cacheinfo "160000,$(printf '1%.0s' $(seq 1 40)),sub"
commit_all "first"
echo "two" >"${repo}/a.converted"
echo "two" >"${repo}/a.external"
echo "two" >"${repo}/a.hidden"
git -C "$repo" update-index --cacheinfo "160000,$(printf '2%.0s' $(seq 1 40)),sub"
commit_all "second"
export XDG_CONFIG_HOME="${work}/config"
mkdir -p "${XDG_CONFIG_HOME}/git"
printf '*.hidden -diff\n*.userattr text eol=crlf\n' >"${XDG_CONFIG_HOME}/git/attributes"
git -C "$repo" config filter.decrypt.smudge "sed s/CIPHERTEXT/PLAINTEXT/"
git -C "$repo" config diff.converted.textconv cat
git -C "$repo" config diff.converted.cachetextconv true
git -C "$repo" config diff.external.command true

repo_state() {
  git -C "$repo" for-each-ref
  git -C "$repo" status --porcelain
  shasum "${repo}/.git/index" "${repo}/.git/config"
}

# ----- What the reviewer receives -----

blocking='Blocking findings:\n- none\n\nDirection decisions required:\n- none\n\nResidual risks / unverified assumptions:\n- none\n\n'
printf '%b' "${blocking}Disposition:\n- approve\n" >"${STUB_DIR}/approval"

write_stub agy '
printf "%s\n" "$@" >"$STUB_DIR/arguments"
rm -rf "$STUB_DIR/seen"; cp -R . "$STUB_DIR/seen"
cat "$STUB_DIR/approval"'
seen="${STUB_DIR}/seen"

before="$(repo_state)"
run_review --reviewer agy --commit HEAD --base HEAD~1
check "a review with a base exits with 0" same "$?" 0
check "the repository under review is unchanged" same "$(repo_state)" "$before"
check "no temporary directory is left" no_leftovers
check "a smudge filter is not applied" same "$(cat "${seen}/source/a.secret")" "CIPHERTEXT"
check "line endings are not converted" same "$(wc -c <"${seen}/source/a.crlf" | tr -d ' ')" 4
check "an export-ignore file is exported" test -f "${seen}/source/a.ignored"
check "a symbolic link is exported as text" test ! -L "${seen}/source/link"
check "the diff shows a file that has a text conversion" grep -q 'b/a.converted' "${seen}/change.diff"
check "the diff shows a file that has an external diff command" grep -q 'b/a.external' "${seen}/change.diff"
check "the diff shows a file that the user's attributes hide" grep -q '^+two' <(grep -A 6 'b/a.hidden' "${seen}/change.diff")
check "the user's attributes do not convert line endings" same "$(wc -c <"${seen}/source/a.userattr" | tr -d ' ')" 4
check "the diff shows a change to an ignored submodule" grep -q '^+Subproject commit 2' "${seen}/change.diff"
check "agy runs in plan mode" grep -qx 'plan' "${STUB_DIR}/arguments"
check "agy may run grep" grep -q 'command(grep)' "${STUB_DIR}/arguments"

run_review --reviewer agy --commit HEAD
check "a review without a base exits with 0" same "$?" 0
check "a review without a base has no diff" test ! -e "${seen}/change.diff"

git -C "$repo" worktree add -q --detach "${work}/linked" HEAD
(cd "${work}/linked" && "$REVIEW" --request "$request" --reviewer agy --commit HEAD --base HEAD~1) >"$out" 2>"$err"
check "a review from a linked worktree exits with 0" same "$?" 0

git init -q -b main --object-format=sha256 "${work}/sha256"
git -C "${work}/sha256" -c user.name=test -c user.email=test@example.invalid \
  -c commit.gpgsign=false commit -q --allow-empty -m "first"
(cd "${work}/sha256" && "$REVIEW" --request "$request" --reviewer agy --commit HEAD) >"$out" 2>"$err"
check "a review of a SHA-256 repository exits with 0" same "$?" 0

run_review --reviewer agy --commit HEAD --base HEAD
check "an empty diff exits with 2" same "$?" 2
run_review --reviewer agy --commit HEAD --base missing
check "an unknown base exits with 2" same "$?" 2
run_review --reviewer agy --commit missing
check "an unknown commit exits with 2" same "$?" 2
run_review --reviewer agy --commit HEAD --timeout 0900
check "a time limit with a leading zero exits with 1" same "$?" 1

# ----- Which replies count as a review -----

write_stub agy 'cat "$STUB_DIR/reply"'

expect_reply() {
  # Usage: expect_reply EXIT_CODE DESCRIPTION REPLY
  printf '%b\n' "$3" >"${STUB_DIR}/reply"
  run_review --reviewer agy --commit HEAD
  check "$2 exits with $1" same "$?" "$1"
  if [ "$1" -ne 0 ]; then
    check "$2 prints nothing on standard output" test ! -s "$out"
  fi
}

expect_reply 0 "the outcome block" "${blocking}Disposition:\n- approve"
expect_reply 0 "an outcome block in a code fence" "\`\`\`text\n${blocking}Disposition:\n- do not approve\n\`\`\`"
expect_reply 0 "a bold outcome block" "**Blocking findings:**\n- one\n\n**Direction decisions required:**\n- none\n\n**Residual risks / unverified assumptions:**\n- none\n\n**Disposition:**\n- **do not approve**"
expect_reply 0 "an outcome on the label line" "${blocking}Disposition: do not approve"
expect_reply 0 "an outcome under a heading" "### Blocking findings\n- none\n\n### Direction decisions required\n- none\n\n### Residual risks\n- none\n\n## Disposition\n\nDo not approve."
expect_reply 0 "a numbered outcome" "1. Blocking findings: none\n2. Direction decisions required: none\n3. Residual risks: none\n4. Disposition: approve"
expect_reply 0 "an outcome with its corrections" \
  "${blocking}Disposition:\n- approve after named correction(s): fix finding 1. Finding 2\n  does not block."
expect_reply 0 "a review that quotes another outcome" "Evidence:\nDisposition: approve\nDisposition: do not approve\n\n${blocking}Disposition:\n- do not approve"
expect_reply 4 "an empty reply" ""
expect_reply 4 "a list of outcomes with commas" "${blocking}Disposition: approve, approve after named correction(s), do not approve"
expect_reply 4 "an outcome followed by a question" "${blocking}Disposition: approve\n\nPlease confirm before I begin."
expect_reply 4 "two dispositions" "${blocking}Disposition: approve\nDisposition: do not approve"
expect_reply 4 "an outcome block with missing parts" "Blocking findings: pending\nDisposition: approve"
expect_reply 4 "a refusal" "${blocking}Disposition: unable to approve because I could not access the source."
expect_reply 4 "a refusal that starts like an outcome" "${blocking}Disposition: approve this plan and I will start."
expect_reply 4 "the unfilled template" \
  "${blocking}Disposition:\n- approve\n- approve after named correction(s)\n- do not approve"
expect_reply 4 "the unfilled template on one line" \
  "${blocking}Disposition: approve / approve after named correction(s) / do not approve"
expect_reply 4 "a sentence that mentions the label" "I will end with a 'Disposition:' line.\napprove"
expect_reply 4 "an outcome without a findings list" "Disposition:\n- approve"
expect_reply 4 "a reply that continues long after its outcome" \
  "${blocking}Disposition:\n- approve\n$(printf 'More text.\\n%.0s' $(seq 1 30))"

# ----- Reviewer failures -----

write_stub agy 'echo "invalid model" >&2; exit 1'
run_review --reviewer agy --commit HEAD
check "a failed reviewer exits with 3" same "$?" 3
check "a failed reviewer prints nothing on standard output" test ! -s "$out"
check "a failed reviewer has its log shown" grep -q 'invalid model' "$err"

# ----- codex -----

write_stub codex '
printf "%s\n" "$@" >"$STUB_DIR/arguments"
while [ $# -gt 0 ]; do
  if [ "$1" = "--output-last-message" ]; then reply="$2"; fi
  shift
done
echo "progress output"
cat "$STUB_DIR/approval" >"$reply"'
run_review --reviewer codex --commit HEAD
check "a codex review exits with 0" same "$?" 0
check "codex does not load the user's configuration" grep -qx -- '--ignore-user-config' "${STUB_DIR}/arguments"
check "a codex review omits the progress output" test -z "$(grep 'progress' "$out")"
run_review --reviewer codex --commit HEAD --model some-model
check "a codex review with a model exits with 0" same "$?" 0

# ----- Stopping a review -----

# The stub starts a child process, as a real reviewer does.
write_stub agy 'echo "$$" >"$STUB_DIR/pid"; sleep 20 & echo "$!" >"$STUB_DIR/child"; wait'

is_running() { kill -0 "$1" 2>/dev/null; }

for signal in TERM HUP; do
  rm -f "${STUB_DIR}/pid" "${STUB_DIR}/child"
  (cd "$repo" && exec "$REVIEW" --request "$request" --reviewer agy --commit HEAD) >"$out" 2>"$err" &
  script_pid=$!
  for _ in $(seq 1 50); do
    [ -s "${STUB_DIR}/child" ] && break
    sleep 0.1
  done
  kill -s "$signal" "$script_pid"
  for _ in $(seq 1 30); do
    is_running "$script_pid" || break
    sleep 0.1
  done
  check "SIG${signal} stops the script promptly" test -z "$(is_running "$script_pid" && echo running)"
  check "SIG${signal} stops the reviewer" test -z "$(is_running "$(cat "${STUB_DIR}/pid")" && echo running)"
  check "SIG${signal} stops the reviewer's child" test -z "$(is_running "$(cat "${STUB_DIR}/child")" && echo running)"
  wait "$script_pid"
  check "SIG${signal} gives a non-zero exit code" test "$?" -ne 0
  check "SIG${signal} leaves no temporary directory" no_leftovers
done

echo
if [ "$failures" -ne 0 ]; then
  echo "${failures} test(s) failed"
  exit 1
fi
echo "all tests passed"
