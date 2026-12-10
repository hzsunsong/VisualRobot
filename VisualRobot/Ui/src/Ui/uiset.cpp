/**
 * @file uiset.cpp
 * @brief Qt plugin discovery and cleanup of UI plugins and page components.
 */

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QList>
#include <QPluginLoader>
#include <QString>
#include <map>
#include "cxx/cxx_def.h"
#include "cxx/cxx_kit.h"
#include "uiset.h"
#include "ui_def.h"
#include "uicontext.h"
#include "iapplicationplugin.h"

namespace
{
    static constexpr auto PLUGIN_DIR{"plugins/ui"};
    static constexpr auto PLUGIN_CONFIG_PATH{":/Application/cfg/plugin.json"};

    /**
     * @brief Describes one plugin entry and its second-level plugin ids from plugin.json.
     */
    struct PluginNode
    {
        /** @brief Stable plugin identifier used for loading and lookup. */
        QString id;
        /** @brief Identifiers of the plugins nested below this plugin. */
        QList<QString> childIds;
    };
    /**
     * @brief Describes one plugin group and its ordered first-level plugins from plugin.json.
     */
    struct PluginGroup
    {
        /** @brief Stable group identifier used for first-level lookup. */
        QString id;
        /** @brief First-level plugins in configured order. */
        QList<PluginNode> plugins;
    };

    /**
     * @brief Holds parsed configuration without changing the exported UiSet layout.
     */
    QList<PluginGroup> g_pluginGroups;

    /**
     * @brief Collects all configured plugin ids in declaration order.
     * @return First-level ids followed immediately by their second-level ids.
     */
    QList<QString> configuredPluginIds()
    {
        QList<QString> ids;

        for (const auto &group : g_pluginGroups)
        {
            for (const auto &node : group.plugins)
            {
                ids << node.id;

                for (const auto &childId : node.childIds)
                {
                    ids << childId;
                }
            }
        }

        return ids;
    }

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

static bool loadPluginConfig()
{
    cxx::free(g_pluginGroups);
    QFile pluginConfig{PLUGIN_CONFIG_PATH};

    if (!pluginConfig.open(QIODevice::ReadOnly))
    {
        qWarning() << Q_FUNC_INFO << "open the plugin config failed.path:" << PLUGIN_CONFIG_PATH
                   << ", error:" << pluginConfig.errorString();

        return false;
    }

    QJsonParseError parseError{};
    const auto document{QJsonDocument::fromJson(pluginConfig.readAll(), &parseError)};

    if (QJsonParseError::NoError != parseError.error)
    {
        qWarning() << Q_FUNC_INFO << "parse the plugin config failed.path:" << PLUGIN_CONFIG_PATH
                   << ", error:" << parseError.errorString();

        return false;
    }

    const auto groupsValue{document.object().value(QStringLiteral("groups"))};

    if (!groupsValue.isArray())
    {
        qWarning() << Q_FUNC_INFO << "the plugin config has no groups array.path:" << PLUGIN_CONFIG_PATH;

        return false;
    }

    QList<QString> configuredIds;

    for (const auto &groupValue : groupsValue.toArray())
    {
        const auto groupObject{groupValue.toObject()};
        const auto groupId{groupObject.value(QStringLiteral("id")).toString()};
        const auto pluginsValue{groupObject.value(QStringLiteral("plugins"))};

        if (groupId.isEmpty() || !pluginsValue.isArray())
        {
            qWarning() << Q_FUNC_INFO << "skip an invalid plugin group.id:" << groupId;

            continue;
        }

        PluginGroup group;
        group.id = groupId;

        for (const auto &pluginValue : pluginsValue.toArray())
        {
            const auto pluginObject{pluginValue.toObject()};
            const auto pluginId{pluginObject.value(QStringLiteral("id")).toString()};

            if (pluginId.isEmpty())
            {
                qWarning() << Q_FUNC_INFO << "skip an empty plugin id.group:" << groupId;

                continue;
            }

            if (configuredIds.contains(pluginId))
            {
                qWarning() << Q_FUNC_INFO << "skip a duplicated plugin id.id:" << pluginId;

                continue;
            }

            PluginNode node;
            node.id = pluginId;
            configuredIds << pluginId;

            const auto childPluginsValue{pluginObject.value(QStringLiteral("plugins"))};

            if (childPluginsValue.isArray())
            {
                for (const auto &childPluginValue : childPluginsValue.toArray())
                {
                    const auto childPluginId{childPluginValue.toObject().value(QStringLiteral("id")).toString()};

                    if (childPluginId.isEmpty())
                    {
                        qWarning() << Q_FUNC_INFO << "skip an empty child plugin id.parent:" << pluginId;

                        continue;
                    }

                    if (configuredIds.contains(childPluginId))
                    {
                        qWarning() << Q_FUNC_INFO << "skip a duplicated child plugin id.id:" << childPluginId;

                        continue;
                    }

                    node.childIds << childPluginId;
                    configuredIds << childPluginId;
                }
            }

            group.plugins << node;
        }

        g_pluginGroups << group;
    }

    if (g_pluginGroups.isEmpty())
    {
        qWarning() << Q_FUNC_INFO << "no valid plugin group was found.path:" << PLUGIN_CONFIG_PATH;

        return false;
    }

    for (const auto &group : g_pluginGroups)
    {
        QList<QString> ids;

        for (const auto &plugin : group.plugins)
        {
            ids << plugin.id;

            for (const auto &childId : plugin.childIds)
            {
                ids << QStringLiteral("  ") + childId;
            }
        }

        qDebug() << Q_FUNC_INFO << "plugin group:" << group.id << "order:" << ids;
    }

    return true;
}

void Ui::UiSet::loadPlugin(const QQmlEngine *qmlEngine)
{
    cleanupPlugin();

    const auto configLoaded{loadPluginConfig()};
    CHECK_PTR_RETURN(m_context)

    m_context->qmlEngine(qmlEngine);

    auto pluginDir{QDir::toNativeSeparators(QCoreApplication::applicationDirPath())};

    if (!pluginDir.endsWith(QDir::separator())) pluginDir += QDir::separator();

    pluginDir += QDir::toNativeSeparators(PLUGIN_DIR);
    const auto files{QDir{pluginDir}.entryInfoList(QDir::Files | QDir::NoDotAndDotDot)};
    const auto configuredIds{configLoaded ? configuredPluginIds() : QList<QString>{}};

    QMap<QString, IApplicationPlugin *> candidates;
    std::map<QString, std::unique_ptr<QPluginLoader>> pluginLoaders;

    for (const auto &file : files)
    {
        auto pluginLoader{std::make_unique<QPluginLoader>(file.absoluteFilePath())};
        const auto instance{pluginLoader->instance()};

        if (!instance)
        {
            qDebug() << Q_FUNC_INFO << ">>>load the application plugin failed!path:" << file << ", error:" << pluginLoader->errorString();

            continue;
        }

        const auto applicationPlugin{qobject_cast<IApplicationPlugin *>(instance)};

        if (!applicationPlugin)
        {
            unloadRejectedPlugin(*pluginLoader,
                                 QStringLiteral("the plugin does not implement IApplicationPlugin"));

            continue;
        }

        const auto id{applicationPlugin->id()};

        if (id.isEmpty())
        {
            unloadRejectedPlugin(*pluginLoader, QStringLiteral("the application plugin id is empty"));

            continue;
        }

        if (candidates.contains(id))
        {
            unloadRejectedPlugin(*pluginLoader, QStringLiteral("the application plugin id is duplicated.id:") + id);

            continue;
        }

        if (!configuredIds.isEmpty() && !configuredIds.contains(id))
        {
            unloadRejectedPlugin(*pluginLoader, QStringLiteral("the plugin is not listed in plugin config.id:") + id);

            continue;
        }

        candidates.insert(id, applicationPlugin);
        pluginLoaders.emplace(id, std::move(pluginLoader));
    }

    const auto orderedIds{configLoaded && !configuredIds.isEmpty() ? configuredIds : candidates.keys()};

    for (const auto &id : orderedIds)
    {
        const auto applicationPlugin{candidates.value(id, nullptr)};

        if (!applicationPlugin)
        {
            qWarning() << Q_FUNC_INFO << "the configured application plugin was not found.id:" << id;

            continue;
        }

        qDebug() << Q_FUNC_INFO << "initial the application plugin.id:" << id;

        if (m_applicationPlugins.contains(id))
        {
            qWarning() << Q_FUNC_INFO << "the application plugin is already registered.id:" << id;

            continue;
        }

        if (static_cast<int>(Ui::ErrorCode::NoError) != applicationPlugin->initial(m_context.get()))
        {
            /**
             * @brief A failed initial() releases its own resources; cleanup() is reserved for registered plugins.
             */
            unloadRejectedPlugin(*pluginLoaders.at(id),
                                 QStringLiteral("initial the application plugin failed.id:") + id);

            continue;
        }

        if (!m_context->registerPlugin(id, applicationPlugin))
        {
            cleanupAndUnloadPlugin(*pluginLoaders.at(id),
                                   applicationPlugin,
                                   QStringLiteral("register the application plugin in context failed.id:") + id);

            continue;
        }

        m_applicationPlugins.insert(id, applicationPlugin);
    }
}

QList<Ui::IApplicationPlugin *> Ui::UiSet::applicationPluginsByGroupId(const QString &groupId) const
{
    QList<IApplicationPlugin *> plugins;

    for (const auto &group : g_pluginGroups)
    {
        if (group.id != groupId) continue;

        for (const auto &node : group.plugins)
        {
            const auto applicationPlugin{m_applicationPlugins.value(node.id, nullptr)};

            if (applicationPlugin) plugins << applicationPlugin;
        }

        break;
    }

    return plugins;
}

QList<Ui::IApplicationPlugin *> Ui::UiSet::applicationPluginsByPluginId(const QString &pluginId) const
{
    QList<IApplicationPlugin *> plugins;

    for (const auto &group : g_pluginGroups)
    {
        for (const auto &node : group.plugins)
        {
            if (node.id != pluginId) continue;

            for (const auto &childId : node.childIds)
            {
                const auto applicationPlugin{m_applicationPlugins.value(childId, nullptr)};

                if (applicationPlugin) plugins << applicationPlugin;
            }

            return plugins;
        }
    }

    return plugins;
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
