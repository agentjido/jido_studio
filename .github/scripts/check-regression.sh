#!/usr/bin/env bash
set -euo pipefail

subjects=$(git log --no-merges --format=%s "$BASE..HEAD")
if [[ $BUG != true ]] && ! grep -Eiq '^fix(\([^)]+\))?!?:' <<<"$PR_TITLE
$subjects"; then
  exit 0
fi

# Select added test declarations, not unrelated failures in the same file.
selectors=$(git diff --unified=0 --diff-filter=AM "$BASE" HEAD -- 'test/*_test.exs' | awk '
  /^\+\+\+ b\// { file = substr($0, 7); next }
  /^@@ / { line = substr($3, 2) + 0; next }
  /^\+/ {
    if ($0 ~ /^\+[[:space:]]*test[ (]+"/) tests[file] = tests[file] ":" line
    line++
  }
  END { for (file in tests) print file tests[file] }
')
if [[ -z $selectors ]]; then
  echo 'A fix needs a new ExUnit regression test.' >&2
  exit 1
fi

# Use the base code and lockfile with the candidate's tests and test helpers.
checkout=$(mktemp -d "$RUNNER_TEMP/regression.XXXXXXXX")
git archive "$BASE" | tar -x -C "$checkout"
cp -R test/. "$checkout/test/"
cd "$checkout"
mix deps.get --check-locked
while IFS= read -r selector; do
  status=0
  mix test --seed 0 --exit-status 42 "$selector" || status=$?
  case $status in
    42) exit 0 ;; # ExUnit test failure, distinct from build and setup errors
    0) ;;
    *) exit "$status" ;;
  esac
done <<<"$selectors"
echo 'The new tests already pass on the base branch.' >&2
exit 1
