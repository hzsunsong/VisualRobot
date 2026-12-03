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
     * @note Plugin instances are managed by Qt; this class calls cleanup hooks for registered plugins and unloads rejected instances.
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
         * @note Plugins with invalid ids, failed initialization, or duplicate ids are rejected and unloaded.
         */
        QMap<QString, IApplicationPlugin *> loadPlugin(const QQmlEngine *qmlEngine);
        /**
         * @brief Returns the plugins registered by the latest load operation.
         * @return Plugins keyed by their identifiers.
         */
        QMap<QString, IApplicationPlugin *> applicationPlugins() const;
    private:
        /**
         * @brief Delegates final resource release to cleanupPlugin().
         */
        void cleanup();
        /**
         * @brief Unregisters plugins, calls their cleanup hooks once, and clears registrations.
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
