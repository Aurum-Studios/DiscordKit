# File: Tools/DAVEInterop/CMakeLists.txt
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com

cmake_minimum_required(VERSION 3.20)
project(DiscordKitDAVEInterop LANGUAGES CXX)

# Development-only independent oracle. Consumers never fetch or link this source.
# An explicit libdave checkout selects the separate established-session fixture.
set(LIBDAVE_SOURCE "" CACHE PATH "Explicit local checkout of the reviewed libdave release")
if(LIBDAVE_SOURCE)
    execute_process(COMMAND git -C "${LIBDAVE_SOURCE}" rev-parse HEAD
        OUTPUT_VARIABLE LIBDAVE_REVISION OUTPUT_STRIP_TRAILING_WHITESPACE COMMAND_ERROR_IS_FATAL ANY)
    if(NOT LIBDAVE_REVISION STREQUAL "b5463c443df74db75a713c775b09a847621e6d62")
        message(FATAL_ERROR "libdave checkout does not match v1.3.0/cpp")
    endif()
    execute_process(COMMAND git -C "${LIBDAVE_SOURCE}" status --porcelain --untracked-files=all
        OUTPUT_VARIABLE LIBDAVE_DIRTY OUTPUT_STRIP_TRAILING_WHITESPACE COMMAND_ERROR_IS_FATAL ANY)
    if(NOT LIBDAVE_DIRTY STREQUAL "")
        message(FATAL_ERROR "libdave checkout must be clean")
    endif()
    set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
    set(PERSISTENT_KEYS OFF CACHE BOOL "" FORCE)
    add_subdirectory("${LIBDAVE_SOURCE}/cpp" libdave EXCLUDE_FROM_ALL)
    # The release tests include OpenSSL headers directly from libdave internals.
    if(TARGET libdave_test)
        target_include_directories(libdave_test SYSTEM PRIVATE "${OPENSSL_INCLUDE_DIR}")
    endif()
    add_executable(DAVELibdaveSessionOracle DAVELibdaveSessionOracle.cpp)
    target_compile_features(DAVELibdaveSessionOracle PRIVATE cxx_std_17)
    target_link_libraries(DAVELibdaveSessionOracle PRIVATE libdave)
    return()
endif()

set(MLSPP_SOURCE "" CACHE PATH "Explicit local checkout of the reviewed Cisco MLS++ revision")
if(NOT EXISTS "${MLSPP_SOURCE}/include/mls/state.h")
    message(FATAL_ERROR "Provide MLSPP_SOURCE pointing to a local Cisco MLS++ checkout")
endif()
execute_process(COMMAND git -C "${MLSPP_SOURCE}" rev-parse HEAD
    OUTPUT_VARIABLE MLSPP_REVISION OUTPUT_STRIP_TRAILING_WHITESPACE COMMAND_ERROR_IS_FATAL ANY)
if(NOT MLSPP_REVISION STREQUAL "fc724c3100ce3b5d8565dbd6d93648a440991a8c")
    message(FATAL_ERROR "MLS++ checkout does not match the reviewed reference revision")
endif()
execute_process(COMMAND git -C "${MLSPP_SOURCE}" status --porcelain
    OUTPUT_VARIABLE MLSPP_DIRTY OUTPUT_STRIP_TRAILING_WHITESPACE COMMAND_ERROR_IS_FATAL ANY)
if(NOT MLSPP_DIRTY STREQUAL "")
    message(FATAL_ERROR "MLS++ reference checkout must be clean")
endif()
set(TESTING OFF CACHE BOOL "" FORCE)
set(DISABLE_GREASE ON CACHE BOOL "" FORCE)
set(DISABLE_PQ ON CACHE BOOL "" FORCE)
set(MLS_NAMESPACE_SUFFIX pp CACHE STRING "" FORCE)
add_subdirectory("${MLSPP_SOURCE}" mlspp EXCLUDE_FROM_ALL)
add_executable(DAVEInterop DAVEInterop.cpp)
target_compile_features(DAVEInterop PRIVATE cxx_std_17)
target_link_libraries(DAVEInterop PRIVATE mlspp)
