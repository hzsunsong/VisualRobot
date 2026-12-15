/**
 * @file application.cpp
 * @brief QML context registration, device opening, and device/UI plugin resource lookup.
 */

#include <QQmlEngine>
#include <QQmlContext>
#include <QQmlComponent>
#include <QString>
#include "cxx/cxx_kit.h"
#include "Device/device_def.h"
#include "Device/devicepluginset.h"
#include "Ui/uiset.h"
#include "Qtx/svgiconprovider.h"
#include "ui/iapplicationplugin.h"
#include "application.h"

namespace
{
    static constexpr auto MAIN_NAVIGATION_GROUP_ID{"1"};
}

Application::Application::Application(QQmlEngine *qmlEngine, QObject *parent)
    :QObject{parent},
    m_qmlEngine{qmlEngine},
    m_devicePluginSet{new(std::nothrow) Device::DevicePluginSet},
    m_uiSet{new(std::nothrow) Ui::UiSet}
{
    initial();
}

Application::Application::~Application()
{
    if (!m_qmlEngine) return;

    const auto rootContext{m_qmlEngine->rootContext()};

    if (rootContext) rootContext->setContextProperty("$app", nullptr);
}

bool Application::Application::openDevice(const QString &devicePluginId, Device::DEVICE_ID deviceId)
{
    CHECK_PTR_RETURN_FALSE(m_devicePluginSet)

    return m_devicePluginSet->openDevice(std::string(devicePluginId.toLocal8Bit().constData()), deviceId, Device::ConnectType::Network);
}

void Application::Application::loadApplicationPlugins()
{
    if (!m_uiSet) return;

    m_uiSet->loadPlugin(m_qmlEngine);
}

/**
 * @brief Collects first-level descriptor data and page components in configured group order.
 */
QList<QVariantMap> Application::Application::applicationPlugins() const
{
    if (!m_uiSet) return {};

    QList<QVariantMap> plugins;
    const auto applicationPlugins{m_uiSet->applicationPluginsByGroupId(QString::fromLocal8Bit(MAIN_NAVIGATION_GROUP_ID))};

    for (const auto applicationPlugin : applicationPlugins)
    {
        CHECK_PTR_CONTINUE(applicationPlugin)

        const auto uiDescriptor{applicationPlugin->descriptor()};
        const auto icon{uiDescriptor.icon};
        const auto name{uiDescriptor.name};
        const auto description{uiDescriptor.description};
        /**
         * @brief Obtains the page component from the plugin returned by UiSet.
         */
        const auto qmlComponent{applicationPlugin->qmlComponent()};

        CHECK_PTR_CONTINUE(qmlComponent)

        plugins << QVariantMap{{"id" , applicationPlugin->id()},
                               {"icon" , icon},
                               {"name", name},
                               {"description", description},
                               {"qmlComponent", QVariant::fromValue(qmlComponent)}};
    }

    return plugins;
}

void Application::Application::initial()
{
    CHECK_PTR_RETURN(m_qmlEngine)

    Qtx::installSvgIconProvider(*m_qmlEngine);

    initialContextProperties();
    loadPlugin();
}

void Application::Application::initialContextProperties()
{
    CHECK_PTR_RETURN(m_qmlEngine)
    const auto rootContext{m_qmlEngine->rootContext()};

    CHECK_PTR_RETURN(rootContext)

    /**
     * @brief Makes the application API available before QML components are loaded.
     */
    rootContext->setContextProperty("$app", this);
}

void Application::Application::loadPlugin()
{
    CHECK_PTR_RETURN(m_devicePluginSet)

    CHECK_PTR_RETURN(m_uiSet)

    cxx::free(m_devicePluginIds);

    m_devicePluginIds = m_devicePluginSet->loadPlugin();
}
