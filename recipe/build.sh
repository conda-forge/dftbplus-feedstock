#!/usr/bin/env bash
set -ex

if [ "${mpi}" == "nompi" ]; then
  MPI=OFF
  ARPACK=ON
  PLUMED=ON
  ELSI=OFF
else
  MPI=ON
  ARPACK=OFF
  if [[ "${target_platform}" == "osx-arm64" ]]; then
    PLUMED=OFF
    ELSI=OFF
  else
    PLUMED=ON
    ELSI=ON
  fi
fi

# Workaround for OpenMPI incompatibility. Exclude dependencies which require
# openMPI 4.x
MBD=ON
# if [ "${mpi}" == "openmpi" ]; then
  ELSI=OFF
  MBD=OFF
# fi

cmake_options=(
   ${CMAKE_ARGS}
   "-DWITH_MPI=${MPI}"
   "-DWITH_ARPACK=${ARPACK}"
   "-DWITH_PLUMED=${PLUMED}"
   "-DWITH_ELSI=${ELSI}"
   "-DLAPACK_LIBRARY='lapack;blas'"
   "-DSCALAPACK_LIBRARY='scalapack'"
   "-DHYBRID_CONFIG_METHODS='Find;PkgConf'"
   "-DBUILD_SHARED_LIBS=ON"
   "-DWITH_PYTHON=OFF"
   "-DWITH_API=ON"
   "-DWITH_SOCKETS=ON"
   "-DWITH_OMP=ON"
   "-DWITH_TRANSPORT=ON"
   "-DWITH_TBLITE=ON"
   "-DWITH_SDFTD3=ON"
   "-DWITH_MBD=${MBD}"
   "-DWITH_CHIMES=ON"
)

# Release information shown in the DFTB+ output header
echo -n "release ${PKG_VERSION} (conda build ${MPI_PREFIX} ${PKG_BUILDNUM})" > RELEASE

mkdir -p _build
pushd _build

FFLAGS="-fno-backtrace" cmake "${cmake_options[@]}" -GNinja ..
ninja all install

popd

if [[ "${CONDA_BUILD_CROSS_COMPILATION:-0}" == "1" ]]; then
  exit 0
fi

#
# Very quick test (< 10s) to check build sanity (checking most important components)
#

if [ "${mpi}" == "nompi" ]; then
  ctest_variant_regexps=(
    'timedep/N2_onsite$'               # WITH_ARPACK
    'md/H3-plumed$'                    # WITH_PLUMED
  )
else
  if [[ "${target_platform}" != "osx-arm64" ]]; then
    ctest_variant_regexps=(
      'md/H3-plumed$'                    # WITH_PLUMED
      'helical/C6H6_stack_ELPA$'         # WITH_ELSI
    )
  fi
  if [ "${mpi}" = "openmpi" ]; then
    export OMPI_MCA_plm=isolated
    export OMPI_MCA_btl_vader_single_copy_mechanism=none
    export OMPI_MCA_rmaps_base_oversubscribe=yes
  fi
fi

ctest_regexps=(
  'non-scc/Si_2$'
  'transport/CH4$'                     # WITH_TRANSPORT
  'xtb/gfn1_h2$'                       # WITH_TBLITE
  'dispersion/2H2O_dftd3_zero$'        # WITH_SDFTD3
  'dispersion/2C6H6_TS$'               # WITH_MBD
  'chimes/CNOH$'                       # WITH_CHIMES
  ${ctest_variant_regexps[@]}
)

pushd _build
for ctest_regexp in ${ctest_regexps[@]}; do
  ctest -R "${ctest_regexp}"
done
popd

# Show header for one case to check whether release number is created properly
pushd _build
ctest -R 'non-scc/GaAs_2$'
head -20 test/app/dftb+/non-scc/GaAs_2/output
popd
