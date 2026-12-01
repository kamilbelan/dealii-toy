#include <deal.II/base/function.h>
#include <deal.II/base/hdf5.h>
#include <deal.II/base/mpi.h>
#include <deal.II/base/quadrature_lib.h>

#include <deal.II/dofs/dof_handler.h>
#include <deal.II/dofs/dof_tools.h>

#include <deal.II/fe/fe_q.h>
#include <deal.II/fe/fe_values.h>

#include <deal.II/grid/grid_generator.h>
#include <deal.II/grid/tria.h>

#include <deal.II/lac/dynamic_sparsity_pattern.h>
#include <deal.II/lac/full_matrix.h>
#include <deal.II/lac/precondition.h>
#include <deal.II/lac/solver_cg.h>
#include <deal.II/lac/solver_control.h>
#include <deal.II/lac/sparse_matrix.h>
#include <deal.II/lac/sparsity_pattern.h>
#include <deal.II/lac/vector.h>

#include <deal.II/numerics/data_out.h>
#include <deal.II/numerics/matrix_tools.h>
#include <deal.II/numerics/vector_tools.h>
#include <deal.II/numerics/vector_tools_boundary.h>

#include <iostream>

using namespace dealii;

class Step3
{
public:
  Step3(const unsigned int n_refinment_steps);
  void
  run();

private:
  void
  make_grid();
  void
  setup_system();
  void
  assemble_system();
  void
  solve();
  void
                       output_results(const unsigned int refinement);
  Triangulation<2>     triangulation;
  const FE_Q<2>        fe;
  DoFHandler<2>        dof_handler;
  SparsityPattern      sparsity_pattern;
  SparseMatrix<double> system_matrix;
  Vector<double>       solution;
  Vector<double>       system_rhs;
  unsigned int         n_refinment_steps;
  // One entry per refinement level, all listed in
  // data/tutorial_03/solutions.xdmf
  std::vector<XDMFEntry> xdmf_entries;
};

Step3::Step3(const unsigned int n_refinment_steps)
  : fe(/*polynomial degree = */ 1)
  , dof_handler(triangulation)
  , n_refinment_steps(n_refinment_steps)
{}

void
Step3::make_grid()
{
  GridGenerator::hyper_cube(triangulation, -1, 1);
}

void
Step3::setup_system()
{
  dof_handler.distribute_dofs(fe);
  std::cout << "Number of degrees of freedom: " << dof_handler.n_dofs()
            << std::endl;
  DynamicSparsityPattern dsp(dof_handler.n_dofs());
  DoFTools::make_sparsity_pattern(dof_handler, dsp);
  sparsity_pattern.copy_from(dsp);
  system_matrix.reinit(sparsity_pattern);
  solution.reinit(dof_handler.n_dofs());
  system_rhs.reinit(dof_handler.n_dofs());
}

void
Step3::assemble_system()
{
  const QGauss<2> quadrature_formula(fe.degree + 1);
  FEValues<2> fe_values(fe,
                        quadrature_formula,
                        update_values | update_gradients | update_JxW_values);

  const unsigned int dofs_per_cell = fe.n_dofs_per_cell();

  FullMatrix<double> cell_matrix(dofs_per_cell, dofs_per_cell);
  Vector<double>     cell_rhs(dofs_per_cell);

  std::vector<types::global_dof_index> local_dof_indices(dofs_per_cell);

  for (const auto &cell : dof_handler.active_cell_iterators())
    {
      fe_values.reinit(cell);

      cell_matrix = 0;
      cell_rhs    = 0;

      for (const unsigned int q_index : fe_values.quadrature_point_indices())
        {
          for (const unsigned int i : fe_values.dof_indices())
            {
              for (const unsigned int j : fe_values.dof_indices())
                {
                  cell_matrix(i, j) +=
                    (fe_values.shape_grad(i, q_index) * // grad phi_i(x_q)
                     fe_values.shape_grad(j, q_index) * // grad phi_j(x_q)
                     fe_values.JxW(q_index));           // dx, measure
                }
            }

          for (const unsigned int i : fe_values.dof_indices())
            {
              cell_rhs(i) += (fe_values.shape_value(i, q_index) * 1. *
                              fe_values.JxW(q_index));
            }
        }

      cell->get_dof_indices(local_dof_indices);

      for (const unsigned int i : fe_values.dof_indices())
        {
          for (const unsigned int j : fe_values.dof_indices())
            {
              system_matrix.add(local_dof_indices[i],
                                local_dof_indices[j],
                                cell_matrix(i, j));
            }
        }

      for (const unsigned int i : fe_values.dof_indices())
        {
          system_rhs(local_dof_indices[i]) += cell_rhs(i);
        }
    }

  std::map<types::global_dof_index, double> boundary_values;
  VectorTools::interpolate_boundary_values(dof_handler,
                                           types::boundary_id(0),
                                           Functions::ZeroFunction<2>(),
                                           boundary_values);

  MatrixTools::apply_boundary_values(boundary_values,
                                     system_matrix,
                                     solution,
                                     system_rhs);
}

void
Step3::solve()
{
  SolverControl            solver_control(10000, 1e-6 * system_rhs.l2_norm());
  SolverCG<Vector<double>> solver(solver_control);
  solver.solve(system_matrix, solution, system_rhs, PreconditionIdentity());

  std::cout << solver_control.last_step()
            << " CG iterations needed to obtain convergence." << std::endl;
}

void
Step3::output_results(const unsigned int refinement)
{
  DataOut<2> data_out;
  data_out.attach_dof_handler(dof_handler);
  data_out.add_data_vector(solution, "solution");
  data_out.build_patches();

  // Each level's arrays go into their own .h5; solutions.xdmf describes all
  // of them for ParaView, with the level as "time", so the time slider steps
  // through the refinements. It refers to each .h5 by name only, relative to
  // its own folder.
  const std::string output_dir  = "data/tutorial_03/";
  const std::string basename    = "solution_" + std::to_string(refinement);
  const std::string filename_h5 = output_dir + basename + ".h5";

  DataOutBase::DataOutFilterFlags flags(true, true);
  DataOutBase::DataOutFilter      data_filter(flags);
  data_out.write_filtered_data(data_filter);
  data_out.write_hdf5_parallel(data_filter, filename_h5, MPI_COMM_WORLD);

  xdmf_entries.push_back(data_out.create_xdmf_entry(data_filter,
                                                    basename + ".h5",
                                                    /*time = */ refinement,
                                                    MPI_COMM_WORLD));
  // Rewritten after every level, so a run that stops early still leaves a
  // file listing the levels that finished
  data_out.write_xdmf_file(xdmf_entries,
                           output_dir + "solutions.xdmf",
                           MPI_COMM_WORLD);

  HDF5::File     data_file(filename_h5,
                           HDF5::File::FileAccessMode::open,
                           MPI_COMM_WORLD);
  Vector<double> point_value(1);
  point_value[0] =
    VectorTools::point_value(dof_handler, solution, Point<2>(1. / 3, 1. / 3));
  data_file.write_dataset("point_value", point_value);
  Vector<double> mean_value(1);
  mean_value[0] = VectorTools::compute_mean_value(dof_handler,
                                                  QGauss<2>(fe.degree + 1),
                                                  solution,
                                                  0);
  data_file.write_dataset("mean_value", mean_value);
}

void
Step3::run()
{
  make_grid();

  for (unsigned int refinement = 1; refinement <= n_refinment_steps;
       ++refinement)
    {
      triangulation.refine_global(1);
      std::cout << "Refinement " << refinement << ": "
                << triangulation.n_active_cells() << " active cells"
                << std::endl;
      setup_system();
      assemble_system();
      solve();
      output_results(refinement);
    }
}

int
main(int argc, char *argv[])
{
  Utilities::MPI::MPI_InitFinalize mpi_initializations(argc, argv, 1);
  // checks if argc > 1, ie if there are any arguments given
  // if there are, convert argv[1] to int and pass to n_refinments; 5 is the
  // default number
  const unsigned int n_refinments =
    (argc > 1) ? Utilities::string_to_int(argv[1]) : 5;
  Step3 poisson_problem(n_refinments);
  poisson_problem.run();
  return 0;
}
