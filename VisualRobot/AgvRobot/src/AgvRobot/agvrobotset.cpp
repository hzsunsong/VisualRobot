/**
 * @file agvrobotset.cpp
 * @brief AGV device lookup and allocation for the inherited device cache.
 */

#include <utility>
#include "agvrobotset.h"
#include "agvrobotdevice.h"

Device::Device *AgvRobot::AgvRobotSet::createDevice(Device::DEVICE_ID deviceId)
{
    const auto itor{m_devices.find(deviceId)};

    if (m_devices.cend() != itor) return itor->second.get();

    auto device{std::unique_ptr<Device::Device>{new(std::nothrow) AgvRobotDevice{deviceId}}};
    const auto devicePtr{device.get()};

    CHECK_PTR_RETURN_VALUE(devicePtr, {})

    m_devices.emplace(deviceId, std::move(device));

    return devicePtr;
}
