/**
 * @file application.h
 * @brief QObject application API exposed to the QML root context.
 */

#ifndef APPLICATION_H
#define APPLICATION_H
#include <QObject>
#include <QList>
#include <QVariantMap>
#include "cxx/cxx_def.h"
#include "Device/device_def.h"

QT_BEGIN_NAMESPACE
class QQmlEngine;
class QQmlComponent;
QT_END_NAMESPACE

namespace Device
{
    class DevicePluginSet;
}

namespace Ui
{
    class UiSet;
}

namespace Application
{
    /**
     * @brief Exposes device opening and UI plugin resource lookup to QML through the root context.
     */
    class Application : public QObject
    {
        Q_OBJECT
    public:
        /**
         * @brief Registers the QML context object and loads device plugins; UI plugins are loaded on demand.
         * @param[in] qmlEngine The borrowed engine used to register the $app context property.
         * @param[in] parent The QObject parent controlling this object's Qt ownership.
         */
        explicit Application(QQmlEngine *qmlEngine, QObject *parent = nullptr);

        /**
         * @brief Clears the QML context property before owned resources are destroyed.
         */
        ~Application() override;

        /**
         * @brief Opens a device through its plugin using the network transport.
         * @param[in] devicePluginId The plugin registration key, converted to local 8-bit text.
         * @param[in] deviceId The identifier within the plugin's device set.
         * @return True when the plugin manager exists and the device reports successful opening.
         */
        Q_INVOKABLE bool openDevice(const QString &devicePluginId, Device::DEVICE_ID deviceId);

        /**
         * @brief Reloads UI plugins and their page components.
         * @note Callers must release existing QML page references before invoking this method.
         */
        Q_INVOKABLE void loadApplicationPlugins();

        /**
         * @brief Collects first-level UI plugin display metadata and page components for QML.
         * @return Maps containing descriptor fields and the page component; plugins without a component are omitted.
         * @note Plugins are returned in plugin.json order for the main navigation group.
         * @note This method returns the current snapshot without reloading plugins.
         */
        Q_INVOKABLE QList<QVariantMap> applicationPlugins() const;
    private:
        /**
         * @brief Registers context properties before loading device plugins.
         */
        void initial();
        /**
         * @brief Publishes this object as $app when the engine and its root context are available.
         */
        void initialContextProperties();
        /**
         * @brief Reloads device plugins and records their registration ids.
         * @note The device manager cleans up previous registrations before loading; UI plugins are loaded on demand by loadApplicationPlugins().
         */
        void loadPlugin();

        /**
         * @brief Borrows the QML engine; this object does not own or delete it.
         */
        QQmlEngine *m_qmlEngine{nullptr};
        std::unique_ptr<Device::DevicePluginSet> m_devicePluginSet;
        std::unique_ptr<Ui::UiSet> m_uiSet;
        cxx::string_list<> m_devicePluginIds;
    };
}

#endif // APPLICATION_H
