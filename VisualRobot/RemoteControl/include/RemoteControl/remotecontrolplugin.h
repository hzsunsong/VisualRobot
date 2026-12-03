/**
 * @file remotecontrolplugin.h
 * @brief Exposes the remote control page through the application UI plugin interface.
 */

#ifndef REMOTECONTROLPLUGIN_H
#define REMOTECONTROLPLUGIN_H
#include <QObject>
#include "cxx/cxx_def.h"
#include "UiBase/applicationplugin.h"

namespace RemoteControl
{
    /** @brief Uses the shared UI context to create the remote control QML component. */
    class RemoteControlPlugin final : public UiBase::ApplicationPlugin
    {
        Q_OBJECT
        Q_PLUGIN_METADATA(IID "org.qt-project.Qt.RemoteControlPlugin")
        Q_INTERFACES(Ui::IApplicationPlugin)
    public:
        /**
         * @brief Defaults construction and destruction and prevents copying or moving the plugin.
         */
        DELETE_CLASS_DEFAULT_OPERATION(RemoteControlPlugin);

        /**
         * @brief Returns the stable registration key for this plugin.
         * @return "RemoteControlPlugin"; this value is not translated.
         * @note Registration uses this identifier instead of the localized display name.
         */
        virtual QString id() const override;

        /**
         * @brief Returns the display metadata for the remote control page tab.
         * @return Descriptor with the translated label, icon URL, and empty description.
         */
        virtual Ui::UiDescriptor descriptor() const override;

        /**
         * @brief Stores the borrowed context without validation.
         * @param[in] context Shared UI context used for component creation.
         * @return The integer value of Ui::ErrorCode::NoError.
         */
        virtual int initial(const Ui::Context *context) override;

        /**
         * @brief Returns the cached page created from qrc:/RemoteControl/qml/Main.qml.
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

#endif // REMOTECONTROLPLUGIN_H
