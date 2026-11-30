# dealii-toy

Author: Kamil Belán \
Last updated: 2026-10-05

## Running on the clusters

The same container runs on the laptop (Podman) and on the clusters
(Apptainer, from `box.sif`). `./box` picks whichever runtime exists, so
`./box <command>` and every `make` target work the same in both places.

| Cluster               | Scheduler | Job script     |
|-----------------------|-----------|----------------|
| IT4I Karolina/Barbora | Slurm     | `hpc/slurm.sh` |
| Chimera               | Slurm     | `hpc/slurm.sh` |
| Sněhurka              | Slurm     | `hpc/slurm.sh` |
| MetaCentrum           | PBS       | `hpc/pbs.sh`   |

### 1. Make the image file (laptop)

```
make image      # the Podman image, from container/Containerfile
make sif        # converts it to box.sif (~2.6 GB, ~40 min on the t480)
```

Redo both only after editing `container/Containerfile`. Apptainer must
be installed on the laptop (`programs.singularity` in the NixOS config).

### 2. Copy the project (laptop → cluster)

```
rsync -av --exclude build/ --exclude .cache/ ./ <cluster>:<path>/dealii-toy/
```

This sends `box.sif` too; rsync skips it when it has not changed. `build/` stays
behind on purpose, because the cluster compiles its own copy. A `git clone` works for
the code, but `box.sif` is not in git and has to be copied separately.

### 3. Check that the cluster can run it (first time only)

```
command -v apptainer || command -v singularity || module avail apptainer
./box true      # no output means the container runs
```

If Apptainer is only available as a module, load it in the login shell, and
in `hpc/slurm.sh` before the `./box` line.

### 4. Compile (on the cluster)

```
./box make build MODE=release
```

On IT4I, Chimera and Sněhurka compile on the login node. On MetaCentrum use a
frontend, or an interactive job (`qsub -I -l select=1:ncpus=4`) if
the frontend is busy.

### 5. Submit

Run these from the project folder. Options given on the command line override
the `#SBATCH` lines in the script, so one script serves all three Slurm clusters:

```
# IT4I: the project ID is required (see `it4ifree`)
sbatch -A OPEN-xx-xx -p qcpu --ntasks-per-node=128 hpc/slurm.sh [args]

# Chimera, Sněhurka: look up partitions and cores per node first
sinfo -o "%P %c %D"
sbatch -p <partition> --ntasks-per-node=<cores> hpc/slurm.sh [args]

# MetaCentrum: resources come from the #PBS lines in hpc/pbs.sh
qsub hpc/pbs.sh
qsub -v ARGS=9 hpc/pbs.sh            # with program arguments
```

If `sbatch` on Chimera or Sněhurka asks for an account, add `-A` there too.
`[args]` go to the program, e.g. `9` = nine global refinements in the starter.
Slurm writes its log to `data/slurm-<jobid>.out`. PBS writes `fem.o<jobid>`
in the submit folder.

A first test on a new cluster should be small:

```
sbatch -p <partition> --ntasks-per-node=4 -t 00:05:00 hpc/slurm.sh 6
```

### 6. Get the results back (laptop)

```
rsync -av <cluster>:<path>/dealii-toy/data/ data/
```

Open `data/solution_*.pvtu` in ParaView.

### How a job runs, and its limits

- **One node only.** The job script starts the container once, and the
  container's own `mpirun` (OpenMPI 4.1.6) launches all ranks. They communicate
  through shared memory, and the host's MPI plays no part, so this behaves the
  same on every cluster.
- **Several nodes are not set up yet.** For that, the host has to launch one
  container per rank, and the container's MPI must work with the host's
  launcher and network. The commented `srun --mpi=pmix …` route at the end of
  `hpc/slurm.sh` is untested. Check `srun --mpi=list` first, and compare its
  timings against a single-node run of the same problem.
- **One thread per rank.** The scripts set `DEAL_II_NUM_THREADS=1`, so the
  ranks fill the cores and deal.II's threads do not compete with them.
- **Generic SIMD.** The official image is built for 128-bit SIMD, so it runs on
  any x86-64 CPU, including the x220. Matrix-free codes give up speed on
  AVX-512 nodes. If that matters, a native deal.II build on the cluster
  (Spack or candi) needs no change to `src/` or `CMakeLists.txt`.
- **Paths outside the project.** Apptainer mounts your home and this
  project. For a scratch directory elsewhere, set `BOX_BIND=/path/to/scratch`
  before `./box` or in the job script.
