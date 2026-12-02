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
         * @return Implementation-defined status; UiSet currently ignores this result.
         */
        virtual int initial(const Context *context) = 0;

        /**
         * @brief Creates a page component for the host to expose to QML.
         * @return Component exposed to QML by the caller and deleted by UiSet during cleanup, or nullptr if unavailable.
         */
        virtual QQmlComponent *qmlComponent() const = 0;

        /**
         * @brief Releases plugin resources before UiSet deletes the page component.
         * @return Implementation-defined status; UiSet currently ignores this result.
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
