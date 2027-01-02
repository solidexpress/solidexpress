# sxkernel: pure C++ modeling kernel. No Godot dependencies — headless testable.

# GLOB with CONFIGURE_DEPENDS so parallel agents can add sources without
# editing this file (merge-conflict avoidance is worth the non-idiomatic glob).
file(GLOB SXKERNEL_SOURCES CONFIGURE_DEPENDS src/*.cpp src/features/*.cpp)

if(SX_WASM_SLIM)
    # Core B-Rep + parameters + tessellation + 3MF (miniz). No DE/HLR/simcore.
    add_library(sxkernel_core STATIC ${SXKERNEL_SOURCES} wasm/sx_customizer_wasm.cpp)
    target_compile_definitions(sxkernel_core PUBLIC SX_WASM_SLIM=1)
    target_include_directories(sxkernel_core PUBLIC include ${CMAKE_CURRENT_SOURCE_DIR}/src
                               ${CMAKE_SOURCE_DIR}/thirdparty)
    target_include_directories(sxkernel_core SYSTEM PUBLIC ${OpenCASCADE_INCLUDE_DIR})
    target_link_libraries(sxkernel_core
        PUBLIC
            TKernel TKMath TKG2d TKG3d TKGeomBase TKBRep TKGeomAlgo TKTopAlgo
            TKPrim TKBO TKShHealing TKBool TKFillet TKOffset TKFeat TKMesh
            miniz
            sx_json
            planegcs
    )
    add_library(sxkernel ALIAS sxkernel_core)
    if(SX_BUILD_TESTS)
        add_executable(test_wasm_slim tests/test_wasm_slim.cpp)
        target_include_directories(test_wasm_slim PRIVATE
            ${CMAKE_SOURCE_DIR}/thirdparty/catch2
            ${CMAKE_CURRENT_SOURCE_DIR}/src
            ${CMAKE_CURRENT_SOURCE_DIR}/include)
        target_link_libraries(test_wasm_slim PRIVATE sxkernel_core)
        enable_testing()
        add_test(NAME test_wasm_slim COMMAND test_wasm_slim)
    endif()
    if(MSVC)
        target_link_libraries(sxkernel_core PUBLIC legacy_stdio_definitions.lib)
    endif()
    return()
endif()


# OCCT data-exchange libs differ by version (7.6: TKSTEP/TKIGES/TKSTL;
# 7.7+/8.x: TKDESTEP/TKDEIGES/TKDESTL). SolidExpress pins OCCT 8.0.1
# (packaging/occt.version); the 7.6 names remain only as a local fallback.
# Re-probe when the OCCT install changes (e.g. system 7.9 -> pinned 8.0.1);
# otherwise cached paths from the old install get linked next to the new one.
if(NOT "${_SX_OCCT_DE_FOR}" STREQUAL "${OpenCASCADE_LIBRARY_DIR}")
    foreach(_v PROBE TKDESTEP TKDEIGES TKDESTL TKSTEP TKIGES TKSTL)
        unset(_SX_OCCT_DE_${_v} CACHE)
    endforeach()
    set(_SX_OCCT_DE_FOR "${OpenCASCADE_LIBRARY_DIR}" CACHE INTERNAL "OCCT lib dir the DE probe ran against")
endif()
set(_SX_OCCT_DE_NAMES TKDESTEP TKDEIGES TKDESTL)
find_library(_SX_OCCT_DE_PROBE NAMES TKDESTEP
    HINTS ${OpenCASCADE_LIBRARY_DIR} PATHS /usr/lib/x86_64-linux-gnu /usr/lib)
if(NOT _SX_OCCT_DE_PROBE)
    set(_SX_OCCT_DE_NAMES TKSTEP TKIGES TKSTL)
endif()
set(_SX_OCCT_DE_LIBS "")
foreach(_n IN LISTS _SX_OCCT_DE_NAMES)
    find_library(_SX_OCCT_DE_${_n} NAMES ${_n}
        HINTS ${OpenCASCADE_LIBRARY_DIR} PATHS /usr/lib/x86_64-linux-gnu /usr/lib)
    if(_SX_OCCT_DE_${_n})
        list(APPEND _SX_OCCT_DE_LIBS ${_SX_OCCT_DE_${_n}})
    else()
        message(FATAL_ERROR "OpenCASCADE data-exchange library ${_n} not found")
    endif()
endforeach()
unset(_SX_OCCT_DE_PROBE)

add_library(sxkernel STATIC ${SXKERNEL_SOURCES})
target_include_directories(sxkernel PUBLIC include ${CMAKE_CURRENT_SOURCE_DIR}/src
                           ${CMAKE_SOURCE_DIR}/thirdparty)
target_include_directories(sxkernel SYSTEM PUBLIC ${OpenCASCADE_INCLUDE_DIR})
target_link_libraries(sxkernel
    PUBLIC
        TKernel TKMath TKG2d TKG3d TKGeomBase TKBRep TKGeomAlgo TKTopAlgo
        TKPrim TKBO TKShHealing TKBool TKFillet TKOffset TKFeat TKMesh TKHLR
        TKXSBase
        ${_SX_OCCT_DE_LIBS}
        miniz
        sx_json
        planegcs
        simcore::ffi
)

add_executable(sx_exact cli/sx_exact.cpp)
target_link_libraries(sx_exact PRIVATE sxkernel)

add_executable(sx_customize_cli cli/sx_customize_cli.cpp)
target_link_libraries(sx_customize_cli PRIVATE sxkernel)

if(SX_BUILD_TESTS)
    file(GLOB SXKERNEL_TEST_SOURCES CONFIGURE_DEPENDS tests/*.cpp)
    # Slim customizer tests define their own Catch main; keep them off desktop.
    list(FILTER SXKERNEL_TEST_SOURCES EXCLUDE REGEX "test_wasm_slim\\.cpp$")
    add_executable(sxkernel_tests ${SXKERNEL_TEST_SOURCES})
    target_include_directories(sxkernel_tests PRIVATE
        ${CMAKE_SOURCE_DIR}/thirdparty/catch2
        ${CMAKE_CURRENT_SOURCE_DIR}/src)
    target_link_libraries(sxkernel_tests PRIVATE sxkernel)
    # planegcs RUNTIME_OUTPUT_DIRECTORY is game/bin (Godot load path). On Windows
    # the loader only searches the exe directory first — without this copy,
    # sxkernel_tests.exe fails to start (Git Bash exit 127, no output).
    if(WIN32)
        add_custom_command(TARGET sxkernel_tests POST_BUILD
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                $<TARGET_FILE:planegcs>
                $<TARGET_FILE_DIR:sxkernel_tests>
            COMMENT "Stage planegcs.dll beside sxkernel_tests.exe")
    endif()
    enable_testing()
    add_test(NAME sxkernel_tests COMMAND sxkernel_tests)
    # Catch2 tag [determinism]: heap-shuffle bit-identical planegcs solves.
    add_test(NAME test_solver_determinism COMMAND sxkernel_tests "[determinism]")
endif()

if(MSVC)
  # Rust's Windows synchronization functions are provided by Synchronization.lib.
  target_link_libraries(sxkernel PUBLIC legacy_stdio_definitions.lib synchronization.lib)
endif()
