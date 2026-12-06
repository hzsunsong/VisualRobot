/**
 * @file humanoidrobotplugin.h
 * @brief Humanoid robot plugin lifecycle and generic device set factory.
 */

#ifndef HUMANOIDROBOTPLUGIN_H
#define HUMANOIDROBOTPLUGIN_H
#include "Pluma/Pluma.hpp"
#include "cxx/cxx_def.h"
#include "Device/deviceplugin.h"

namespace HumanoidRobot
{
    /**
     * @brief Provides the humanoid robot device plugin for the Pluma host.
     */
    class HumanoidRobotPlugin final : public Device::DevicePlugin
    {
    public:
        /**
         * @brief Defaults construction and destruction and disables copying and moving.
         */
        DELETE_CLASS_DEFAULT_OPERATION(HumanoidRobotPlugin);

        /**
         * @brief Gets the unique identifier used to select this plugin.
         * @return The literal "HumanoidRobotPlugin".
         */
        std::string id() const override;

        /**
         * @brief Logs plugin initialization without allocating device resources.
         * @return The integer value of Device::ErrorCode::NoError.
         */
        int initial() override;

        /**
         * @brief Creates or reuses the generic device set owned by this plugin.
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
     * @brief Declares the provider used by Pluma to instantiate the humanoid robot plugin.
     */
    PLUMA_INHERIT_PROVIDER(HumanoidRobotPlugin, Device::IDevicePlugin)
}

#endif // HUMANOIDROBOTPLUGIN_H
