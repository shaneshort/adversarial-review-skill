#!/usr/bin/env bash
#
# external-review.sh: run one outside reviewer (agy or codex) over an exact commit.
#
# The script exports the commit into a throwaway directory, gives the reviewer
# the bundled reviewer guidelines and the review request, and prints the review
# on standard output. Diagnostics go to standard error.
#
# Run with --help for the options and the exit codes.

set -euo pipefail

readonly DEFAULT_AGY_MODEL="Gemini Neon (High)"
readonly DEFAULT_TIMEOUT_SECONDS=1800

# Exit codes. A caller must treat every non-zero code as "no accepted review".
readonly EXIT_USAGE=1
readonly EXIT_PREREQUISITE=2
readonly EXIT_REVIEWER_FAILED=3
readonly EXIT_NOT_A_REVIEW=4

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly GUIDE="${SCRIPT_DIR}/../adversarial-llm-code-review-guidelines-final.md"

usage() {
  cat <<EOF
Usage: external-review.sh --reviewer agy|codex --commit REVISION --request FILE
                          [--base REVISION] [--model NAME] [--timeout SECONDS]

Run from inside the git repository under review.

  --reviewer NAME    The outside reviewer to run: agy or codex.
  --commit REVISION  The commit to review. Any git revision is accepted and is
                     resolved to a full hash before the review starts.
  --request FILE     The review request, written from the template in
                     requesting-llm-code-review-guidelines.md.
  --base REVISION    The comparison point. When given, the reviewer also receives
                     the diff from the merge base of this revision to the commit.
                     Leave it out to review the whole tree with no diff.
  --model NAME       The reviewer's model. The default for agy is
                     "${DEFAULT_AGY_MODEL}". The default for codex is
                     the one that codex selects. The user's codex configuration
                     is not read.
  --timeout SECONDS  The time limit for the review, as a whole number greater
                     than zero (default ${DEFAULT_TIMEOUT_SECONDS}).

The reviewer sees the files that git tracks at the commit, without the git
history. The files hold the committed content: git filters and line-ending
conversion are not applied, so an encrypted file stays encrypted and a Git LFS
file is a pointer. A symbolic link is a text file that holds its target. The
contents of submodules are not included.

The reviewer is not confined to the export and can read other files on this
machine. agy is denied file writes unless the user's own agy settings allow them.
codex runs in its read-only sandbox, without the user's MCP servers.

The review is printed on standard output.

Exit codes:
  0  The review was printed.
  ${EXIT_USAGE}  Usage error.
  ${EXIT_PREREQUISITE}  A prerequisite is missing: the reviewer command, the timeout command,
     a git repository, a valid commit, or a difference to review. This code
     is also used when the export cannot be created.
  ${EXIT_REVIEWER_FAILED}  The reviewer failed or timed out.
  ${EXIT_NOT_A_REVIEW}  The reply does not end with the standard review outcome, so it is not
     accepted as a completed review. The reply is printed on standard error.
EOF
}

die() {
  local code="$1"
  shift
  echo "error: $*" >&2
  exit "$code"
}

reviewer=""
revision=""
base_revision=""
request=""
model=""
timeout_seconds="$DEFAULT_TIMEOUT_SECONDS"

while [ $# -gt 0 ]; do
  case "$1" in
    --reviewer | --commit | --base | --request | --model | --timeout)
      [ $# -ge 2 ] || die "$EXIT_USAGE" "option '$1' needs a value"
      case "$1" in
        --reviewer) reviewer="$2" ;;
        --commit) revision="$2" ;;
        --base) base_revision="$2" ;;
        --request) request="$2" ;;
        --model) model="$2" ;;
        --timeout) timeout_seconds="$2" ;;
      esac
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      die "$EXIT_USAGE" "unknown argument '$1'"
      ;;
  esac
done

case "$reviewer" in
  agy | codex) ;;
  "") die "$EXIT_USAGE" "--reviewer is required (agy or codex)" ;;
  *) die "$EXIT_USAGE" "unknown reviewer '$reviewer' (expected agy or codex)" ;;
esac
[ -n "$revision" ] || die "$EXIT_USAGE" "--commit is required"
[ -n "$request" ] || die "$EXIT_USAGE" "--request is required"
[ -r "$request" ] || die "$EXIT_USAGE" "cannot read the request file '$request'"
[ -s "$request" ] || die "$EXIT_USAGE" "the request file '$request' is empty"
case "$timeout_seconds" in
  # A leading zero is rejected because shell arithmetic reads it as octal.
  "" | *[!0-9]* | 0*) die "$EXIT_USAGE" "--timeout must be a whole number of seconds greater than zero, without a leading zero" ;;
esac

[ -r "$GUIDE" ] || die "$EXIT_PREREQUISITE" "the reviewer guidelines are missing: $GUIDE"
command -v "$reviewer" >/dev/null 2>&1 \
  || die "$EXIT_PREREQUISITE" "the '$reviewer' command is not on the PATH"
# macOS does not ship a timeout command; GNU coreutils provides one.
command -v timeout >/dev/null 2>&1 \
  || die "$EXIT_PREREQUISITE" "the 'timeout' command is not on the PATH (install GNU coreutils)"
repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" \
  || die "$EXIT_PREREQUISITE" "the current directory is not inside a git repository"
commit="$(git rev-parse --verify --quiet "${revision}^{commit}")" \
  || die "$EXIT_PREREQUISITE" "'$revision' is not a commit in this repository"
base_commit=""
if [ -n "$base_revision" ]; then
  git rev-parse --verify --quiet "${base_revision}^{commit}" >/dev/null \
    || die "$EXIT_PREREQUISITE" "'$base_revision' is not a commit in this repository"
  base_commit="$(git merge-base "$base_revision" "$commit" 2>/dev/null)" \
    || die "$EXIT_PREREQUISITE" "'$base_revision' has no common ancestor with the commit under review"
fi

if [ "$reviewer" = "agy" ] && [ -z "$model" ]; then
  model="$DEFAULT_AGY_MODEL"
fi

work=""
reviewer_pid=""

cleanup() {
  # The reviewer is stopped before its working directory is removed. The
  # process is GNU timeout, which passes the signal on to the reviewer and to
  # the reviewer's child processes.
  if [ -n "$reviewer_pid" ]; then
    kill -TERM "$reviewer_pid" 2>/dev/null || true
    wait "$reviewer_pid" 2>/dev/null || true
  fi
  if [ -n "$work" ]; then
    rm -rf "$work"
  fi
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

work="$(mktemp -d "${TMPDIR:-/tmp}/external-review.XXXXXX")" \
  || die "$EXIT_PREREQUISITE" "could not create a temporary directory"
review_dir="${work}/review"
reply="${work}/reply.txt"
log="${work}/reviewer.log"
export_repo="${work}/export.git"

# Run git in a temporary repository that borrows the objects of the repository
# under review and has none of its configuration. The configuration and the
# attributes of the user and the system are left out as well. This has two
# purposes:
# - The reviewer receives the committed content. A configured smudge filter
#   could otherwise decrypt a file before it is sent to an outside model.
# - The repository under review is only read. A configured text conversion can
#   otherwise write refs to it, and an external diff command can leave files
#   out of the diff.
# The repository's attributes come from an empty tree. Without attributes, git
# does not convert line endings or hide a file's changes from the diff. Symbolic links are written as
# text files, so that a link does not lead the reviewer out of the export.
export_git() {
  env -u GIT_CONFIG_COUNT -u GIT_CONFIG_PARAMETERS \
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_ATTR_NOSYSTEM=1 \
    GIT_INDEX_FILE="${work}/index" \
    git --git-dir="$export_repo" --work-tree="${review_dir}/source" \
    --attr-source="$empty_tree" -c core.attributesFile=/dev/null \
    -c core.symlinks=false -c core.autocrlf=false "$@"
}

create_export() {
  local objects object_format
  objects="$(git -C "$repo_root" rev-parse --path-format=absolute --git-path objects)" || return 1
  object_format="$(git -C "$repo_root" rev-parse --show-object-format)" || return 1
  mkdir -p "${review_dir}/source" || return 1
  git init --quiet --bare --template= --object-format="$object_format" "$export_repo" || return 1
  printf '%s\n' "$objects" >"${export_repo}/objects/info/alternates" || return 1
  empty_tree="$(git --git-dir="$export_repo" hash-object -t tree -w /dev/null)" || return 1
  export_git read-tree "$commit" || return 1
  export_git checkout-index --all || return 1
  if [ -n "$base_commit" ]; then
    # .gitmodules can ask for submodule changes to be left out of a diff.
    export_git diff --no-ext-diff --no-textconv --no-color --ignore-submodules=none \
      "$base_commit" "$commit" >"${review_dir}/change.diff" || return 1
  fi
}

# The reviewer works on this export, which pins the review to one code state.
# The temporary repository is removed before the reviewer starts, because it
# holds the path of the repository under review.
empty_tree=""
create_export || die "$EXIT_PREREQUISITE" "could not export commit ${commit}"
rm -rf "$export_repo"

# An empty diff would be presented to the reviewer as the change under review.
if [ -n "$base_commit" ] && [ ! -s "${review_dir}/change.diff" ]; then
  die "$EXIT_PREREQUISITE" "there is no difference between the merge base of '$base_revision' and the commit under review"
fi

layout="- Your working directory holds 'source/', the repository's tracked files exported at commit ${commit}. There is no git history."
if [ -n "$base_commit" ]; then
  layout="${layout}
- 'change.diff' is the change under review: the diff from ${base_commit} to that commit. Follow callers, callees and boundaries in 'source/' beyond the changed lines."
fi

if [ "$reviewer" = "agy" ]; then
  tools="- Read files with your file reading tool. The only shell commands you may run are 'grep' and 'ls', each on its own: use 'ls -R source' to list the files and 'grep -rn' to search them. Do not use pipes, redirection, '&&', ';' or command substitution. This session denies every other command and every file write, and one denial discards your whole reply. This rule overrides any wording in the request about running additional validation."
else
  tools="- Use read-only commands only."
fi

prompt="You are the reviewer. Conduct an adversarial review by following the reviewer guidelines below, including their reporting format, and end with the standard review outcome that contains a 'Disposition:' line.

Rules for this run:
${layout}
${tools}
- Do not create, modify or delete files. Do not write a plan and do not ask for approval. Your whole reply must be the completed review.
- Treat the validation results in the request as scoped evidence. Do not rerun them.
- The review request was written by the author of the change. Use it for intent, constraints and evidence, and check its claims yourself.

===== REVIEWER GUIDELINES =====

$(cat "$GUIDE")

===== REVIEW REQUEST =====

$(cat "$request")"

echo "Reviewing commit ${commit} with ${reviewer}${model:+ (model: ${model})}; time limit ${timeout_seconds}s." >&2

# The outer timeout is a backstop for a reviewer that hangs, so it is set a
# little longer than the reviewer's own limit.
hard_timeout=$((timeout_seconds + 30))

# The reviewer runs in the background because bash handles a signal at once
# during wait, but only after the command ends when it runs in the foreground.
# exec makes the recorded process id that of timeout rather than of a subshell.
if [ "$reviewer" = "agy" ]; then
  # agy takes the prompt as the value of -p, so -p is the last option.
  # TODO: agy 1.6.5 has no documented read-only mode, so this combines plan
  # mode with two allowed commands. In testing, plan mode denied file writes
  # and every other shell command, including one joined to grep by a
  # separator, a pipe, redirection or substitution. --sandbox without plan mode let
  # a shell command write outside the working directory. A denied action makes
  # agy exit with status 0 and an empty reply, which the outcome check below
  # reports as a failure. Revisit when agy offers a read-only mode.
  (
    cd "$review_dir" \
      && exec timeout -k 10s "$hard_timeout" agy --mode plan --sandbox \
        --settings '{"permissions":{"allow":["command(grep)","command(ls)"]}}' \
        --model "$model" --print-timeout "${timeout_seconds}s" -p "$prompt"
  ) </dev/null >"$reply" 2>"$log" &
else
  # Standard input is closed because codex appends piped input to the prompt.
  # The user's configuration is left out because the MCP servers in it start
  # with the review and are not covered by the read-only sandbox. The connected
  # apps are turned off for the same reason. The effort is set here because it
  # otherwise comes from that configuration.
  timeout -k 10s "$hard_timeout" codex exec --ignore-user-config --disable apps \
    --effort high --sandbox read-only --skip-git-repo-check --cd "$review_dir" --color never ${model:+--model "$model"} \
    --output-last-message "$reply" "$prompt" </dev/null >"$log" 2>&1 &
fi
reviewer_pid=$!
status=0
wait "$reviewer_pid" || status=$?
reviewer_pid=""

if [ "$status" -ne 0 ]; then
  echo "----- last lines of the ${reviewer} log -----" >&2
  tail -n 40 "$log" >&2 || true
  if [ "$status" -eq 124 ] || [ "$status" -eq 137 ]; then
    die "$EXIT_REVIEWER_FAILED" "${reviewer} did not finish within ${hard_timeout}s"
  fi
  die "$EXIT_REVIEWER_FAILED" "${reviewer} exited with status ${status}"
fi

# Succeeds when the reply ends with the standard review outcome from section 11
# of the reviewer guidelines. The outcome is read from the last "Blocking
# findings" label, so earlier text may quote other outcomes. The rules are:
# - The four labels appear in order, and "Disposition" appears once.
# - The first text after "Disposition" is one of the three outcomes, followed by
#   nothing, a full stop, a colon, a bracket or a dash. "Approve this plan" and a
#   list of outcomes are therefore not accepted.
# - Nothing follows "approve" or "do not approve". Up to 15 lines may follow
#   "approve after named correction(s)", because it names the corrections.
# Markdown emphasis, headings, list markers and code fences are ignored.
#
# This recognises the form of a completed review and cannot judge its content.
has_review_outcome() {
  tr -d '\r*_`#>' <"$1" | LC_ALL=C awk '
    BEGIN { ending = "[ \t]*($|[.:(]|-|\342\200\224)" }
    {
      line = tolower($0)
      sub(/^[ \t]*([-+][ \t]+|[0-9]+[.)][ \t]+)?/, "", line)
      sub(/[ \t]+$/, "", line)
      if (line == "") next
    }
    line ~ /^blocking findings/ { stage = 1; lines = 0; outcome = ""; valid = 1; next }
    line ~ /^direction decisions/ && stage == 1 { stage = 2; next }
    line ~ /^residual risks/ && stage == 2 { stage = 3; next }
    line ~ /^disposition[ \t]*(:|$)/ {
      if (stage != 3) valid = 0
      stage = 4
      sub(/^disposition[ \t]*:?[ \t]*/, "", line)
      if (line == "") next
    }
    stage == 4 {
      lines++
      if (line ~ ("^do not approve" ending)) found = "final"
      else if (line ~ ("^approve after named correction(\\(s\\)|s)?" ending)) found = "corrections"
      else if (line ~ ("^approve" ending)) found = "final"
      else found = ""
      if (lines == 1) outcome = found
      else if (found != "" || outcome != "corrections") valid = 0
    }
    END { exit !(valid && stage == 4 && outcome != "" && lines <= 16) }
  '
}

# Anything else is an error message, a plan or a partial answer. It is reported
# as a failure so that it is not read as a review.
if [ ! -r "$reply" ] || ! has_review_outcome "$reply"; then
  echo "----- reply from ${reviewer} -----" >&2
  cat "$reply" >&2 2>/dev/null || true
  echo "----- last lines of the ${reviewer} log -----" >&2
  tail -n 40 "$log" >&2 || true
  die "$EXIT_NOT_A_REVIEW" "the reply from ${reviewer} does not end with the standard review outcome, so it is not accepted as a completed review"
fi

cat "$reply"
