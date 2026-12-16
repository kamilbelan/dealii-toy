# AGENTS.md

A deal.II learning playground: self-contained tutorial programs in `src/`, one built at a time. There is no host toolchain — compiler, deal.II, gdb, clang-format and clangd all live in a container, and every build command goes through `./box` (or the Makefile, which wraps it).

## Building and running

- **Agents may build (`make build`, any `MODE`) to check that code compiles, but never run a program without the user's explicit confirmation**: no `make run`, `make gdb`, `make memcheck`, `mpirun`, or `build/*/fem`, not even "just to check". Ask first, every time.
- `make run NP=4 ARGS="9"` — build and run with 4 MPI ranks; `ARGS` is passed to the program (e.g. refinement count). Run from the repo root: programs read/write `data/` and `out/` as relative paths.
- `MODE=debug` (default) links deal.II's debug library, which checks every Assert — that is the verification step, there is no test suite. `MODE=release` is for timing/production runs.
- `make gdb` / `make memcheck` — single rank, and they need `MODE=debug` (release has no symbols).
- Build trees are `build/debug/` and `build/release/`; ccache (persisted in `.cache/home`) makes rebuilds cheap, so `make clean` is safe.
- The active source is chosen only by the `add_executable(fem src/tutorial_NN.cc)` line in `CMakeLists.txt` — edit that line to switch tutorials.
- Formatting uses deal.II's own style (`.clang-format`); clang-format exists only in the container: `./box clang-format -i src/tutorial_NN.cc`.

## Container

- `./box <cmd>` runs a command in the container: podman on the laptop, apptainer/singularity + `box.sif` on the clusters (`BOX_RUNTIME` overrides). `make shell` opens an interactive shell. Inside the container `DEALII_BOX` is set and `./box` runs commands directly.
- Rebuild the image only after editing `container/Containerfile`: `make image`, then `make sif` (~2.6 GB, ~40 min). `make image` also deletes `.cache/include`, the host-side copy of deal.II's headers used by `bin/clangd`.

## Editor / clangd

- clangd must be `bin/clangd`, which `.envrc` (direnv) puts first on PATH: it runs clangd inside the container and path-maps deal.II's headers to `.cache/include`. A host clangd cannot resolve deal.II.
- The compile database is `build/debug/compile_commands.json` (symlinked at the root; `.clangd` points there) — build debug first, or clangd has nothing to index.

## Layout

- `src/` — one file per tutorial, each with its own `main`.
- `plots/` — a separate Julia project (CairoMakie, HDF5, CSV) that post-processes `data/` output; run as `julia --project=plots plots/tutorial_03.jl` (scripts resolve paths from `@__DIR__`, so cwd does not matter).
- `data/`, `out/` — program output. `code-gallery/` is a gitignored clone of github.com/dealii/code-gallery kept for reference only: not built, and it has its own git history — never commit anything there.
- `hpc/` — batch job scripts; see `HOWTOUSE.md`.

## Clusters

`HOWTOUSE.md` is the full runbook. The sharp points:

- `box.sif` is not in git: `make sif` on the laptop, rsync the project (excluding `build/` and `.cache/`), `./box make build MODE=release` on the login node, then submit `hpc/slurm.sh` / `hpc/pbs.sh` from the project folder.
- Jobs are single-node by design: the container's own `mpirun` starts the ranks and the host's MPI plays no part. Multi-node is not set up (the `srun --mpi=pmix` route at the end of `hpc/slurm.sh` is untested).
- Job scripts set `DEAL_II_NUM_THREADS=1` (ranks fill the cores) — keep that.
- `hpc/chimera.sh` is the exception: it uses Chimera's own deal.II module instead of the container, detects the node's CPU and compiles into `build/chimera-<arch>/` on the node — the AVX-512 build crashes on the login node, so it cannot be compiled ahead of the job.

## Version control

- The repo is jj colocated with git (`.jj/`): use `jj` for status/commits. Git commands still work, but the working copy is its own commit and `git status` showing `(no branch)` is normal here.
