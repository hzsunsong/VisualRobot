/**
 * @file monitorplugin.h
 * @brief Monitor page metadata and QML component factory.
 */

#ifndef MONITORPLUGIN_H
#define MONITORPLUGIN_H
#include <QObject>
#include "cxx/cxx_def.h"
#include "UiBase/applicationplugin.h"

namespace Monitor
{
    /**
     * @brief Exposes the monitor page through the shared application UI plugin interface.
     */
    class MonitorPlugin final : public UiBase::ApplicationPlugin
    {
        Q_OBJECT
        Q_PLUGIN_METADATA(IID "org.qt-project.Qt.MonitorPlugin")
        Q_INTERFACES(Ui::IApplicationPlugin)
    public:
        /**
         * @brief Defaults construction and destruction and prevents copying or moving the plugin.
         */
        DELETE_CLASS_DEFAULT_OPERATION(MonitorPlugin);

        /**
         * @brief Returns the stable registration key for this plugin.
         * @return "MonitorPlugin"; this value is not translated.
         * @note Registration uses this identifier instead of the localized display name.
         */
        virtual QString id() const override;

        /**
         * @brief Returns the display metadata for the monitor page tab.
         * @return Descriptor with the translated label, icon URL, and empty description.
         */
        virtual Ui::UiDescriptor descriptor() const override;

        /**
         * @brief Stores the borrowed host context for subsequent page construction.
         * @param[in] context Shared UI context; no validation is performed.
         * @return The integer value of Ui::ErrorCode::NoError.
         */
        virtual int initial(const Ui::Context *context) override;

        /**
         * @brief Returns the cached monitor page created from qrc:/Monitor/qml/Main.qml using the shared engine.
         * @return Plugin-owned component shared with the host, or nullptr if unavailable.
         * @note Component loading status is checked by the shared base implementation.
         */
        virtual QQmlComponent *qmlComponent() const override;

        /**
         * @brief Returns success without releasing resources or clearing the borrowed context.
         * @return The integer value of Ui::ErrorCode::NoError.
         */
        virtual int cleanup() override;
    };
}

#endif // MONITORPLUGIN_H
