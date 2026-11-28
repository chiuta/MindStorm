cmake_minimum_required(VERSION 3.18)
project(mindwhisper C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_C_STANDARD 11)

# whisper.cpp (MIT) este inclus în depozit, în whisper.cpp/, doar cu partea pentru procesor.
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
set(WHISPER_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(WHISPER_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(WHISPER_BUILD_SERVER OFF CACHE BOOL "" FORCE)
set(GGML_NATIVE OFF CACHE BOOL "" FORCE)
set(GGML_OPENMP OFF CACHE BOOL "" FORCE)
set(GGML_LLAMAFILE OFF CACHE BOOL "" FORCE)
set(GGML_BACKEND_DL OFF CACHE BOOL "" FORCE)
# arm64: instrucțiuni dotprod + fp16 (ARMv8.2) pentru produsul scalar întreg din modelele cuantizate;
# fără ele, Whisper e de ~2-3 ori mai lent. WhisperLib.kt nu încarcă biblioteca pe procesoare care nu le au.
if (ANDROID AND ANDROID_ABI STREQUAL "arm64-v8a")
    set(GGML_CPU_ARM_ARCH "armv8.2-a+dotprod+fp16" CACHE STRING "" FORCE)
endif ()
add_subdirectory(whisper.cpp whisper_build)

add_library(mindwhisper SHARED jni.c)
target_link_libraries(mindwhisper PRIVATE whisper)
if (ANDROID)
    find_library(LOG_LIB log)
    target_link_libraries(mindwhisper PRIVATE ${LOG_LIB})
    target_link_options(mindwhisper PRIVATE -Wl,-z,max-page-size=16384)
endif ()
