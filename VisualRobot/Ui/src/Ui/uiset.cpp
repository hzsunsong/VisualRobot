/**
 * @file uiset.cpp
 * @brief Qt plugin discovery and cleanup of UI plugins and page components.
 */

#include <QCoreApplication>
#include <QDir>
#include <QPluginLoader>
#include <QQmlComponent>
#include "cxx/cxx_def.h"
#include "cxx/cxx_kit.h"
#include "uiset.h"
#include "uicontext.h"
#include "iapplicationplugin.h"

namespace
{
    static constexpr auto PLUGIN_DIR{"plugins/ui"};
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

        CHECK_PTR_CONTINUE(applicationPlugin)

        /**
         * @brief Registers every accepted interface even when its initialization hook reports failure.
         */
        applicationPlugin->initial(m_context.get());
        const auto id{applicationPlugin->id()};
        m_context->registerPlugin(id, applicationPlugin);
        m_applicationPlugins.insert(id, applicationPlugin);
    }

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

        applicationPlugin->cleanup();
        auto qmlComponent{applicationPlugin->qmlComponent()};

        CHECK_PTR_CONTINUE(qmlComponent)

        /**
         * @brief Deletes the plugin-provided component during cleanup.
         */
        DELETE(qmlComponent);
    }

    cxx::free(m_applicationPlugins);
}
