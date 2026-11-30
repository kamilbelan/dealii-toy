# Sourced by slurm.sh, chimera.sh and pbs.sh: one ntfy message on the `hpc` topic when
# the job ends, whatever the outcome (done, failed, killed at walltime or by
# scancel/qdel).
#
# Needs, once per cluster:
#   - ntfy-send:  scp ~/nixos-config/home/shell/ntfy-send.sh <cluster>:.local/bin/ntfy-send
#   - the write-only hpc token, either `export NTFY_TOKEN=…` in the shell rc
#     or the bare token in ~/.config/ntfy/token (chmod 600). PBS jobs do not
#     inherit the submit shell's environment, so the file is the safer choice.
# Missing either, or a compute node without internet access, only skips the
# message; the job's own result is untouched.

# notify_on_exit WHERE JOBID JOBNAME
notify_on_exit() {
  _ntfy_where=$1 _ntfy_id=$2 _ntfy_name=$3
  trap '_ntfy_send $?' EXIT
  # Walltime and scancel/qdel send TERM; without a trap bash dies on it and
  # the EXIT trap never runs.
  trap 'exit 143' TERM
}

_ntfy_send() {
  local rc=$1 send state prio tags t=$SECONDS
  send=$(command -v ntfy-send || echo "$HOME/.local/bin/ntfy-send")
  [ -x "$send" ] || return 0
  if [ -z "${NTFY_TOKEN:-}" ] && [ -r "$HOME/.config/ntfy/token" ]; then
    NTFY_TOKEN=$(<"$HOME/.config/ntfy/token")
    export NTFY_TOKEN
  fi
  case $rc in
    0)   state="done"              prio=3 tags=white_check_mark ;;
    143) state=killed              prio=4 tags=hourglass ;;
    *)   state="failed (exit $rc)" prio=4 tags=x ;;
  esac
  NTFY_TOPIC=hpc "$send" -T "$_ntfy_name $state" -p "$prio" -a "$tags" \
    "$_ntfy_where job $_ntfy_id after $((t / 3600))h$(printf %02d $((t % 3600 / 60)))m" ||
    true
}
