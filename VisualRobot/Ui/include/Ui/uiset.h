/**
 * @file uiset.h
 * @brief Discovery, lifecycle management, and registration of Qt UI plugins.
 */

#ifndef UISET_H
#define UISET_H
#include <memory>
#include <QObject>
#include <QMap>
#include "cxx/cxx_def.h"
#include "ui_export.h"

QT_BEGIN_NAMESPACE
class QQmlEngine;
QT_END_NAMESPACE

namespace Ui
{
    class IApplicationPlugin;
    class Context;

    /**
     * @brief Loads Qt UI plugins and exposes their plugin instances by id.
     * @note Plugin instances are managed by Qt; this class calls cleanup hooks and deletes the returned page components.
     */
    class UI_EXPORT UiSet : public QObject
    {
        Q_OBJECT
    public:
        /**
         * @brief Allocates the shared context for plugin initialization.
         * @param[in] parent QObject parent controlling host ownership.
         */
        explicit UiSet(QObject *parent = nullptr);
        /**
         * @brief Prevents duplication or transfer of the plugin manager.
         */
        DELETE_CLASS_DEFAULT_COPY_MOVE(UiSet);
        /**
         * @brief Cleans up plugins before destroying the shared context.
         */
        ~UiSet() override;

        /**
         * @brief Cleans up previous registrations and scans plugins/ui below the executable directory.
         * @param[in] qmlEngine Borrowed engine supplied to the shared context.
         * @return Plugins keyed by their identifiers.
         * @details Callers obtain page components from the returned plugin instances.
         * @note Initialization results are not checked; duplicate identifiers overwrite registration entries.
         */
        QMap<QString, IApplicationPlugin *> loadPlugin(const QQmlEngine *qmlEngine);
    private:
        /**
         * @brief Delegates final resource release to cleanupPlugin().
         */
        void cleanup();
        /**
         * @brief Unregisters plugins, calls their cleanup hooks, deletes their page components, and clears registrations.
         * @note Plugin instances are not deleted or unloaded here.
         */
        void cleanupPlugin();

        /**
         * @brief Owns the context borrowed by plugins during initialization and component creation.
         */
        std::unique_ptr<Context> m_context;
        /**
         * @brief Tracks Qt-managed plugin instances by id without owning their pointers.
         */
        QMap<QString, IApplicationPlugin *> m_applicationPlugins;
    };
}

#endif // UISET_H
