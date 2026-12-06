# Attach DiscordKit's additional tests to a clean, exact libdave checkout.
find_package(Git REQUIRED)
execute_process(
    COMMAND "${GIT_EXECUTABLE}" -C "${PROJECT_SOURCE_DIR}/.." rev-parse HEAD
    OUTPUT_VARIABLE dkit10_libdave_commit
    OUTPUT_STRIP_TRAILING_WHITESPACE
    COMMAND_ERROR_IS_FATAL ANY
)
execute_process(
    COMMAND "${GIT_EXECUTABLE}" -C "${PROJECT_SOURCE_DIR}/.." status --porcelain
    OUTPUT_VARIABLE dkit10_libdave_changes
    OUTPUT_STRIP_TRAILING_WHITESPACE
    COMMAND_ERROR_IS_FATAL ANY
)
if(NOT dkit10_libdave_commit STREQUAL "b5463c443df74db75a713c775b09a847621e6d62"
   OR NOT dkit10_libdave_changes STREQUAL "")
    message(FATAL_ERROR "DKIT-10 fixtures require the clean libdave v1.3.0/cpp pin")
endif()

# Attach once libdave has defined its upstream test target.
function(discordkit_proposal_batch_fixtures)
    if(NOT TARGET libdave_test)
        message(FATAL_ERROR "Configure libdave with TESTING=ON")
    endif()

    set(fixture "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/ProposalBatchFixtures.cpp")
    target_sources(libdave_test PRIVATE "${fixture}")
    # The upstream xssl test includes OpenSSL headers from a private libdave header.
    set_source_files_properties(
        "${PROJECT_SOURCE_DIR}/test/xssl_cryptor_tests.cpp" TARGET_DIRECTORY libdave_test
        PROPERTIES INCLUDE_DIRECTORIES "${OPENSSL_INCLUDE_DIR}"
    )
    set_source_files_properties(
        "${fixture}" TARGET_DIRECTORY libdave_test
        PROPERTIES INCLUDE_DIRECTORIES "${PROJECT_SOURCE_DIR}/test"
    )
endfunction()

cmake_language(DEFER CALL discordkit_proposal_batch_fixtures)
