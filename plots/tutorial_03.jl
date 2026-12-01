using HDF5, CairoMakie

# Paths relative to the project root, so the script runs from any folder.
# Without an argument, plot the finest level in data/tutorial_03/
root = joinpath(@__DIR__, "..")
dir = joinpath(root, "data", "tutorial_03")
matches = filter(!isnothing, match.(r"^solution_(\d+)\.h5$", readdir(dir)))
finest = maximum(parse(Int, m[1]) for m in matches)
file = get(ARGS, 1, joinpath(dir, "solution_$finest.h5"))
nodes, cells, u = h5open(file) do f
    read(f, "nodes"), read(f, "cells"), vec(read(f, "solution"))
end

# HDF5.jl reverses dimensions: deal.II's (N, 2) nodes arrive here as 2×N
# and its (M, 4) cells as 4×M, with 0-based corners in counterclockwise order
x, y = nodes[1, :], nodes[2, :]
c = Int.(cells) .+ 1
tris = hcat(c[[1, 2, 3], :], c[[1, 3, 4], :])   # each quad → two triangles

fig = Figure(size=(600, 520))
ax = Axis(
    fig[1, 1]; aspect=DataAspect(), xlabel=L"x", ylabel=L"y",
    title=L"-\Delta u = 1,\ u|_{\partial\Omega} = 0"
)
tc = tricontourf!(ax, x, y, u; triangulation=tris, levels=20)
Colorbar(fig[1, 2], tc; label=L"u")
save(joinpath(@__DIR__, "tutorial_03_" * splitext(basename(file))[1] * ".png"), fig)
