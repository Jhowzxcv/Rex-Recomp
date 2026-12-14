# genrex - ReXGlue Recompiled Project
#
# The SDK package provides rexglue_project and the rexglue_setup_* functions.

cmake_minimum_required(VERSION 3.25)
project(genrex LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if (REXSDK_DIR)
  add_subdirectory("${REXSDK_DIR}" rexglue-sdk)
else ()
  find_package(rexglue 0.14.0 REQUIRED CONFIG)
endif ()
rexglue_project(genrex OUTPUT_DIR generated/default)

# Host sources. src/main.cpp stays on the executable.
set(GENREX_HOST_SOURCES src/genrex_crash_dump.cpp src/genrex_hooks.cpp src/genrex_input_script.cpp src/genrex_memtool.cpp)

# OBJECT and never STATIC, an archive drops the REX_EXPORT symbols.
add_library(genrex_common OBJECT ${GENREX_HOST_SOURCES})
rexglue_setup_host_library(genrex_common)

if (WIN32)
  add_executable(genrex WIN32 src/main.cpp)
else ()
  add_executable(genrex src/main.cpp)
endif ()

rexglue_setup_target(genrex)
target_link_libraries(genrex PRIVATE genrex_common)
