cmake_minimum_required(VERSION ${MINIMUM_CMAKE_VERSION})

project(QuickKit VERSION ${PROJECT_VERSION} LANGUAGES CXX)

set(CMAKE_AUTOUIC ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

set(cxx_DIR "${SHARE_LIB_DIR}/cmake")
set(Qtx_DIR "${SHARE_LIB_DIR}/cmake")

file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/${PLUGINS_DIR}")
set(QT_QML_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/${PLUGINS_DIR}")

find_package(QT NAMES Qt6 REQUIRED COMPONENTS Core Quick Qml)
find_package(Qt${QT_VERSION_MAJOR} REQUIRED COMPONENTS Core Quick Qml)

if(NOT TARGET cxx::cxx)
    find_package(cxx CONFIG REQUIRED)
endif()

if(NOT TARGET Qtx::Qtx)
    find_package(Qtx CONFIG REQUIRED)
endif()

# @brief Opt in to the Qt 6 QML module resource prefix behavior.
qt_policy(SET QTP0001 NEW)

# @brief Generate qmldir files for QML files kept in module subdirectories.
qt_policy(SET QTP0004 NEW)

# @brief Treat QML module dependencies declared with TARGET as CMake targets.
qt_policy(SET QTP0005 NEW)

# @brief Register QuickKitDef.qml as the singleton definition entry of the QML module.
set_source_files_properties(qml/QuickKitDef.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_library(${PROJECT_NAME} SHARED)
qt_add_qml_module(${PROJECT_NAME}
    URI ${PROJECT_NAME}
    VERSION 1.0
    SOURCES
        include/QuickKit/i18nset.h
        include/QuickKit/quickkit_def.h
        include/QuickKit/tabview_item.h
        include/QuickKit/tabviewmodel.h
        src/QuickKit/i18nset.cpp
        src/QuickKit/tabviewmodel.cpp
    DEPENDENCIES
        TARGET QuickTheme
    RESOURCES
        res.qrc
    QML_FILES
        qml/QuickKitDef.qml
        qml/SvgIcon.qml
        qml/StackPage.qml
        qml/TabView.qml
        qml/DocumentTabBar.qml
        qml/DocumentTabView.qml
        qml/NavigationTabBar.qml
        qml/NavigationTabView.qml
)

set_target_properties(${PROJECT_NAME} PROPERTIES
    MACOSX_BUNDLE_GUI_IDENTIFIER my.example.com
    MACOSX_BUNDLE_BUNDLE_VERSION ${PROJECT_VERSION}
    MACOSX_BUNDLE_SHORT_VERSION_STRING ${PROJECT_VERSION_MAJOR}.${PROJECT_VERSION_MINOR}
    MACOSX_BUNDLE TRUE
    WIN32_EXECUTABLE TRUE
)

target_compile_definitions(${PROJECT_NAME}
    PRIVATE
        $<$<OR:$<CONFIG:Debug>,$<CONFIG:RelWithDebInfo>>:QT_QML_DEBUG>
)

target_include_directories(${PROJECT_NAME}
    PUBLIC
        ${CMAKE_CURRENT_SOURCE_DIR}
        ${CMAKE_CURRENT_SOURCE_DIR}/include
        ${CMAKE_CURRENT_SOURCE_DIR}/include/QuickKit
)

target_link_libraries(${PROJECT_NAME}
    PRIVATE
        Qt${QT_VERSION_MAJOR}::Core
        Qt${QT_VERSION_MAJOR}::Qml
        Qt${QT_VERSION_MAJOR}::Quick
        cxx::cxx
        Qtx::Qtx
)

# @brief Deploy the backing shared library next to the executable.
#
# The generated QML plugin imports this library, so it must remain discoverable
# from the application directory.
add_custom_command(TARGET ${PROJECT_NAME} POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
        "$<TARGET_FILE:${PROJECT_NAME}>"
        "${CMAKE_BINARY_DIR}/${APPLICATION_DIR}"
    VERBATIM
)