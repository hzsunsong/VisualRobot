# @file CMakeLists.txt
# @brief Configures shared build settings and adds utility, device, UI, and application targets.

set(MINIMUM_CMAKE_VERSION 3.19)
set(PROJECT_VERSION 1.0.0)

cmake_minimum_required(VERSION ${MINIMUM_CMAKE_VERSION})

project(VisualRobot VERSION ${PROJECT_VERSION} LANGUAGES CXX)

set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_DEBUG_POSTFIX "d")

set(SHARE_DIR "share")
set(SHARE_LIB_DIR "${CMAKE_CURRENT_LIST_DIR}/../${SHARE_DIR}")
# @brief Root directory for third-party source trees.
set(THIRDPARTY_SOURCE_DIR "${CMAKE_CURRENT_LIST_DIR}/../3rdparty")
set(THIRDPARTY_DIR "")
set(APPLICATION_DIR "Application")
set(PLUGINS_DIR_NAME "plugins")
set(PLUGINS_DIR "${APPLICATION_DIR}/${PLUGINS_DIR_NAME}")

set(CMAKE_INSTALL_PREFIX "${SHARE_LIB_DIR}"
  CACHE PATH "Installation directory." FORCE)

if(WIN32)
  message(STATUS "current is the WIN32 platform.")
  set(THIRDPARTY_DIR "${CMAKE_CURRENT_LIST_DIR}/3rdparty/WIN32")
elseif(APPLE)
  message(STATUS "current is the APPLE platform.")
  set(THIRDPARTY_DIR "${CMAKE_CURRENT_LIST_DIR}/3rdparty/APPLE")
elseif(ANDROID)
  message(STATUS "current is the ANDROID platform.")
  set(THIRDPARTY_DIR "${CMAKE_CURRENT_LIST_DIR}/3rdparty/ANDROID")
elseif(UNIX)
  message(STATUS "current is the UNIX platform.")
  set(THIRDPARTY_DIR "${CMAKE_CURRENT_LIST_DIR}/3rdparty/UNIX")
else()
  message(FATAL_ERROR "unknown os platform.")
endif()

# @brief Build spdlog from source so its runtime library and STL ABI match the active configuration.
set(SPDLOG_SOURCE_DIR "${THIRDPARTY_SOURCE_DIR}/spdlog")
set(SPDLOG_MASTER_PROJECT OFF)
set(SPDLOG_BUILD_ALL OFF)
set(SPDLOG_BUILD_SHARED OFF)
set(SPDLOG_BUILD_EXAMPLE OFF)
set(SPDLOG_BUILD_EXAMPLE_HO OFF)
set(SPDLOG_BUILD_TESTS OFF)
set(SPDLOG_BUILD_TESTS_HO OFF)
set(SPDLOG_BUILD_BENCH OFF)
set(SPDLOG_INSTALL ON)
add_subdirectory(${SPDLOG_SOURCE_DIR} ${CMAKE_CURRENT_BINARY_DIR}/spdlog)

# @brief Build Pluma from the unified third-party source directory.
set(PLUMA_SOURCE_DIR "${THIRDPARTY_SOURCE_DIR}/Pluma-1.1")
add_subdirectory(${PLUMA_SOURCE_DIR} ${CMAKE_CURRENT_BINARY_DIR}/Pluma-1.1)
add_subdirectory(cxx)
add_subdirectory(Qtx)
add_subdirectory(QuickTheme)
add_subdirectory(QuickKit)

add_subdirectory(Device)
add_subdirectory(DeviceBase)
add_subdirectory(AgvRobot)
add_subdirectory(HumanoidRobot)

add_subdirectory(Ui)
add_subdirectory(UiBase)
add_subdirectory(Monitor)
add_subdirectory(Test)
add_subdirectory(Map)
add_subdirectory(Maintenance)

add_subdirectory(Application)