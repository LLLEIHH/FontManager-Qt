cmake_minimum_required(VERSION 3.22)
project(FontManagerQt VERSION 1.0.8 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

# Rust staticlib always links against release CRT (/MD) on MSVC.
if(MSVC)
    set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreadedDLL")
endif()

# Require Qt 6.5+ (6.7+ recommended for native QFont::setVariableAxis support).
# Deliberately excludes QtWebEngine to keep runtime RSS under 90 MB.
find_package(Qt6 6.5 REQUIRED COMPONENTS
    Core
    Gui
    Quick
    QuickControls2
    Svg
)

qt_standard_project_setup(REQUIRES 6.5)
if(COMMAND qt_policy)
    qt_policy(SET QTP0004 NEW)
endif()

# Locate Cargo and build `fontmanager-ffi` as a static library, generating cxx C++ headers.
find_program(CARGO_EXECUTABLE cargo REQUIRED)

set(ZFM_WORKSPACE_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/..")
if(DEFINED ENV{CARGO_TARGET_DIR} AND NOT "$ENV{CARGO_TARGET_DIR}" STREQUAL "")
    file(TO_CMAKE_PATH "$ENV{CARGO_TARGET_DIR}" ZFM_CARGO_TARGET_DIR)
else()
    set(ZFM_CARGO_TARGET_DIR "${ZFM_WORKSPACE_ROOT}/target")
endif()

set(ZFM_CARGO_PROFILE_NAME "$<IF:$<CONFIG:Debug>,dev,release>")
set(ZFM_CARGO_PROFILE_DIR "$<IF:$<CONFIG:Debug>,debug,release>")

if(WIN32)
    set(ZFM_FFI_LIB "${ZFM_CARGO_TARGET_DIR}/${ZFM_CARGO_PROFILE_DIR}/fontmanager_ffi.lib")
else()
    set(ZFM_FFI_LIB "${ZFM_CARGO_TARGET_DIR}/${ZFM_CARGO_PROFILE_DIR}/libfontmanager_ffi.a")
endif()

set(ZFM_CXX_GEN_DIR "${ZFM_CARGO_TARGET_DIR}/cxxbridge-include")
set(ZFM_CXX_BRIDGE_H "${ZFM_CXX_GEN_DIR}/fontmanager-ffi/src/lib.rs.h")

# Always invoke Cargo so edits in fontmanager-core / fontmanager-ffi are never stale
# (Cargo itself handles sub-second incremental no-op checks).
add_custom_target(fontmanager_ffi_build ALL
    COMMAND "${CARGO_EXECUTABLE}" build -p fontmanager-ffi --profile ${ZFM_CARGO_PROFILE_NAME}
    BYPRODUCTS "${ZFM_FFI_LIB}" "${ZFM_CXX_BRIDGE_H}"
    WORKING_DIRECTORY "${ZFM_WORKSPACE_ROOT}"
    COMMENT "Building Rust fontmanager-ffi staticlib and cxx bridge..."
    VERBATIM
)

set(ZFM_PLATFORM_SOURCES "")
if(WIN32)
    set(ZFM_APP_RC "${CMAKE_CURRENT_BINARY_DIR}/app.rc")
    configure_file(
        "${CMAKE_CURRENT_SOURCE_DIR}/resources/app.rc.in"
        "${ZFM_APP_RC}"
        @ONLY
    )
    list(APPEND ZFM_PLATFORM_SOURCES "${ZFM_APP_RC}")
    set_source_files_properties("${ZFM_APP_RC}" PROPERTIES
        OBJECT_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/resources/icon.ico"
    )
endif()

qt_add_executable(FontManagerQt
    cpp/main.cpp
    cpp/FontBackend.h
    cpp/FontBackend.cpp
    cpp/FontFamilyModel.h
    cpp/FontFamilyModel.cpp
    cpp/FontPreviewItem.h
    cpp/FontPreviewItem.cpp
    cpp/IconImageProvider.h
    cpp/IconImageProvider.cpp
    cpp/TrayAndHotkeyManager.h
    cpp/TrayAndHotkeyManager.cpp
    cpp/WindowHelper.h
    cpp/WindowHelper.cpp
    ${ZFM_PLATFORM_SOURCES}
)

add_dependencies(FontManagerQt fontmanager_ffi_build)

set_source_files_properties(qml/Theme.qml PROPERTIES
    QT_QML_SINGLETON_TYPE TRUE
)

qt_add_qml_module(FontManagerQt
    URI FontManager
    VERSION 2.9
    QML_FILES
        qml/Theme.qml
        qml/Main.qml
        qml/TitleBar.qml
        qml/Sidebar.qml
        qml/TopBar.qml
        qml/FontGridView.qml
        qml/FontListView.qml
        qml/SpecimenView.qml
        qml/TrashView.qml
        qml/OnlineView.qml
        qml/FamilyCard.qml
        qml/DetailPanel.qml
        qml/SelectionBar.qml
        qml/ToastBanner.qml
        qml/CompareOverlay.qml
        qml/CommandPalette.qml
        qml/SettingsOverlay.qml
        qml/QuickBar.qml
        qml/QuickBarWindow.qml
        qml/ShortcutsOverlay.qml
        qml/DuplicateOverlay.qml
        qml/DocFontsOverlay.qml
        qml/ContextMenuPopup.qml
        qml/ConfirmDialog.qml
        qml/CollectionSnapshotBar.qml
        qml/AboutView.qml
        qml/LucideIcon.qml
        qml/FilterPopover.qml
        qml/UiScrollBar.qml
        qml/UiSlider.qml
        qml/UiEmptyState.qml
        qml/UiBtn.qml
        qml/UiToggle.qml
        qml/UiSeg.qml
        qml/UiResizeHandle.qml
        qml/UiRow.qml
    RESOURCES
        resources/app-icon.png
)

target_include_directories(FontManagerQt PRIVATE
    "${CMAKE_CURRENT_SOURCE_DIR}/cpp"
    "${CMAKE_CURRENT_SOURCE_DIR}/resources"
    "${ZFM_CXX_GEN_DIR}"
)

target_link_libraries(FontManagerQt PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Quick
    Qt6::QuickControls2
    Qt6::Svg
    "${ZFM_FFI_LIB}"
)

if(WIN32)
    # Rust staticlib system libraries + Win11 DWM Mica / Per-Monitor DPI APIs
    target_link_libraries(FontManagerQt PRIVATE
        dwmapi
        user32
        gdi32
        shell32
        advapi32
        ole32
        oleaut32
        ws2_32
        userenv
        bcrypt
        ntdll
        crypt32
        secur32
        ncrypt
        propsys
    )
    set_target_properties(FontManagerQt PROPERTIES WIN32_EXECUTABLE TRUE)
    if(MSVC)
        target_link_options(FontManagerQt PRIVATE
            $<$<CONFIG:Release>:/OPT:REF;/OPT:ICF>
        )
    endif()

    # Auto-deploy Qt6 DLLs, platform plugins, and QML modules next to FontManagerQt.exe
    # so the built binary can be launched directly by double-clicking in Explorer.
    get_target_property(_qmake_exe Qt6::qmake IMPORTED_LOCATION)
    get_filename_component(_qt_bin_dir "${_qmake_exe}" DIRECTORY)
    find_program(WINDEPLOYQT_EXECUTABLE windeployqt HINTS "${_qt_bin_dir}")
    if(WINDEPLOYQT_EXECUTABLE)
        add_custom_command(TARGET FontManagerQt POST_BUILD
            COMMAND "${WINDEPLOYQT_EXECUTABLE}"
                $<IF:$<CONFIG:Debug>,--debug,--release>
                --qmldir "${CMAKE_CURRENT_SOURCE_DIR}/qml"
                --no-translations
                --no-compiler-runtime
                --no-system-d3d-compiler
                --no-system-dxc-compiler
                "$<TARGET_FILE:FontManagerQt>"
            COMMENT "Deploying Qt 6 runtime DLLs and QML plugins via windeployqt..."
            VERBATIM
        )
    endif()
endif()
