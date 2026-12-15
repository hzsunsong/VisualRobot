# @file CMakeLists.txt
# @brief Builds Qt private-storage and list-model utilities.

cmake_minimum_required(VERSION ${MINIMUM_CMAKE_VERSION})

project(Qtx VERSION ${PROJECT_VERSION} LANGUAGES CXX)

set(CMAKE_AUTOUIC ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

set(cxx_DIR "${SHARE_LIB_DIR}/cmake")

find_package(QT NAMES Qt6 Qt5 REQUIRED COMPONENTS Core Qml Quick Svg)
find_package(Qt${QT_VERSION_MAJOR} REQUIRED COMPONENTS Core Qml Quick Svg)

if(NOT TARGET cxx::cxx)
    find_package(cxx CONFIG REQUIRED)
endif()

add_library(${PROJECT_NAME} SHARED
  include/Qtx/qtx_def.h
  include/Qtx/object.h src/Qtx/object.cpp
  include/Qtx/object_p.h
  include/Qtx/abstractlistmodel.h src/Qtx/abstractlistmodel.cpp
  include/Qtx/abstractlistmodel_p.h src/Qtx/abstractlistmodel_p.cpp
  include/Qtx/svgiconservice.h src/Qtx/svgiconservice.cpp
  include/Qtx/svgiconprovider.h src/Qtx/svgiconprovider.cpp
)

add_library(${PROJECT_NAME}::${PROJECT_NAME} ALIAS ${PROJECT_NAME})

target_include_directories(${PROJECT_NAME}
  PRIVATE
    ${CMAKE_CURRENT_LIST_DIR}/include/${PROJECT_NAME}
    ${CMAKE_CURRENT_LIST_DIR}/src/${PROJECT_NAME}
    ${CMAKE_CURRENT_LIST_DIR}/../${SHARE_DIR}/include
)

target_link_libraries(${PROJECT_NAME}
  PRIVATE
    Qt${QT_VERSION_MAJOR}::Core
    Qt${QT_VERSION_MAJOR}::Qml
    Qt${QT_VERSION_MAJOR}::Quick
    Qt${QT_VERSION_MAJOR}::Svg
    cxx::cxx
)

include(${CMAKE_CURRENT_LIST_DIR}/../cmake/GenerateConfigPackage.cmake)
generate_config_package()

# @brief Keep the runtime dependency next to the application executable.
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/${APPLICATION_DIR}")
add_custom_command(TARGET ${PROJECT_NAME} POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
        "$<TARGET_FILE:${PROJECT_NAME}>"
        "${CMAKE_BINARY_DIR}/${APPLICATION_DIR}"
    VERBATIM
)

