/**
 * @file uiset.cpp
 * @brief Qt plugin discovery and cleanup of UI plugins and page components.
 */

#include <QCoreApplication>
#include <QDir>
#include <QPluginLoader>
#include "cxx/cxx_def.h"
#include "cxx/cxx_kit.h"
#include "uiset.h"
#include "ui_def.h"
#include "uicontext.h"
#include "iapplicationplugin.h"

namespace
{
    static constexpr auto PLUGIN_DIR{"plugins/ui"};

    /**
     * @brief Logs a rejected plugin and asks Qt to unload its root component.
     * @param[in,out] pluginLoader Loader that created the rejected plugin.
     * @param[in] reason Diagnostic describing why the plugin was rejected.
     */
    void unloadRejectedPlugin(QPluginLoader &pluginLoader, const QString &reason)
    {
        qWarning() << Q_FUNC_INFO << reason << ", error:" << pluginLoader.errorString();

        if (!pluginLoader.unload())
        {
            qWarning() << Q_FUNC_INFO << "unload the rejected plugin failed:" << pluginLoader.errorString();
        }
    }

    /**
     * @brief Runs cleanup once before unloading an initialized but unregistered plugin.
     * @param[in,out] pluginLoader Loader that created the rejected plugin.
     * @param[in,out] applicationPlugin Initialized plugin whose resources must be released.
     * @param[in] reason Diagnostic describing why the plugin was rejected.
     */
    void cleanupAndUnloadPlugin(QPluginLoader &pluginLoader,
                                Ui::IApplicationPlugin *applicationPlugin,
                                const QString &reason)
    {
        if (static_cast<int>(Ui::ErrorCode::NoError) != applicationPlugin->cleanup())
        {
            qWarning() << Q_FUNC_INFO << "cleanup the rejected plugin failed:" << reason;
        }

        unloadRejectedPlugin(pluginLoader, reason);
    }
}

Ui::UiSet::UiSet(QObject *parent)
    : QObject{parent},
    m_context{new(std::nothrow) UiContext}
{}

Ui::UiSet::~UiSet()
{
    cleanup();
}

QMap<QString, Ui::IApplicationPlugin *> Ui::UiSet::loadPlugin(const QQmlEngine *qmlEngine)
{
    cleanupPlugin();

    CHECK_PTR_RETURN_VALUE(m_context, {})

    m_context->qmlEngine(qmlEngine);

    auto pluginDir{QDir::toNativeSeparators(QCoreApplication::applicationDirPath())};

    if (!pluginDir.endsWith(QDir::separator())) pluginDir += QDir::separator();

    pluginDir += QDir::toNativeSeparators(PLUGIN_DIR);
    const auto files{QDir{pluginDir}.entryInfoList(QDir::Files | QDir::NoDotAndDotDot)};

    for (const auto &file : files)
    {
        QPluginLoader pluginLoader{file.absoluteFilePath()};
        const auto instance{pluginLoader.instance()};

        if (!instance)
        {
            qDebug() << Q_FUNC_INFO << ">>>load the application plugin failed!path:" << file << ", error:" << pluginLoader.errorString();

            continue;
        }

        const auto applicationPlugin{qobject_cast<IApplicationPlugin *>(instance)};

        if (!applicationPlugin)
        {
            unloadRejectedPlugin(pluginLoader,
                                 QStringLiteral("the plugin does not implement IApplicationPlugin"));

            continue;
        }

        const auto id{applicationPlugin->id()};

        if (id.isEmpty())
        {
            unloadRejectedPlugin(pluginLoader, QStringLiteral("the application plugin id is empty"));

            continue;
        }

        const auto registeredPlugin{m_applicationPlugins.value(id, nullptr)};

        if (registeredPlugin)
        {
            if (registeredPlugin == applicationPlugin) continue;

            unloadRejectedPlugin(pluginLoader, QStringLiteral("the application plugin id is duplicated.id:") + id);

            continue;
        }

        if (static_cast<int>(Ui::ErrorCode::NoError) != applicationPlugin->initial(m_context.get()))
        {
            /**
             * @brief A failed initial() releases its own resources; cleanup() is reserved for registered plugins.
             */
            unloadRejectedPlugin(pluginLoader,
                                 QStringLiteral("initial the application plugin failed.id:") + id);

            continue;
        }

        if (!m_context->registerPlugin(id, applicationPlugin))
        {
            cleanupAndUnloadPlugin(pluginLoader,
                                   applicationPlugin,
                                   QStringLiteral("register the application plugin in context failed.id:") + id);

            continue;
        }

        m_applicationPlugins.insert(id, applicationPlugin);
    }

    return m_applicationPlugins;
}

QMap<QString, Ui::IApplicationPlugin *> Ui::UiSet::applicationPlugins() const
{
    return m_applicationPlugins;
}

void Ui::UiSet::cleanup()
{
    cleanupPlugin();
}

void Ui::UiSet::cleanupPlugin()
{
    CHECK_PTR_RETURN(m_context)

    QMapIterator<QString, IApplicationPlugin *> mapItor{m_applicationPlugins};

    while (mapItor.hasNext())
    {
        mapItor.next();
        const auto id{mapItor.key()};
        m_context->unregisterPlugin(id);
        const auto applicationPlugin{mapItor.value()};

        CHECK_PTR_CONTINUE(applicationPlugin)

        if (static_cast<int>(Ui::ErrorCode::NoError) != applicationPlugin->cleanup())
        {
            qWarning() << Q_FUNC_INFO << "cleanup the application plugin failed.id:" << id;
        }
    }

    cxx::free(m_applicationPlugins);
}
