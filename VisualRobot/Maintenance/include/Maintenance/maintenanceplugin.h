/**
 * @file maintenanceplugin.h
 * @brief Maintenance page metadata and QML component factory.
 */

#ifndef MAINTENANCEPLUGIN_H
#define MAINTENANCEPLUGIN_H
#include <QObject>
#include "cxx/cxx_def.h"
#include "UiBase/applicationplugin.h"

namespace Maintenance
{
    /**
     * @brief Exposes the maintenance page through the shared application UI plugin interface.
     */
    class MaintenancePlugin final : public UiBase::ApplicationPlugin
    {
        Q_OBJECT
        Q_PLUGIN_METADATA(IID "org.qt-project.Qt.MaintenancePlugin")
        Q_INTERFACES(Ui::IApplicationPlugin)
    public:
        /**
         * @brief Defaults construction and destruction and prevents copying or moving the plugin.
         */
        DELETE_CLASS_DEFAULT_OPERATION(MaintenancePlugin);

        /**
         * @brief Returns the stable registration key for this plugin.
         * @return "MaintenancePlugin"; this value is not translated.
         * @note Registration uses this identifier instead of the localized display name.
         */
        virtual QString id() const override;

        /**
         * @brief Returns the display metadata for the maintenance page tab.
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
         * @brief Returns the cached maintenance page created from qrc:/Maintenance/qml/Main.qml using the shared engine.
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

#endif // MAINTENANCEPLUGIN_H
