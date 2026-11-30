# make build   configure (first time only) and compile into build/$(MODE)/
# make run     build, then run with NP MPI ranks from this folder, so the
#              program reads and writes data/ and plots/ as relative paths
# make clean   delete build/
#
#   MODE=debug     (default) deal.II's debug library: every Assert is checked.
#                  Develop and test here — it is slow, and that is the point.
#   MODE=release   optimised, no checks: production runs on the cluster.
#   NP=4           MPI ranks for run;  ARGS="9" is passed to the program.
#
# make gdb       the program under gdb, one rank (deal.II pretty-printers loaded)
# make memcheck  the program under valgrind, one rank
#                Both want the default MODE=debug: release has no symbols.
# make shell     interactive shell in the container
# make image     build the container image from container/Containerfile (podman)
# make sif       turn the image into box.sif, the file the clusters run (apptainer)
#
# Every recipe runs inside the container through ./box, from the laptop
# (podman) or a cluster login node (apptainer + box.sif). Inside it already —
# `make shell`, a batch job — DEALII_BOX is set and they run directly.
#
# CMakeLists.txt is the real build description — add source files there.

MODE ?= debug
NP   ?= 1
ARGS ?=

ifeq ($(filter $(MODE),debug release),)
$(error MODE must be debug or release, not '$(MODE)')
endif

BUILD := build/$(MODE)
PROG  := $(BUILD)/fem
BUILD_TYPE := $(if $(filter release,$(MODE)),Release,Debug)

ifdef DEALII_BOX
BOX :=
else
BOX := ./box
endif

build: $(BUILD)/build.ninja
	$(BOX) cmake --build $(BUILD)

$(BUILD)/build.ninja:
	$(BOX) cmake -S . -B $(BUILD) -G Ninja \
	  -DCMAKE_BUILD_TYPE=$(BUILD_TYPE) \
	  -DCMAKE_CXX_COMPILER_LAUNCHER=ccache \
	  -DCMAKE_EXPORT_COMPILE_COMMANDS=ON

run: build
	$(BOX) mpirun -np $(NP) ./$(PROG) $(ARGS)

gdb: build
	$(BOX) gdb --args ./$(PROG) $(ARGS)

memcheck: build
	$(BOX) valgrind --error-exitcode=1 \
	  --suppressions=/usr/share/openmpi/openmpi-valgrind.supp ./$(PROG) $(ARGS)

shell:
	./box

image:
	./box --build-image

sif:
	./box --build-sif

clean:
	rm -rf build

.PHONY: build run gdb memcheck shell image sif clean
