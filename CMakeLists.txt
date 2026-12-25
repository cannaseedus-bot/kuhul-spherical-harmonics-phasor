cmake_minimum_required(VERSION 3.20)
project(SHWaveLattice)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Source files
set(SOURCES
    src/main.cpp
    src/runtime.cpp
    src/optical_processor.cpp
    src/sh_kernel.cpp
    src/geodesic.cpp
    src/projection.cpp
    src/collapse.cpp
    src/buffer_manager.cpp
    src/wave_vm.cpp
    src/attractor_trainer.cpp
    src/svg_compiler.cpp
    src/gpu_parity_validator.cpp
    src/gpu_opcode_dispatcher.cpp
)

# Executable
add_executable(optical_processor ${SOURCES})

# Include directories
target_include_directories(optical_processor PRIVATE ${PROJECT_SOURCE_DIR}/src)

# DirectX libraries
target_link_libraries(optical_processor
    d3d11.lib
    dxgi.lib
    d3dcompiler.lib
)

# Set working directory for debugging
set_property(TARGET optical_processor PROPERTY VS_DEBUGGER_WORKING_DIRECTORY ${PROJECT_SOURCE_DIR})

# Shader compilation target (optional, for in-editor shader builds)
file(GLOB SHADERS "gpu/*.hlsl")
source_group("Shaders" FILES ${SHADERS})

# Add shaders to project (for IDE display)
add_custom_target(Shaders SOURCES ${SHADERS})

# Headless GPU parity test — no Runtime/window, creates its own D3D11 device
add_executable(gpu_parity_simple
    src/gpu_parity_simple.cpp
    src/gpu_opcode_dispatcher.cpp
    src/wave_vm.cpp
)
target_include_directories(gpu_parity_simple PRIVATE ${PROJECT_SOURCE_DIR}/src)
target_link_libraries(gpu_parity_simple d3d11.lib dxgi.lib d3dcompiler.lib)
