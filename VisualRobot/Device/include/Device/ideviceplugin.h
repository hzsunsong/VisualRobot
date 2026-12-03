/**
 * @file IDevicePlugin.h
 * @brief Pluma device plugin lifecycle and device set factory contract.
 */

#ifndef IDEVICEPLUGIN_H
#define IDEVICEPLUGIN_H
#include "Pluma/Pluma.hpp"
#include "cxx/cxx_def.h"

namespace Device
{
    class DeviceSet;

    /**
     * @brief Defines the lifecycle and device factory interface for Pluma plugins.
     * @note A plugin instance is created by its provider and transferred to the host.
     * Resources acquired by the constructor must be released by the destructor.
     */
    class IDevicePlugin
    {
    public:
        /**
         * @brief Defaults construction and virtual destruction and disables copying and moving.
         */
        DELETE_CLASS_DEFAULT_OPERATION_V(IDevicePlugin);

        /**
         * @brief Gets the unique identifier used as the device plugin lookup key.
         * @return A non-empty id; registered plugins must use distinct ids.
         */
        virtual std::string id() const = 0;

        /**
         * @brief Initializes plugin resources before creating its device set.
         * @return Zero on success; any nonzero value requires the plugin to release resources acquired during this call.
         * @note A failed initial() is not followed by cleanup(); the host deletes the plugin instance.
         */
        virtual int initial() = 0;

        /**
         * @brief Creates the device set associated with the plugin.
         * @return A new device set owned by the caller, or nullptr on failure.
         */
        virtual DeviceSet *createDeviceSet() = 0;

        /**
         * @brief Releases plugin resources before the plugin is deleted and unloaded.
         * @return Zero on success, or a nonzero status logged by the plugin manager.
         * @note Called exactly once for each plugin whose initial() succeeded, after its device set has been destroyed, either when a later loading or registration step fails or during final cleanup.
         * @note The plugin object remains valid during this call; the host releases the device set and it must not be accessed here.
         */
        virtual int cleanup() = 0;
    };

    /**
     * @brief Declares the provider type accepted by the Pluma device plugin host.
     */
    PLUMA_PROVIDER_HEADER(IDevicePlugin)
}

#endif // IDEVICEPLUGIN_H
