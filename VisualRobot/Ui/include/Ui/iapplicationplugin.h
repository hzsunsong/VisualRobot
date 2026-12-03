/**
 * @file iapplicationplugin.h
 * @brief Qt application UI plugin interface and interface identifier.
 */

#ifndef IAPPLICATIONPLUGIN_H
#define IAPPLICATIONPLUGIN_H
#include <QString>
#include "cxx/cxx_def.h"
#include "uidescriptor.h"

QT_BEGIN_NAMESPACE
class QQmlComponent;
QT_END_NAMESPACE

namespace Ui
{
    class Context;

    /**
     * @brief Defines identity, metadata, initialization, page creation, and cleanup for Qt UI plugins.
     * @note A plugin instance is owned by Qt. Resources acquired by its constructor must be released by its destructor.
     */
    class IApplicationPlugin
    {
    public:
        /**
         * @brief Enables polymorphic destruction and prevents copying or moving plugin instances.
         */
        DELETE_CLASS_DEFAULT_OPERATION_V(IApplicationPlugin);

        /**
         * @brief Supplies the stable registry key used to identify the plugin.
         * @return Identifier that must be unique among loaded UI plugins and must not be translated.
         */
        virtual QString id() const = 0;

        /**
         * @brief Supplies the display metadata used to present the plugin in the host UI.
         * @return Descriptor containing the localized name, icon URL, and description.
         */
        virtual UiDescriptor descriptor() const = 0;

        /**
         * @brief Initializes the plugin with its shared context.
         * @param[in] context Borrowed host context used to access the QML engine.
         * @return Zero on success; any other value requires the plugin to release resources acquired during this call.
         * @note A failed initial() is not followed by cleanup(); the host unloads the plugin instance.
         */
        virtual int initial(const Context *context) = 0;

        /**
         * @brief Creates a page component for the host to expose to QML.
         * @return Shared component owned by the plugin and released when the plugin is unloaded, or nullptr if unavailable.
         */
        virtual QQmlComponent *qmlComponent() const = 0;

        /**
         * @brief Releases plugin resources before the plugin is unloaded.
         * @return Zero on success, or another value logged by UiSet.
         * @note Called once for each plugin whose initial() succeeds, either when a later loading or registration step fails or during final cleanup.
         */
        virtual int cleanup() = 0;
    };
}

QT_BEGIN_NAMESPACE
/**
 * @brief Identifies the interface used by Qt to cast loaded plugin instances.
 */
#define IApplicationPlugin_iid "org.qt-project.Qt.IApplicationPlugin/1.0.0"
Q_DECLARE_INTERFACE(Ui::IApplicationPlugin, IApplicationPlugin_iid)
QT_END_NAMESPACE

#endif // IAPPLICATIONPLUGIN_H
