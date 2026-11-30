#!/bin/bash
# PBS batch job (MetaCentrum; any other PBS Pro / OpenPBS cluster).
#
#   qsub hpc/pbs.sh                          submit from the project folder
#   qsub -v ARGS=9 hpc/pbs.sh                with program arguments
#
# Before the first job on a cluster:
#   1. copy box.sif next to the project ('make sif' on the laptop, then rsync)
#   2. ./box make build MODE=release         compile on a frontend, or in an
#      interactive job (`qsub -I -l select=1:ncpus=4`) if it is busy
#
#PBS -N fem
#PBS -l select=1:ncpus=16:mem=32gb
#PBS -l walltime=01:00:00
#PBS -j oe

set -euo pipefail
cd "$PBS_O_WORKDIR"

# ntfy message on the hpc topic when the job ends (setup: hpc/notify.sh)
# shellcheck source=SCRIPTDIR/notify.sh
source hpc/notify.sh
notify_on_exit "${PBS_O_HOST%%.*}" "$PBS_JOBID" "$PBS_JOBNAME"

# One thread per rank: the ranks already fill every core.
export DEAL_II_NUM_THREADS=1

# One node: the container's own mpirun starts the ranks, which talk through
# shared memory. NCPUS is the ncpus= requested above.
# shellcheck disable=SC2086  # ARGS is a word list on purpose
./box mpirun -np "${NCPUS:-$(nproc)}" build/release/fem ${ARGS:-}
