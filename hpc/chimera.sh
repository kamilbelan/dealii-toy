#!/bin/bash
# Slurm batch job for Chimera with the cluster's own deal.II 9.7.1 (Spack
# modules), not the container: tuned for the node's CPU and the cluster's
# OpenMPI, so it can also span several nodes. `hpc/slurm.sh` + box.sif stays
# the fallback if the module (marked Experimental) breaks.
#
#   sbatch hpc/chimera.sh [args]                     ffa-short (default), ≤ 2 h
#   sbatch -p ffa -t 08:00:00 hpc/chimera.sh [args]  ≤ 12 h; ffa-long ≤ 7 days
#   sbatch -C avx512 hpc/chimera.sh [args]           AVX-512 nodes only
#
# --prefer below asks for an AVX-512 node but takes any free node rather than
# wait. The job picks the matching deal.II build on the node it lands on, and
# compiles into build/chimera-<arch>/ there: the AVX-512 build's tools crash
# with "Illegal instruction" on the login node, so it cannot be compiled
# beforehand. Later jobs on the same kind of node only relink what changed.
#
#SBATCH --job-name=fem
#SBATCH --nodes=1
#SBATCH --ntasks-per-node=16
#SBATCH --time=01:00:00
#SBATCH --prefer=avx512
#SBATCH --output=data/slurm-%j.out

set -euo pipefail
cd "$SLURM_SUBMIT_DIR"

# ntfy message on the hpc topic when the job ends (setup: hpc/notify.sh)
# shellcheck source=SCRIPTDIR/notify.sh
source hpc/notify.sh
notify_on_exit chimera "$SLURM_JOB_ID" "$SLURM_JOB_NAME"

# The cascadelake build is -march=cascadelake with 512-bit SIMD: it needs
# AVX-512 with VNNI (the EPYC 9xxx nodes). The avx512_old nodes (Skylake,
# no VNNI) and everything else get the generic x86-64 build.
if grep -qw avx512_vnni /proc/cpuinfo; then arch=cascadelake; else arch=x86_64; fi
set +u   # Lmod's scripts read unset variables
module purge
module load math/subtree "Arch/linux-rocky9-$arch" dealii/9.7.1
set -u
echo "node $(hostname -s), deal.II build: $arch"

build=build/chimera-$arch
mpilib=$(dirname "$(command -v mpicxx)")/../lib

# Two jobs starting together must not configure or compile the same folder.
mkdir -p build
exec 9>"$build.lock"
flock 9
if [ ! -f "$build/build.ninja" ]; then
  # deal.II's config names Spack's compiler wrapper, which refuses to run
  # outside Spack: use the gcc 11.5 behind it. Its link line also carries a
  # bare -lopen-pal that the wrapper would have resolved, hence OpenMPI's
  # lib dir for the linker and as a runtime path.
  cmake -S . -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_CXX_COMPILER=g++ \
    "-DCMAKE_EXE_LINKER_FLAGS=-L$mpilib -Wl,-rpath,$mpilib"
fi
cmake --build "$build" -j "$SLURM_NTASKS"
flock -u 9

# deal.II links both Spack's OpenBLAS and the system FlexiBLAS, whose default
# backend (a second OpenBLAS) segfaults at exit, after the results are
# written. Point FlexiBLAS at the OpenBLAS already loaded.
FLEXIBLAS=$(ldd "$build/fem" | awk '/libopenblas\.so/ { print $3; exit }')
export FLEXIBLAS

# One thread per rank: the ranks already fill every core.
export DEAL_II_NUM_THREADS=1

mpirun -np "$SLURM_NTASKS" -x FLEXIBLAS -x DEAL_II_NUM_THREADS \
  "$build/fem" "$@"
