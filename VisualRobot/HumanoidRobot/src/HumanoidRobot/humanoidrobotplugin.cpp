/**
 * @file humanoidrobotplugin.cpp
 * @brief Humanoid plugin id, lifecycle logging, and generic device set allocation.
 */

#include "cxx/logger.h"
#include "Device/device_def.h"
#include "DeviceBase/basedeviceset.h"
#include "humanoidrobotplugin.h"

namespace Device
{
    PLUMA_PROVIDER_SOURCE(IDevicePlugin, DEVICE_PLUGIN_VERSION, DEVICE_PLUGIN_LOWEST_VERSION)
}

std::string HumanoidRobot::HumanoidRobotPlugin::id() const
{
    return "HumanoidRobotPlugin";
}

int HumanoidRobot::HumanoidRobotPlugin::initial()
{
    cxx::logger::info("initial the humanoid robot plugin.");

    return static_cast<int>(Device::ErrorCode::NoError);
}

Device::DeviceSet *HumanoidRobot::HumanoidRobotPlugin::deviceSet()
{
    cxx::logger::info("create the humanoid robot device set.");

    if (m_deviceSet) return m_deviceSet.get();

    /**
     * @brief Uses the generic cache and placeholder devices; no humanoid-specific transport is created.
     */
    m_deviceSet.reset(new(std::nothrow) DeviceBase::BaseDeviceSet);

    return m_deviceSet.get();
}

int HumanoidRobot::HumanoidRobotPlugin::cleanup()
{
    cxx::logger::info("cleanup the humanoid robot.");

    return static_cast<int>(Device::ErrorCode::NoError);
}
