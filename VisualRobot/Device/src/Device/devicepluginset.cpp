/**
 * @file devicepluginset.cpp
 * @brief Device provider discovery, registration, device opening, and terminal cleanup.
 */

#include <algorithm>
#include <memory>
#include "cxx/cxx_kit.h"
#include "cxx/logger.h"
#include "device_def.h"
#include "endpoint.h"
#include "device.h"
#include "devicepluginset.h"
#include "ideviceplugin.h"
#include "deviceset.h"

namespace
{
    static constexpr auto PLUGIN_DIR{"plugins/device"};

    /**
     * @brief Destroys a temporary device set and finalizes an initialized plugin.
     * @param[in,out] deviceSet Device set owned by the current load attempt; may be empty.
     * @param[in,out] devicePlugin Initialized plugin whose cleanup hook must run before deletion.
     */
    void finalizeInitializedPlugin(std::unique_ptr<Device::DeviceSet> &deviceSet,
                                   Device::IDevicePlugin *devicePlugin)
    {
        deviceSet.reset();

        if (static_cast<int>(::Device::ErrorCode::NoError) != devicePlugin->cleanup())
        {
            cxx::logger::error("cleanup the unregistered device plugin failed.devicePlugin:{}",
                               reinterpret_cast<std::uintptr_t>(devicePlugin));
        }
    }
}

Device::DevicePluginSet::~DevicePluginSet()
{
    cleanup();
}

cxx::string_list<> Device::DevicePluginSet::loadPlugin()
{
    cleanupPlugin();

    CHECK_PTR_RETURN_VALUE(m_pluma, {})

    m_pluma->acceptProviderType<IDevicePluginProvider>();
    cxx::logger::info("the device plugin loaded.pluginCount: {}",
                      m_pluma->loadFromFolder(PLUGIN_DIR, true));
    std::vector<IDevicePluginProvider *> providers;
    m_pluma->getProviders(providers);
    cxx::string_list<> devicePluginIds;

    for (const auto &provider : providers)
    {
        if (!provider)
        {
            cxx::logger::error("the provider is nullptr.");

            continue;
        }

        /**
         * @brief Keeps the created plugin owned until both registrations succeed.
         */
        std::unique_ptr<IDevicePlugin> devicePlugin{provider->create()};

        if (!devicePlugin)
        {
            cxx::logger::error("the devicePlugin is nullptr.provider:{}", reinterpret_cast<std::uintptr_t>(provider));

            continue;
        }

        const auto id{devicePlugin->id()};

        if (id.empty())
        {
            cxx::logger::error("the device plugin id is empty.devicePlugin:{}",
                               reinterpret_cast<std::uintptr_t>(devicePlugin.get()));

            continue;
        }

        if (m_devicePlugins.cend() != m_devicePlugins.find(id)
            || m_deviceSets.cend() != m_deviceSets.find(id))
        {
            cxx::logger::error("the device plugin id is duplicated.id:{}", id);

            continue;
        }

        if (static_cast<int>(::Device::ErrorCode::NoError) != devicePlugin->initial())
        {
            cxx::logger::error("initial the device plugin failed.devicePlugin:{}",
                               reinterpret_cast<std::uintptr_t>(devicePlugin.get()));

            continue;
        }

        /**
         * @brief Keeps the created device set owned until both registrations succeed.
         */
        std::unique_ptr<DeviceSet> deviceSet{devicePlugin->createDeviceSet()};

        if (!deviceSet)
        {
            cxx::logger::error("create the device set failed.devicePlugin:{}",
                               reinterpret_cast<std::uintptr_t>(devicePlugin.get()));
            finalizeInitializedPlugin(deviceSet, devicePlugin.get());

            continue;
        }

        const auto pluginInsertResult{m_devicePlugins.emplace(id, devicePlugin.get())};

        if (!pluginInsertResult.second)
        {
            cxx::logger::error("register the device plugin failed.id:{}", id);
            finalizeInitializedPlugin(deviceSet, devicePlugin.get());

            continue;
        }

        const auto setInsertResult{m_deviceSets.emplace(id, deviceSet.get())};

        if (!setInsertResult.second)
        {
            cxx::logger::error("register the device set failed.id:{}", id);
            m_devicePlugins.erase(pluginInsertResult.first);
            finalizeInitializedPlugin(deviceSet, devicePlugin.get());

            continue;
        }

        devicePlugin.release();
        deviceSet.release();

        /**
         * @brief Records only ids whose plugin and device set were registered successfully.
         */
        devicePluginIds.emplace_back(id);
    }

    return devicePluginIds;
}

bool Device::DevicePluginSet::openDevice(const std::string &devicePluginId, ::Device::DEVICE_ID deviceId, ConnectType connectType)
{
    const auto itor{m_deviceSets.find(devicePluginId)};

    if (m_deviceSets.cend() == itor) return false;

    const auto deviceSet{itor->second};

    CHECK_PTR_RETURN_FALSE(deviceSet)

    const auto device{deviceSet->device(deviceId)};

    CHECK_PTR_RETURN_FALSE(device)

    std::unique_ptr<Endpoint> endpoint;

    switch (connectType)
    {
        case ConnectType::Network:
        {
            /**
             * @brief Uses the current fixed network endpoint; no per-device endpoint configuration is applied.
             */
            endpoint.reset(new(std::nothrow) NetworkEndpoint{"192.168.0.1", 5050});
        }
            break;
        default:
        {
            assert(false);
        }
            break;
    }

    CHECK_PTR_RETURN_FALSE(endpoint)

    return static_cast<int>(::Device::ErrorCode::NoError) == device->open(*endpoint);
}

void Device::DevicePluginSet::cleanup()
{
    cleanupPlugin();
}

void Device::DevicePluginSet::cleanupPlugin()
{
    std::for_each(m_deviceSets.cbegin(), m_deviceSets.cend(), [=](const auto &itor){
        DeviceSet *deviceSet{itor.second};
        CHECK_PTR_RETURN(deviceSet)

        DELETE(deviceSet);
    });

    std::for_each(m_devicePlugins.cbegin(), m_devicePlugins.cend(), [=](const auto &itor){
        IDevicePlugin *devicePlugin{itor.second};
        CHECK_PTR_RETURN(devicePlugin)

        if (static_cast<int>(::Device::ErrorCode::NoError) != devicePlugin->cleanup())
        {
            cxx::logger::error("cleanup the device plugin failed.devicePlugin:{}", reinterpret_cast<std::uintptr_t>(devicePlugin));
        }

        DELETE(devicePlugin);
    });

    /**
     * @brief Unloads plugin code only after registered plugin and device set objects have been deleted.
     */
    if (m_pluma)
    {
        m_pluma->unloadAll();
    }

    /**
     * @brief Clears pointer entries only after deleting their pointees and unloading plugin code.
     */
    cxx::free(m_devicePlugins);
    cxx::free(m_deviceSets);
}
