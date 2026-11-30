#!/bin/bash
# Slurm batch job: IT4I (Karolina/Barbora), Chimera, Sněhurka.
#
# Submit from the project folder; what differs per cluster goes on the
# command line (it overrides the #SBATCH lines below):
#   IT4I      sbatch -A OPEN-xx-xx -p qcpu --ntasks-per-node=128 hpc/slurm.sh [args]
#   Chimera   sbatch -p <partition> --ntasks-per-node=<cores> hpc/slurm.sh [args]
#             (fallback: hpc/chimera.sh uses Chimera's own deal.II instead)
#   Sněhurka  sbatch -p <partition> --ntasks-per-node=<cores> hpc/slurm.sh [args]
# `sinfo -o "%P %c %D"` lists partitions, cores per node and node count;
# IT4I requires the project ID (`it4ifree`). If sbatch on Chimera or
# Sněhurka asks for an account, add -A there too.
#
# Before the first job on a cluster:
#   1. copy box.sif next to the project ('make sif' on the laptop, then rsync)
#   2. ./box make build MODE=release         compile on the login node
#
#SBATCH --job-name=fem
#SBATCH --nodes=1
#SBATCH --ntasks-per-node=16
#SBATCH --time=01:00:00
#SBATCH --output=data/slurm-%j.out

set -euo pipefail
cd "$SLURM_SUBMIT_DIR"

# ntfy message on the hpc topic when the job ends (setup: hpc/notify.sh)
# shellcheck source=SCRIPTDIR/notify.sh
source hpc/notify.sh
notify_on_exit "${SLURM_CLUSTER_NAME:-slurm}" "$SLURM_JOB_ID" "$SLURM_JOB_NAME"

# One thread per rank: the ranks already fill every core.
export DEAL_II_NUM_THREADS=1

# One node: the container's own mpirun starts the ranks, which talk through
# shared memory. Nothing from the host's MPI is involved, so this works the
# same on every cluster.
./box mpirun -np "$SLURM_NTASKS" build/release/fem "$@"

# Several nodes need the host to start the ranks, one container each, and
# the container's MPI (Ubuntu's OpenMPI 4.1) must cooperate with the host's
# launcher and network. Unverified per cluster; try it on a small job first:
#   srun --mpi=list                       # is pmix offered?
#   srun --mpi=pmix apptainer exec --bind "$PWD" box.sif build/release/fem "$@"
# and check the timings against a single-node run of the same problem.
