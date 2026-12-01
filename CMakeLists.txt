cmake_minimum_required(VERSION 3.13.4)

# Must come before project(): deal.II seeds the compiler and flags it was
# built with, and project() would otherwise pick its own.
find_package(deal.II 9.7.0 REQUIRED
  HINTS ${deal.II_DIR} ${DEAL_II_DIR} $ENV{DEAL_II_DIR})
deal_ii_initialize_cached_variables()

# The starter needs the parallel stack; fail at configure time, not with a
# wall of template errors at compile time.
if(NOT DEAL_II_WITH_MPI OR NOT DEAL_II_WITH_P4EST OR
   NOT (DEAL_II_WITH_PETSC OR DEAL_II_WITH_TRILINOS))
  message(FATAL_ERROR "deal.II needs MPI, p4est and PETSc or Trilinos")
endif()

project(fem LANGUAGES CXX)

# add_executable(${PROJECT_NAME} src/main.cc)
add_executable(${PROJECT_NAME} src/tutorial_03.cc)
# Include dirs, flags and the debug or release deal.II library, chosen by
# CMAKE_BUILD_TYPE (the Makefile's MODE).
deal_ii_setup_target(${PROJECT_NAME})
