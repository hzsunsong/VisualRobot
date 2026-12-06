/**
 * @file agvrobotplugin.h
 * @brief AGV plugin lifecycle and device set factory.
 */

#ifndef AGVROBOTPLUGIN_H
#define AGVROBOTPLUGIN_H
#include "Pluma/Pluma.hpp"
#include "cxx/cxx_def.h"
#include "Device/deviceplugin.h"

namespace AgvRobot
{
    /**
     * @brief Provides the AGV device plugin for the Pluma host.
     */
    class AgvRobotPlugin final : public Device::DevicePlugin
    {
    public:
        /**
         * @brief Defaults construction and destruction and disables copying and moving.
         */
        DELETE_CLASS_DEFAULT_OPERATION(AgvRobotPlugin);

        /**
         * @brief Gets the unique identifier used to select this plugin.
         * @return The literal "AgvRobotPlugin".
         */
        std::string id() const override;

        /**
         * @brief Logs plugin initialization without allocating device resources.
         * @return The integer value of Device::ErrorCode::NoError.
         */
        int initial() override;

        /**
         * @brief Creates or reuses the AGV device set owned by this plugin.
         * @return A borrowed device set owned by this plugin, or nullptr if allocation fails.
         */
        Device::DeviceSet *deviceSet() override;

        /**
         * @brief Logs plugin cleanup; the device set is released when this plugin is destroyed.
         * @return The integer value of Device::ErrorCode::NoError.
         */
        int cleanup() override;
    };

    /**
     * @brief Declares the provider used by Pluma to instantiate the AGV plugin.
     */
    PLUMA_INHERIT_PROVIDER(AgvRobotPlugin, Device::IDevicePlugin)
}

#endif // AGVROBOTPLUGIN_H
