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
set(GENREX_HOST_SOURCES src/genrex_crash_dump.cpp src/genrex_events.cpp src/genrex_hooks.cpp src/genrex_input_script.cpp src/genrex_memtool.cpp src/genrex_menu_replies.cpp src/genrex_overlay.cpp)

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

# Tela de configurações antes do jogo (D-018): Win32 + Direct3D 11 + Dear ImGui do SDK.
if(WIN32)
  set(GENREX_IMGUI_DIR ${CMAKE_CURRENT_SOURCE_DIR}/third_party/rexglue-sdk/thirdparty/imgui)
  add_executable(rexrecomp_launcher WIN32
    launcher/rexrecomp_launcher.cpp
    ${GENREX_IMGUI_DIR}/imgui.cpp ${GENREX_IMGUI_DIR}/imgui_draw.cpp
    ${GENREX_IMGUI_DIR}/imgui_tables.cpp ${GENREX_IMGUI_DIR}/imgui_widgets.cpp
    ${GENREX_IMGUI_DIR}/backends/imgui_impl_win32.cpp ${GENREX_IMGUI_DIR}/backends/imgui_impl_dx11.cpp)
  target_include_directories(rexrecomp_launcher PRIVATE ${GENREX_IMGUI_DIR} ${GENREX_IMGUI_DIR}/backends launcher)
  target_compile_features(rexrecomp_launcher PRIVATE cxx_std_23)
  target_link_libraries(rexrecomp_launcher PRIVATE d3d11 dxgi dwmapi shell32)
  set_target_properties(rexrecomp_launcher PROPERTIES OUTPUT_NAME "Rex-Recomp")
endif()
