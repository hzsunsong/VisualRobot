/**
 * @file deviceplugin.h
 * @brief Shared device set ownership base for Pluma device plugins.
 */

#ifndef DEVICEPLUGIN_H
#define DEVICEPLUGIN_H
#include <memory>
#include "Device/deviceset.h"
#include "Device/ideviceplugin.h"

namespace Device
{
    /**
     * @brief Store the device set owned by a device plugin.
     * @note Derived plugins create the device set with a non-throwing allocation and expose it through deviceSet().
     * The device set is released when the plugin object is destroyed.
     */
    class DevicePlugin : public IDevicePlugin
    {
    public:
        /**
         * @brief Defaults construction and virtual destruction and disables copying and moving.
         */
        DELETE_CLASS_DEFAULT_OPERATION_V(DevicePlugin);
    protected:
        /**
         * @brief Owns the device set returned by deviceSet().
         */
        std::unique_ptr<DeviceSet> m_deviceSet;
    };
}

#endif // DEVICEPLUGIN_H
