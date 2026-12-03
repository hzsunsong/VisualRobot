/**
 * @file homeplugin.h
 * @brief Home page metadata and QML component factory.
 */

#ifndef HOMEPLUGIN_H
#define HOMEPLUGIN_H
#include <QObject>
#include "cxx/cxx_def.h"
#include "UiBase/applicationplugin.h"

namespace Home
{
    /**
     * @brief Exposes robot selection through the shared application UI plugin interface.
     */
    class HomePlugin final : public UiBase::ApplicationPlugin
    {
        Q_OBJECT
        Q_PLUGIN_METADATA(IID "org.qt-project.Qt.HomePlugin")
        Q_INTERFACES(Ui::IApplicationPlugin)
    public:
        /**
         * @brief Defaults construction and destruction and prevents copying or moving the plugin.
         */
        DELETE_CLASS_DEFAULT_OPERATION(HomePlugin);

        /**
         * @brief Returns the stable registration key for this plugin.
         * @return "HomePlugin"; this value is not translated.
         * @note Registration uses this identifier instead of the localized display name.
         */
        virtual QString id() const override;

        /**
         * @brief Returns the display metadata for the home page tab.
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
         * @brief Returns the cached home page created from qrc:/Home/qml/Main.qml using the shared engine.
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

#endif // HOMEPLUGIN_H
