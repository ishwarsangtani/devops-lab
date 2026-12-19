#!/usr/bin/env bash
# CKA practice lab driver. Run on controlplane as root (sudo -i).
#   lab list              all questions
#   lab setup <n>         build the scenario and print the task
#   lab task  <n>         print the task again
#   lab solution <n>      show the step-by-step solution
#   lab setup all         set up every question except 11 (CNI) and 14 (breaks the cluster)
#   lab check <n>         grade your answer
#   lab reset <n>         remove the scenario so the cluster is clean again
set -uo pipefail
LAB_HOME="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=lib.sh
source "$LAB_HOME/lib.sh"

usage() { sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

cmd="${1:-}"; n="${2:-}"

if [[ "$cmd" == list ]]; then
  for f in "$LAB_HOME"/scenarios/q[0-9][0-9].sh; do
    num="$(basename "$f" .sh)"; num="${num#q}"
    printf '  %s  %s\n' "$num" "$(sed -n 's/^TITLE="\(.*\)"$/\1/p' "$f")"
  done
  echo; echo "Start with 11 (CNI): until then the nodes are NotReady."
  exit 0
fi

if [[ "$cmd" == setup && "$n" == all ]]; then
  [[ $EUID -eq 0 ]] || die "Run as root: sudo -i"
  rc=0
  for i in 1 2 3 4 5 6 7 8 9 10 12 13 15 16 17; do
    log="/tmp/lab-setup-$i.log"
    if "$0" setup "$i" >"$log" 2>&1 </dev/null; then ok "Question $i is set up"; else bad "Question $i (see $log)"; rc=1; fi
  done
  exit "$rc"
fi

case "$cmd" in setup|task|solution|check|reset) ;; *) usage ;; esac
[[ "$n" =~ ^[0-9]+$ ]] || usage
q="$(printf '%02d' "$((10#$n))")"
[[ -f "$LAB_HOME/scenarios/q$q.sh" ]] || die "No question $n. Try: lab list"
[[ $EUID -eq 0 ]] || die "Run as root: sudo -i"

# shellcheck source=/dev/null
source "$LAB_HOME/scenarios/q$q.sh"
printf '\033[1m== Question %s: %s ==\033[0m\n' "$((10#$q))" "$TITLE"

case "$cmd" in
  setup)
    # Not "( ... ) || die": bash ignores set -e inside a subshell that is on the left of ||.
    ( set -e; "setup_q$q" ); rc=$?
    [[ $rc -eq 0 ]] || die "setup failed (see the messages above); fix the cause and run it again"
    echo; "task_q$q"
    echo; info "When done: lab check $((10#$q))" ;;
  task)  "task_q$q" ;;
  solution)
    awk -v h="### Question $((10#$q)) " 'index($0,h)==1{f=1} f&&/^---$/{exit} f' "$LAB_HOME/README.md" \
      | sed -e 's/<details><summary>//' -e 's#</summary>#:#' -e '/^<\/details>$/d' ;;
  check)
    "check_q$q"
    echo; printf 'Result: %d passed, %d failed\n' "$PASS" "$FAIL"
    [[ $FAIL -eq 0 ]] ;;
  reset)
    ( set -e; "reset_q$q" ); rc=$?
    [[ $rc -eq 0 ]] || die "reset failed"
    info "Question $((10#$q)) reset." ;;
esac
