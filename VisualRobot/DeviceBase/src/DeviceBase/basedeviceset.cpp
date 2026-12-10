/**
 * @file basedeviceset.cpp
 * @brief On-demand device creation, cache lookup, and device destruction.
 */

#include <algorithm>
#include <utility>
#include "cxx/cxx_kit.h"
#include "cxx/logger.h"
#include "basedeviceset.h"
#include "basedevice.h"

DeviceBase::BaseDeviceSet::~BaseDeviceSet()
{
    cleanup();
}

Device::Device *DeviceBase::BaseDeviceSet::device(Device::DEVICE_ID deviceId)
{
    /**
     * @brief Delegates lookup and creation to the virtual factory that owns the cache.
     */
    return createDevice(deviceId);
}

Device::Device *DeviceBase::BaseDeviceSet::createDevice(Device::DEVICE_ID deviceId)
{
    const auto itor{m_devices.find(deviceId)};

    if (m_devices.cend() != itor) return itor->second.get();

    auto device{std::unique_ptr<Device::Device>{new(std::nothrow) BaseDevice{deviceId}}};
    const auto devicePtr{device.get()};

    CHECK_PTR_RETURN_VALUE(devicePtr, {})

    m_devices.emplace(deviceId, std::move(device));

    return devicePtr;
}

/**
 * @brief Closes cached devices before their owning smart pointers release them.
 */
void DeviceBase::BaseDeviceSet::cleanup()
{
    std::for_each(m_devices.cbegin(), m_devices.cend(), [](const auto &itor){
        const auto device{itor.second.get()};

        CHECK_PTR_RETURN(device)

        if (static_cast<int>(::Device::ErrorCode::NoError) != device->close())
        {
            cxx::logger::error("close the device failed.id:{}", device->id());
        }
    });

    cxx::free(m_devices);
}
