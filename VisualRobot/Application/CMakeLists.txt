# @file CMakeLists.txt
# @brief Builds the Qt Quick executable and embeds the tabbed application shell.

cmake_minimum_required(VERSION ${MINIMUM_CMAKE_VERSION})

project(Application VERSION ${PROJECT_VERSION} LANGUAGES CXX)

# @brief Create plugin directories in the application build directory during configuration.
file(MAKE_DIRECTORY
    "${CMAKE_CURRENT_BINARY_DIR}/${PLUGINS_DIR_NAME}/device"
    "${CMAKE_CURRENT_BINARY_DIR}/${PLUGINS_DIR_NAME}/ui"
)

set(CMAKE_AUTOUIC ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

set(APP_NAME "VisualRobot")
set(cxx_DIR "${SHARE_LIB_DIR}/cmake")
set(Device_DIR "${SHARE_LIB_DIR}/cmake")
set(Ui_DIR "${SHARE_LIB_DIR}/cmake")

find_package(Qt6 REQUIRED COMPONENTS Quick LinguistTools)

if(NOT TARGET cxx::cxx)
    find_package(cxx CONFIG REQUIRED)
endif()

if(NOT TARGET Device::Device)
    find_package(Device CONFIG REQUIRED)
endif()

if(NOT TARGET Ui::Ui)
    find_package(Ui CONFIG REQUIRED)
endif()

qt_standard_project_setup(
    REQUIRES 6.12
    I18N_SOURCE_LANGUAGE en
    I18N_TRANSLATED_LANGUAGES
        en_US
        zh_CN
        zh_TW
        fr_FR
        de_DE
        es_ES
        pt_PT
        pl_PL
        ru_RU
        th_TH
        ms_MY
        id_ID
        vi_VN
        ja_JP
        ko_KR
        km_KH
        ar_SA
        sk_SK
)

# Content of downloaded design from Figma to Qt or similar
if (EXISTS "${CMAKE_CURRENT_LIST_DIR}/importedcontent/CMakeLists.txt")
    add_subdirectory(${CMAKE_CURRENT_LIST_DIR}/importedcontent)
endif()

qt_add_executable(${APP_NAME}
    src/main.cpp
)

qt_add_qml_module(${APP_NAME}
    URI Application
    DEPENDENCIES
        TARGET QuickKit
        TARGET QuickTheme
    QML_FILES
        qml/Main.qml
    SOURCES
        src/application.h src/application.cpp
        RESOURCES res.qrc
)

# Qt for iOS sets MACOSX_BUNDLE_GUI_IDENTIFIER automatically since Qt 6.1.
# If you are developing for iOS or macOS you should consider setting an
# explicit, fixed bundle identifier manually though.
set_target_properties(${APP_NAME} PROPERTIES
#    MACOSX_BUNDLE_GUI_IDENTIFIER com.example.${APP_NAME}
    MACOSX_BUNDLE_BUNDLE_VERSION ${PROJECT_VERSION}
    MACOSX_BUNDLE_SHORT_VERSION_STRING ${PROJECT_VERSION_MAJOR}.${PROJECT_VERSION_MINOR}
    MACOSX_BUNDLE TRUE
    WIN32_EXECUTABLE TRUE
)

target_link_libraries(${APP_NAME}
    PRIVATE
        Qt6::Quick
        Qtx::Qtx
        cxx::cxx
        Device::Device
        Ui::Ui
)

# @brief Generate one translation catalog per language and embed all QM files in the executable.
qt_add_translations(
    TARGETS ${APP_NAME}
    SOURCE_TARGETS ${APP_NAME} Monitor Test Map Maintenance
    TS_FILE_BASE VisualRobot
    TS_FILE_DIR "${CMAKE_CURRENT_LIST_DIR}/../Translations"
    RESOURCE_PREFIX "/i18n"
)

install(TARGETS ${APP_NAME}
    BUNDLE DESTINATION .
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)
