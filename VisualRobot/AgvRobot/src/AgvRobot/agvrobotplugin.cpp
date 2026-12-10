/**
 * @file agvrobotplugin.cpp
 * @brief AGV plugin id, lifecycle logging, and device set allocation.
 */

#include "cxx/logger.h"
#include "Device/device_def.h"
#include "agvrobotset.h"
#include "agvrobotplugin.h"

namespace Device
{
    PLUMA_PROVIDER_SOURCE(IDevicePlugin, DEVICE_PLUGIN_VERSION, DEVICE_PLUGIN_LOWEST_VERSION)
}

std::string AgvRobot::AgvRobotPlugin::id() const
{
    return "AgvRobotPlugin";
}

int AgvRobot::AgvRobotPlugin::initial()
{
    cxx::logger::info("initial the agv robot plugin.");

    return static_cast<int>(Device::ErrorCode::NoError);
}

Device::DeviceSet *AgvRobot::AgvRobotPlugin::deviceSet()
{
    cxx::logger::info("create the agv robot device set.");

    if (m_deviceSet) return m_deviceSet.get();

    m_deviceSet.reset(new(std::nothrow) AgvRobotSet);

    return m_deviceSet.get();
}

int AgvRobot::AgvRobotPlugin::cleanup()
{
    cxx::logger::info("cleanup the agv robot.");

    return static_cast<int>(Device::ErrorCode::NoError);
}
