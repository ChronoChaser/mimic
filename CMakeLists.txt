cmake_minimum_required(VERSION 3.24)

project(Mimic VERSION 0.16.0 LANGUAGES CXX)
set(WHACK_VERSION "0.3.0")

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.12 REQUIRED COMPONENTS
    Core
    Concurrent
    Gui
    Quick
    QuickControls2
    Qml
    Quick3D
    HttpServer
    Network
    LinguistTools
)

find_package(ZLIB REQUIRED)

if(APPLE)
    set(MACOSX_BUNDLE_ICON_FILE "app-icon.icns")
    set(WHACK_APP_ICON_MACOS "${CMAKE_CURRENT_SOURCE_DIR}/assets/branding/whack/app-icon.icns")
    set(MIMIC_APP_ICON_MACOS "${CMAKE_CURRENT_SOURCE_DIR}/assets/branding/app-icon.icns")
endif()

qt_standard_project_setup(REQUIRES 6.12)

add_library(studio_core STATIC
    src/projectreader.cpp
    src/projectreader.h
    src/texturestore.cpp
    src/texturestore.h
    src/textureimage.cpp
    src/meshgeometry.cpp
    src/meshgeometry.h
    src/fileio.cpp
    src/fileio.h
    src/fbxbinary.cpp
    src/fbxbinary.h
    src/glbbinary.cpp
    src/glbbinary.h
    src/mcpserver.cpp
    src/mcpserver.h
    src/viewportcapture.cpp
    src/viewportcapture.h
)

target_link_libraries(studio_core PUBLIC
    Qt6::Core
    Qt6::Concurrent
    Qt6::Gui
    Qt6::Quick
    Qt6::QuickControls2
    Qt6::Qml
    Qt6::Quick3D
    Qt6::HttpServer
    Qt6::Network
    ZLIB::ZLIB
)

qt_add_executable(mimic src/main.cpp)
qt_add_executable(whack src/main.cpp)
target_link_libraries(mimic PRIVATE studio_core)
target_link_libraries(whack PRIVATE studio_core)
target_compile_definitions(whack PRIVATE WHACK_APP WHACK_VERSION="${WHACK_VERSION}")
target_compile_definitions(studio_core PUBLIC
    MIMIC_VERSION="${PROJECT_VERSION}"
    MIMIC_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}"
)

file(GLOB_RECURSE MIMIC_QML_FILES CONFIGURE_DEPENDS
    "${CMAKE_CURRENT_SOURCE_DIR}/qml/*.qml"
    "${CMAKE_CURRENT_SOURCE_DIR}/qml/*.js"
    "${CMAKE_CURRENT_SOURCE_DIR}/qml/qmldir"
)

qt_add_resources(studio_core "mimic_assets"
    PREFIX "/"
    BASE "${CMAKE_CURRENT_SOURCE_DIR}"
    FILES
        ${MIMIC_QML_FILES}
        qml/viewport/toon.frag
        assets/branding/app-icon-256.png
        assets/branding/chest-mark.png
        assets/branding/logo-on-dark.png
        assets/branding/whack/app-icon-256.png
        assets/branding/whack/spellbook-mark.png
        assets/branding/whack/logo-on-dark.png
        assets/demo/paving.png
        assets/demo/wall.png
        assets/demo/wood.png
        LICENSE
        THIRD_PARTY_NOTICES.txt
)

if(APPLE)
    set_target_properties(whack PROPERTIES
        MACOSX_BUNDLE TRUE OUTPUT_NAME "Whack"
        MACOSX_BUNDLE_GUI_IDENTIFIER "moe.suzuco.whack"
        MACOSX_BUNDLE_BUNDLE_NAME "Whack"
        MACOSX_BUNDLE_BUNDLE_VERSION "${WHACK_VERSION}"
        MACOSX_BUNDLE_SHORT_VERSION_STRING "${WHACK_VERSION}"
        MACOSX_BUNDLE_ICON_FILE "app-icon.icns")
    set_target_properties(mimic PROPERTIES
        MACOSX_BUNDLE TRUE
        OUTPUT_NAME "Mimic"
        MACOSX_BUNDLE_BUNDLE_NAME "Mimic"
        MACOSX_BUNDLE_GUI_IDENTIFIER "moe.suzuco.mimic"
        MACOSX_BUNDLE_ICON_FILE "app-icon.icns"
        MACOSX_BUNDLE_BUNDLE_VERSION "${PROJECT_VERSION}"
        MACOSX_BUNDLE_SHORT_VERSION_STRING "${PROJECT_VERSION}"
        MACOSX_BUNDLE_COPYRIGHT "Copyright (C) 2026 Suzuco Kitsuneko. GPL-3.0-or-later."
    )
    set_source_files_properties("${MIMIC_APP_ICON_MACOS}" "${WHACK_APP_ICON_MACOS}" PROPERTIES
        MACOSX_PACKAGE_LOCATION Resources
    )
    target_sources(mimic PRIVATE "${MIMIC_APP_ICON_MACOS}")
    target_sources(whack PRIVATE "${WHACK_APP_ICON_MACOS}")
endif()

if(WIN32)
    # Keep forward slashes in the quoted RC path: rc.exe treats the filename as
    # a string literal, where native backslashes would be read as escapes.
    function(studio_windows_icon target icon)
        set(APP_ICON_WINDOWS "${CMAKE_CURRENT_SOURCE_DIR}/assets/branding/${icon}")
        configure_file(cmake/mimic.rc.in "${CMAKE_CURRENT_BINARY_DIR}/${target}.rc" @ONLY)
        target_sources(${target} PRIVATE "${CMAKE_CURRENT_BINARY_DIR}/${target}.rc")
    endfunction()
    studio_windows_icon(mimic app-icon.ico)
    studio_windows_icon(whack whack/app-icon.ico)
endif()

install(TARGETS mimic whack
    BUNDLE DESTINATION .
    RUNTIME DESTINATION bin
)

# I18N: source strings are Simplified Chinese. mimic_en_US.ts is an empty
# translation scaffold for future languages; the app always falls back to the
# Chinese source until translations are filled in. Update it with:
#   cmake --build build --target update_translations
qt_add_translations(studio_core
    TS_FILES
        "${CMAKE_CURRENT_SOURCE_DIR}/translations/mimic_en_US.ts"
    SOURCES
        ${MIMIC_QML_FILES}
        src/fileio.cpp
        src/projectreader.cpp
        src/texturestore.cpp
        src/mcpserver.cpp
    LUPDATE_OPTIONS
        -locations relative
        -no-obsolete
)

include(CTest)
if(BUILD_TESTING)
    find_program(QMLTESTRUNNER_EXECUTABLE NAMES qmltestrunner6)
    if(NOT QMLTESTRUNNER_EXECUTABLE)
        find_program(QMLTESTRUNNER_EXECUTABLE NAMES qmltestrunner
            HINTS "${QT6_INSTALL_PREFIX}/${QT6_INSTALL_BINS}")
    endif()
    if(QMLTESTRUNNER_EXECUTABLE)
        foreach(suite IN ITEMS origin animator whack_export whack_ui studio_ui)
            add_test(NAME ${suite}_qml COMMAND "${QMLTESTRUNNER_EXECUTABLE}"
                -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/tst_${suite}.qml")
            set_tests_properties(${suite}_qml PROPERTIES
                WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
                ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_ASSUME_STDERR_HAS_CONSOLE=1")
        endforeach()
        add_test(NAME mimic_editor_qml
            COMMAND "${QMLTESTRUNNER_EXECUTABLE}"
                    -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/tst_editor.qml")
        set_tests_properties(mimic_editor_qml PROPERTIES
            WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;XDG_CURRENT_DESKTOP=GNOME;QT_ASSUME_STDERR_HAS_CONSOLE=1"
        )
        add_test(NAME mimic_mesh_qml
            COMMAND "${QMLTESTRUNNER_EXECUTABLE}"
                    -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/tst_mesh.qml")
        set_tests_properties(mimic_mesh_qml PROPERTIES
            WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;XDG_CURRENT_DESKTOP=GNOME;QT_ASSUME_STDERR_HAS_CONSOLE=1"
        )
        add_test(NAME mimic_topology_qml
            COMMAND "${QMLTESTRUNNER_EXECUTABLE}"
                    -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/tst_topology.qml")
        set_tests_properties(mimic_topology_qml PROPERTIES
            WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;XDG_CURRENT_DESKTOP=GNOME;QT_ASSUME_STDERR_HAS_CONSOLE=1"
        )
        add_test(NAME mimic_material_qml
            COMMAND "${QMLTESTRUNNER_EXECUTABLE}"
                    -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/tst_material.qml")
        set_tests_properties(mimic_material_qml PROPERTIES
            WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;XDG_CURRENT_DESKTOP=GNOME;QT_ASSUME_STDERR_HAS_CONSOLE=1"
        )
        add_test(NAME mimic_fileformats_qml
            COMMAND "${QMLTESTRUNNER_EXECUTABLE}"
                    -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/tst_fileformats.qml")
        set_tests_properties(mimic_fileformats_qml PROPERTIES
            WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;XDG_CURRENT_DESKTOP=GNOME;QT_ASSUME_STDERR_HAS_CONSOLE=1;QML_XHR_ALLOW_FILE_READ=1"
        )
        add_test(NAME mimic_help_qml
            COMMAND "${QMLTESTRUNNER_EXECUTABLE}"
                    -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/tst_help.qml")
        set_tests_properties(mimic_help_qml PROPERTIES
            WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;XDG_CURRENT_DESKTOP=GNOME;QT_ASSUME_STDERR_HAS_CONSOLE=1"
        )
        add_test(NAME mimic_theme_qml
            COMMAND "${QMLTESTRUNNER_EXECUTABLE}"
                    -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/tst_theme.qml")
        set_tests_properties(mimic_theme_qml PROPERTIES
            WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;XDG_CURRENT_DESKTOP=GNOME;QT_ASSUME_STDERR_HAS_CONSOLE=1"
        )
    else()
        message(STATUS "qmltestrunner not found; QML tests will not be registered")
    endif()

    find_package(Qt6 6.12 QUIET COMPONENTS Test)
    if(TARGET Qt6::Test)
        add_executable(mimic_fbx_binary_test
            tests/tst_fbxbinary.cpp
            src/fbxbinary.cpp
            src/fileio.cpp
            src/glbbinary.cpp
            src/textureimage.cpp
        )
        target_include_directories(mimic_fbx_binary_test PRIVATE
            "${CMAKE_CURRENT_SOURCE_DIR}/src")
        target_link_libraries(mimic_fbx_binary_test PRIVATE
            Qt6::Core Qt6::Gui Qt6::Qml Qt6::Test ZLIB::ZLIB)
        target_compile_definitions(mimic_fbx_binary_test PRIVATE
            MIMIC_TEST_DATA_DIR="${CMAKE_CURRENT_SOURCE_DIR}/tests/data")
        add_test(NAME mimic_fbx_binary COMMAND mimic_fbx_binary_test)
        set_tests_properties(mimic_fbx_binary PROPERTIES
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_ASSUME_STDERR_HAS_CONSOLE=1"
        )
    endif()

    if(TARGET Qt6::Test)
        add_executable(mimic_glb_binary_test
            tests/tst_glb.cpp
            src/glbbinary.cpp
            src/textureimage.cpp
        )
        target_include_directories(mimic_glb_binary_test PRIVATE
            "${CMAKE_CURRENT_SOURCE_DIR}/src")
        target_link_libraries(mimic_glb_binary_test PRIVATE
            Qt6::Core Qt6::Gui Qt6::Test ZLIB::ZLIB)
        target_compile_definitions(mimic_glb_binary_test PRIVATE
            MIMIC_TEST_DATA_DIR="${CMAKE_CURRENT_SOURCE_DIR}/tests/data")
        add_test(NAME mimic_glb_binary COMMAND mimic_glb_binary_test)
        set_tests_properties(mimic_glb_binary PROPERTIES
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_ASSUME_STDERR_HAS_CONSOLE=1"
        )
    endif()

    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        add_test(NAME whack_mcp_smoke COMMAND "${Python3_EXECUTABLE}" -B
            "${CMAKE_CURRENT_SOURCE_DIR}/scripts/whack_smoke.py" "$<TARGET_FILE:whack>")
        set_tests_properties(whack_mcp_smoke PROPERTIES TIMEOUT 90)
        add_test(NAME mimic_mcp_smoke
            COMMAND "${Python3_EXECUTABLE}"
                    "${CMAKE_CURRENT_SOURCE_DIR}/scripts/mcp_smoke.py"
                    --launch "$<TARGET_FILE:mimic>" --port 0)
        set_tests_properties(mimic_mcp_smoke PROPERTIES
            WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
            ENVIRONMENT "XDG_CURRENT_DESKTOP=GNOME"
            TIMEOUT 90
        )
    else()
        message(STATUS "Python 3 not found; MCP smoke test will not be registered")
    endif()
endif()
