using HDF5, CairoMakie, Printf

# Convergence of the two numbers tutorial_03 stores in every solution_<n>.h5:
# the mean of u over Ω = (-1,1)² and the point value u(1/3, 1/3)

root = joinpath(@__DIR__, "..")
dir = joinpath(root, "data", "tutorial_03")

# Exact solution of -Δu = 1, u|∂Ω = 0: the 1D profile (1 - x²)/2, minus a
# harmonic correction (sine series in x) that makes it vanish at y = ±1.
# cosh(a y)/cosh(a) is written with exponentials so large m cannot overflow.
function u_exact(x, y; M=201)
    s = 0.0
    for m in 1:2:M
        a = m * π / 2
        ratio = exp(a * (abs(y) - 1)) * (1 + exp(-2a * abs(y))) / (1 + exp(-2a))
        s += 16 / (π^3 * m^3) * sin(a * (x + 1)) * ratio
    end
    return (1 - x^2) / 2 - s
end
# Its mean over Ω, integrating the series term by term
mean_exact(; M=2001) = 1 / 3 - sum(64 * tanh(m * π / 2) / (π^5 * m^5) for m in 1:2:M)

# Every level present in the folder, so a stale file from an older run counts too
matches = filter(!isnothing, match.(r"^solution_(\d+)\.h5$", readdir(dir)))
levels = sort([parse(Int, m[1]) for m in matches])

mean_h, point_h = Float64[], Float64[]
for n in levels
    h5open(joinpath(dir, "solution_$n.h5")) do f
        push!(mean_h, only(read(f, "mean_value")))
        push!(point_h, only(read(f, "point_value")))
    end
end
h = 2.0 .^ (1 .- levels)   # (-1,1) halved n times: cell size 2/2ⁿ

err_mean = abs.(mean_h .- mean_exact())
err_point = abs.(point_h .- u_exact(1 / 3, 1 / 3))
# Observed order between neighbouring levels: e ~ hᵖ  ⇒  p = log(e₁/e₂) / log(h₁/h₂)
rate(e) = [NaN; log.(e[1:end-1] ./ e[2:end]) ./ log.(h[1:end-1] ./ h[2:end])]

println(" n          h    mean error   rate   point error   rate")
for (i, n) in enumerate(levels)
    @printf("%2d  %9.3e  %12.3e  %5.2f  %12.3e  %5.2f\n",
        n, h[i], err_mean[i], rate(err_mean)[i], err_point[i], rate(err_point)[i])
end

fig = Figure(size=(600, 450))
ax = Axis(
    fig[1, 1]; xscale=log10, yscale=log10, xlabel=L"h", ylabel="error",
    title=L"-\Delta u = 1,\ u|_{\partial\Omega} = 0,\ Q_1,\ x_0 = (1/3,\,1/3)"
)
scatterlines!(ax, h, err_mean; color="#4477AA", marker=:circle,
    label=L"|\bar{u}_h - \bar{u}|")
scatterlines!(ax, h, err_point; color="#EE6677", marker=:rect,
    label=L"|u_h(x_0) - u(x_0)|")
# Below the data by a constant factor, so it shows the slope without hiding a curve
lines!(ax, h, 0.25 * err_mean[end] .* (h ./ h[end]) .^ 2; color=:black,
    linestyle=:dash, label=L"\mathcal{O}(h^2)")
axislegend(ax; position=:rb)
save(joinpath(@__DIR__, "tutorial_03_convergence.pdf"), fig)
