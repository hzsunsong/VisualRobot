/**
 * @file basedeviceset.h
 * @brief Owning device cache with an overridable creation hook.
 */

#ifndef BASEDEVICESET_H
#define BASEDEVICESET_H
#include <map>
#include <memory>
#include "Device/device.h"
#include "Device/deviceset.h"
#include "devicebase_export.h"

namespace DeviceBase
{
    /**
     * @brief Owns devices and caches them by identifier until destruction.
     */
    class DEVICEBASE_EXPORT BaseDeviceSet : public Device::DeviceSet
    {
    public:
        /**
         * @brief Creates an empty device cache.
         */
        BaseDeviceSet() = default;
        /**
         * @brief Prevents copying an object responsible for device identity or owned resources.
         */
        BaseDeviceSet(const BaseDeviceSet &) = delete;
        /**
         * @brief Prevents copy assignment from duplicating device identity or resource ownership.
         */
        BaseDeviceSet &operator=(const BaseDeviceSet &) = delete;
        /**
         * @brief Prevents moving an object whose identity or cached pointers must remain stable.
         */
        BaseDeviceSet(BaseDeviceSet &&) = delete;
        /**
         * @brief Prevents move assignment from replacing stable device identity or cached pointers.
         */
        BaseDeviceSet &operator=(BaseDeviceSet &&) = delete;
        /**
         * @brief Releases cached devices through their owning smart pointers.
         */
        virtual ~BaseDeviceSet();

        /**
         * @brief Gets a device through the virtual factory that owns the cache.
         * @param[in] deviceId The identifier used as the cache key.
         * @return A borrowed pointer valid until set destruction, or nullptr if creation fails.
         */
        Device::Device *device(Device::DEVICE_ID deviceId) override;
    protected:
        /**
         * @brief Gets a cached generic device or creates and caches one on first lookup.
         * @param[in] deviceId The identifier assigned to the device.
         * @return A borrowed device owned by the cache, or nullptr if allocation fails.
         */
        Device::Device *createDevice(Device::DEVICE_ID deviceId) override;

        /**
         * @brief Owns one device per identifier through a smart pointer; derived sets share this cache.
         */
        std::map<Device::DEVICE_ID, std::unique_ptr<Device::Device>> m_devices;
    private:
        /**
         * @brief Closes cached devices and clears the owning cache during destruction.
         * @note Cache entries are erased; this method must not be used for repeated cleanup.
         */
        void cleanup();
    };
}

#endif // BASEDEVICESET_H
