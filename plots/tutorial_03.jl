using HDF5, CairoMakie

file = get(ARGS, 1, "data/solution.h5")
nodes, u = h5open(file) do f
    @show keys(f)                      # check the dataset names on first run
    read(f, "nodes"), vec(read(f, "solution"))
end

# HDF5.jl reverses dimensions: Python's (N, 2) array arrives here as 2×N
x, y = nodes[1, :], nodes[2, :]

fig = Figure(size = (600, 520))
ax = Axis(
    fig[1, 1]; aspect = DataAspect(), xlabel = L"x", ylabel = L"y",
    title = L"-\Delta u = 1,\ u|_{\partial\Omega} = 0"
)
tc = tricontourf!(ax, x, y, u; levels = 20)
Colorbar(fig[1, 2], tc; label = L"u")
save("plots/step3_solution.png", fig)
